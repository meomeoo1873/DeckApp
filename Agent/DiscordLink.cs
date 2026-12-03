using System.Collections.Concurrent;
using System.IO.Pipes;
using System.Text.Json;

namespace DeckAgent;

/// <summary>
/// Nói chuyện với app Discord đang mở trên máy qua kênh nội bộ (named pipe \\.\pipe\discord-ipc-N).
/// Không dùng token tài khoản: người dùng tự tạo app ở Discord Developer Portal, Discord hiện hộp hỏi
/// "cho phép DeckApp ..." một lần, sau đó agent giữ phiên trong config.json.
/// Làm được: bật/tắt mic và tai nghe, xem ai đang ở kênh thoại (ai đang nói), danh sách server và
/// kênh thoại (ai đang ngồi trong đó), vào/rời kênh, thông báo tin nhắn theo từng server.
/// </summary>
public sealed class DiscordLink
{
    // Discord bắt khai báo một địa chỉ chuyển hướng khi đổi mã, dù với kênh nội bộ không trình duyệt nào mở nó.
    public const string RedirectUri = "http://127.0.0.1";
    private static readonly string[] Scopes = ["rpc", "rpc.voice.read", "rpc.voice.write", "rpc.notifications.read"];
    private static readonly string[] ChannelEvents =
        ["VOICE_STATE_CREATE", "VOICE_STATE_UPDATE", "VOICE_STATE_DELETE", "SPEAKING_START", "SPEAKING_STOP"];
    private static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(10) };
    private static readonly JsonSerializerOptions CamelCase = new() { PropertyNamingPolicy = JsonNamingPolicy.CamelCase };

    private sealed class DiscordError(int code, string message) : Exception(message)
    {
        public int Code { get; } = code;
    }

    private sealed class NoDiscordException() : Exception("Discord chưa mở trên máy tính.");

    private record Member(string Id, string Name, bool Mute, bool Deaf, string? Avatar);

    private readonly AppConfig _cfg;
    private readonly Hub _hub;
    private readonly object _lock = new();
    private readonly SemaphoreSlim _write = new(1, 1);
    private readonly SemaphoreSlim _events = new(1, 1);
    private readonly SemaphoreSlim _wake = new(0);
    private readonly ConcurrentDictionary<string, TaskCompletionSource<JsonElement>> _pending = new();
    private readonly ConcurrentDictionary<string, (string GuildId, string Name)> _channelInfo = new();
    private readonly ConcurrentDictionary<string, string> _icons = new(); // id server → link icon ("" = không có)
    private NamedPipeClientStream? _pipe;
    private CancellationTokenSource? _conn;

    // Trạng thái gửi cho điện thoại (đọc/ghi trong _lock).
    private bool _mute, _deaf;
    private string? _voiceId, _voiceName, _voiceGuildId;
    private long _since;
    private List<Member> _members = [];
    private readonly HashSet<string> _speaking = [];
    private List<(string Id, string Name)> _guilds = [];
    private string? _guildId;
    private List<object> _channels = [];
    private readonly List<object> _notes = [];

    public DiscordLink(AppConfig cfg, Hub hub)
    {
        _cfg = cfg;
        _hub = hub;
    }

    /// <summary>off | need_setup | no_discord | connecting | authorizing | ready | error</summary>
    public string Status { get; private set; } = "off";
    public string Error { get; private set; } = "";

    /// <summary>Tin {"type":"discord",...} gần nhất (gửi ngay cho điện thoại mới kết nối).</summary>
    public string Json { get; private set; } = "";

    // ---------- Khung tin: 4 byte mã lệnh + 4 byte độ dài (little-endian) + JSON ----------

    private static byte[] Frame(int op, object payload)
    {
        var body = JsonSerializer.SerializeToUtf8Bytes(payload);
        var buf = new byte[8 + body.Length];
        BitConverter.TryWriteBytes(buf.AsSpan(0, 4), op);
        BitConverter.TryWriteBytes(buf.AsSpan(4, 4), body.Length);
        body.CopyTo(buf, 8);
        return buf;
    }

    private static async Task<(int Op, JsonElement Body)> ReadFrameAsync(Stream s, CancellationToken ct)
    {
        var head = new byte[8];
        await s.ReadExactlyAsync(head, ct);
        int op = BitConverter.ToInt32(head, 0), len = BitConverter.ToInt32(head, 4);
        if (len is < 0 or > 8 * 1024 * 1024) throw new IOException("Discord gửi khung tin lỗi.");
        var body = new byte[len];
        await s.ReadExactlyAsync(body, ct);
        return (op, JsonDocument.Parse(body).RootElement.Clone());
    }

    [System.Diagnostics.Conditional("DEBUG")]
    public static void SelfTest()
    {
        var ms = new MemoryStream(Frame(1, new { cmd = "X", nonce = "n1" }));
        var (op, body) = ReadFrameAsync(ms, default).GetAwaiter().GetResult();
        System.Diagnostics.Debug.Assert(op == 1 && body.GetProperty("nonce").GetString() == "n1", "khung tin Discord đọc sai");
        System.Diagnostics.Debug.Assert(Frame(0, new { }).Length == 10 && Frame(0, new { })[4] == 2, "độ dài khung tin sai");
    }

    private async Task WriteAsync(int op, object payload, CancellationToken ct)
    {
        var buf = Frame(op, payload);
        await _write.WaitAsync(ct);
        try
        {
            await _pipe!.WriteAsync(buf, ct);
            await _pipe.FlushAsync(ct);
        }
        finally
        {
            _write.Release();
        }
    }

    /// <summary>Gửi một lệnh và chờ Discord trả lời đúng lệnh đó (khớp bằng nonce).</summary>
    private async Task<JsonElement> CmdAsync(string cmd, object? args, CancellationToken ct, string? evt = null, int timeoutMs = 8000)
    {
        var nonce = Guid.NewGuid().ToString();
        var tcs = new TaskCompletionSource<JsonElement>(TaskCreationOptions.RunContinuationsAsynchronously);
        _pending[nonce] = tcs;
        try
        {
            var payload = new Dictionary<string, object?> { ["cmd"] = cmd, ["args"] = args ?? new { }, ["nonce"] = nonce };
            if (evt != null) payload["evt"] = evt;
            await WriteAsync(1, payload, ct);
            var reply = await tcs.Task.WaitAsync(TimeSpan.FromMilliseconds(timeoutMs), ct);
            var data = reply.TryGetProperty("data", out var d) ? d : default;
            if (reply.TryGetProperty("evt", out var e) && e.GetString() == "ERROR")
            {
                throw new DiscordError(
                    data.ValueKind == JsonValueKind.Object && data.TryGetProperty("code", out var c) ? c.GetInt32() : 0,
                    data.ValueKind == JsonValueKind.Object && data.TryGetProperty("message", out var m) ? m.GetString() ?? cmd : cmd);
            }
            return data;
        }
        finally
        {
            _pending.TryRemove(nonce, out _);
        }
    }

    private async Task ReadLoopAsync(CancellationToken ct)
    {
        try
        {
            while (true)
            {
                var (op, body) = await ReadFrameAsync(_pipe!, ct);
                if (op == 2) throw new IOException("Discord đóng kết nối: " + Str(body, "message"));
                if (op == 3)
                {
                    await WriteAsync(4, body, ct); // PING → PONG
                    continue;
                }
                if (op != 1) continue;
                if (Str(body, "nonce") is { } n && _pending.TryGetValue(n, out var tcs))
                {
                    tcs.TrySetResult(body);
                    continue;
                }
                if (Str(body, "cmd") == "DISPATCH" && Str(body, "evt") is { } evt && body.TryGetProperty("data", out var data))
                {
                    // Không xử lý ngay trong vòng đọc: xử lý sự kiện có thể gửi lệnh và chờ trả lời từ chính vòng này.
                    _ = OnEventAsync(evt, data, ct);
                }
            }
        }
        finally
        {
            foreach (var p in _pending.Values) p.TrySetException(new IOException("Mất kết nối với Discord."));
        }
    }

    private static string? Str(JsonElement e, string name) =>
        e.ValueKind == JsonValueKind.Object && e.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;

    private static bool Bool(JsonElement e, string name) =>
        e.ValueKind == JsonValueKind.Object && e.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.True;

    // ---------- Đăng nhập ----------

    private async Task<bool> TokenAsync(Dictionary<string, string> form, CancellationToken ct)
    {
        form["client_id"] = _cfg.DiscordClientId;
        form["client_secret"] = _cfg.DiscordClientSecret;
        using var r = await Http.PostAsync("https://discord.com/api/oauth2/token", new FormUrlEncodedContent(form), ct);
        var body = await r.Content.ReadAsStringAsync(ct);
        if (!r.IsSuccessStatusCode)
        {
            Error = $"Discord từ chối đổi mã ({(int)r.StatusCode}): {body}";
            if (body.Contains("invalid_grant")) ClearSession();
            return false;
        }
        var j = JsonDocument.Parse(body).RootElement;
        _cfg.DiscordAccessToken = j.GetProperty("access_token").GetString()!;
        _cfg.DiscordTokenExpires = DateTime.UtcNow.AddSeconds(j.GetProperty("expires_in").GetInt32() - 300);
        if (Str(j, "refresh_token") is { Length: > 0 } rt) _cfg.DiscordRefreshToken = rt;
        _cfg.Save();
        return true;
    }

    private void ClearSession()
    {
        _cfg.DiscordAccessToken = "";
        _cfg.DiscordRefreshToken = "";
        _cfg.Save();
    }

    private async Task<bool> TryAuthenticateAsync(CancellationToken ct)
    {
        try
        {
            await CmdAsync("AUTHENTICATE", new { access_token = _cfg.DiscordAccessToken }, ct);
            return true;
        }
        catch (DiscordError)
        {
            return false; // phiên hết hạn hoặc bị thu hồi
        }
    }

    private async Task AuthAsync(CancellationToken ct)
    {
        if (_cfg.DiscordAccessToken.Length > 0 && DateTime.UtcNow < _cfg.DiscordTokenExpires && await TryAuthenticateAsync(ct)) return;
        if (_cfg.DiscordRefreshToken.Length > 0 &&
            await TokenAsync(new() { ["grant_type"] = "refresh_token", ["refresh_token"] = _cfg.DiscordRefreshToken }, ct) &&
            await TryAuthenticateAsync(ct)) return;

        // Discord hiện hộp "Cho phép" trong app Discord: chờ người dùng bấm (tối đa 5 phút).
        SetStatus("authorizing", "");
        var data = await CmdAsync("AUTHORIZE", new { client_id = _cfg.DiscordClientId, scopes = Scopes }, ct, timeoutMs: 300_000);
        var code = Str(data, "code") ?? throw new IOException("Discord không trả mã đăng nhập.");
        if (!await TokenAsync(new() { ["grant_type"] = "authorization_code", ["code"] = code, ["redirect_uri"] = RedirectUri }, ct))
            throw new IOException(Error);
        if (!await TryAuthenticateAsync(ct)) throw new IOException("Discord không nhận phiên vừa tạo.");
    }

    // ---------- Đọc trạng thái ----------

    private async Task LoadGuildsAsync(CancellationToken ct)
    {
        var d = await CmdAsync("GET_GUILDS", null, ct);
        var list = d.TryGetProperty("guilds", out var g)
            ? g.EnumerateArray().Select(x => (Str(x, "id") ?? "", Str(x, "name") ?? "")).ToList()
            : [];
        if (g.ValueKind == JsonValueKind.Array)
            foreach (var x in g.EnumerateArray())
                if (Str(x, "icon_url") is { Length: > 0 } url) _icons[Str(x, "id") ?? ""] = url;
        // Danh sách server có thể không kèm icon: hỏi từng server một lần, nhớ luôn cả khi server không có icon.
        foreach (var (id, _) in list.Where(x => !_icons.ContainsKey(x.Item1)))
        {
            try
            {
                _icons[id] = Str(await CmdAsync("GET_GUILD", new { guild_id = id }, ct), "icon_url") ?? "";
            }
            catch (DiscordError)
            {
                _icons[id] = "";
            }
        }
        lock (_lock)
        {
            _guilds = list;
            if (_guildId == null || list.All(x => x.Item1 != _guildId)) _guildId = _voiceGuildId ?? list.FirstOrDefault().Item1;
        }
    }

    // Ảnh nhỏ 64px từ CDN của Discord; điện thoại tự tải (không có mạng thì hiện chữ cái đầu).
    private static string? AvatarUrl(JsonElement user) =>
        Str(user, "id") is { } id && Str(user, "avatar") is { Length: > 0 } hash
            ? $"https://cdn.discordapp.com/avatars/{id}/{hash}.png?size=64"
            : null;

    private static List<Member> Members(JsonElement channel) =>
        channel.TryGetProperty("voice_states", out var vs)
            ? vs.EnumerateArray().Select(s =>
            {
                var user = s.GetProperty("user");
                var st = s.TryGetProperty("voice_state", out var v) ? v : default;
                return new Member(
                    Str(user, "id") ?? "",
                    Str(s, "nick") ?? Str(user, "global_name") ?? Str(user, "username") ?? "?",
                    Bool(st, "self_mute") || Bool(st, "mute"),
                    Bool(st, "self_deaf") || Bool(st, "deaf"),
                    AvatarUrl(user));
            }).ToList()
            : [];

    /// <summary>Kênh thoại mình đang ngồi. Đổi kênh thì chuyển đăng ký sự kiện (ai nói, ai vào/ra) sang kênh mới.</summary>
    private async Task LoadVoiceAsync(CancellationToken ct)
    {
        var d = await CmdAsync("GET_SELECTED_VOICE_CHANNEL", null, ct);
        var id = Str(d, "id");
        string? old;
        lock (_lock) old = _voiceId;
        if (id != old)
        {
            foreach (var evt in ChannelEvents)
            {
                if (old != null) await CmdAsync("UNSUBSCRIBE", new { channel_id = old }, ct, evt).ContinueWith(_ => { });
                if (id != null) await CmdAsync("SUBSCRIBE", new { channel_id = id }, ct, evt);
            }
        }
        lock (_lock)
        {
            if (id != old)
            {
                _since = DateTimeOffset.UtcNow.ToUnixTimeSeconds();
                _speaking.Clear();
            }
            _voiceId = id;
            _voiceName = Str(d, "name");
            _voiceGuildId = Str(d, "guild_id");
            _members = id == null ? [] : Members(d);
        }
    }

    /// <summary>Kênh thoại của server đang chọn trên điện thoại, kèm tên người đang ngồi trong từng kênh.</summary>
    private async Task LoadChannelsAsync(CancellationToken ct)
    {
        string? gid;
        lock (_lock) gid = _guildId;
        if (gid == null) return;
        var d = await CmdAsync("GET_CHANNELS", new { guild_id = gid }, ct);
        var voice = d.TryGetProperty("channels", out var chs)
            ? chs.EnumerateArray().Where(c => c.TryGetProperty("type", out var t) && t.GetInt32() is 2 or 13).Take(12).ToList()
            : [];
        var list = new List<(string Id, string? Name, List<Member> People)>();
        foreach (var c in voice)
        {
            var id = Str(c, "id")!;
            list.Add((id, Str(c, "name"), Members(await CmdAsync("GET_CHANNEL", new { channel_id = id }, ct))));
        }
        lock (_lock)
        {
            // Kênh mình đang ngồi lên đầu, rồi kênh có người, kênh trống xuống cuối (giữ thứ tự Discord trong từng nhóm).
            if (_guildId == gid)
                _channels = list
                    .OrderBy(x => x.Id == _voiceId ? 0 : x.People.Count > 0 ? 1 : 2)
                    .Select(x => (object)new { id = x.Id, name = x.Name, people = x.People.Take(8).Select(m => new { name = m.Name, avatar = m.Avatar }) })
                    .ToList();
        }
    }

    private async Task<(string GuildId, string Name)> ChannelInfoAsync(string id, CancellationToken ct)
    {
        if (_channelInfo.TryGetValue(id, out var info)) return info;
        var d = await CmdAsync("GET_CHANNEL", new { channel_id = id }, ct);
        info = (Str(d, "guild_id") ?? "", Str(d, "name") ?? "");
        _channelInfo[id] = info;
        return info;
    }

    private async Task OnEventAsync(string evt, JsonElement data, CancellationToken ct)
    {
        await _events.WaitAsync(ct); // xử lý lần lượt, đúng thứ tự Discord gửi
        try
        {
            switch (evt)
            {
                case "VOICE_SETTINGS_UPDATE":
                    lock (_lock)
                    {
                        if (data.TryGetProperty("mute", out _)) _mute = Bool(data, "mute");
                        if (data.TryGetProperty("deaf", out _)) _deaf = Bool(data, "deaf");
                    }
                    break;
                case "VOICE_CHANNEL_SELECT":
                case "VOICE_STATE_CREATE":
                case "VOICE_STATE_UPDATE":
                case "VOICE_STATE_DELETE":
                    await LoadVoiceAsync(ct);
                    break;
                case "SPEAKING_START":
                case "SPEAKING_STOP":
                    if (Str(data, "user_id") is { } uid)
                        lock (_lock)
                        {
                            if (evt == "SPEAKING_START") _speaking.Add(uid);
                            else _speaking.Remove(uid);
                        }
                    break;
                case "NOTIFICATION_CREATE":
                    var (gid, chName) = Str(data, "channel_id") is { } chId ? await ChannelInfoAsync(chId, ct) : ("", "");
                    var msg = data.TryGetProperty("message", out var m) ? m : default;
                    var author = msg.ValueKind == JsonValueKind.Object && msg.TryGetProperty("author", out var a) ? a : default;
                    var note = new
                    {
                        guildId = gid, // rỗng: tin nhắn riêng
                        icon = Str(data, "icon_url"), // ảnh người gửi
                        channel = chName,
                        author = Str(msg, "nick") ?? Str(author, "global_name") ?? Str(author, "username") ?? Str(data, "title") ?? "",
                        text = Str(data, "body") ?? "",
                        ts = DateTimeOffset.UtcNow.ToUnixTimeSeconds(),
                    };
                    lock (_lock)
                    {
                        _notes.Insert(0, note);
                        if (_notes.Count > 30) _notes.RemoveAt(30);
                    }
                    break;
            }
            Push();
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            // một sự kiện lỗi không làm rớt cả kết nối
        }
        finally
        {
            _events.Release();
        }
    }

    // ---------- Gửi cho điện thoại ----------

    private void SetStatus(string status, string error)
    {
        Status = status;
        Error = error;
        Push();
    }

    private void Push()
    {
        string json;
        lock (_lock)
        {
            json = JsonSerializer.Serialize(new
            {
                type = "discord",
                status = Status,
                error = Error,
                mic = new { mute = _mute, deaf = _deaf },
                voice = _voiceId == null ? null : new
                {
                    id = _voiceId,
                    name = _voiceName,
                    guild = _guilds.FirstOrDefault(g => g.Id == _voiceGuildId).Name ?? "",
                    since = _since,
                    members = _members.Select(x => new { x.Id, x.Name, x.Mute, x.Deaf, x.Avatar, speaking = _speaking.Contains(x.Id) }),
                },
                guilds = _guilds.Select(g => new { id = g.Id, name = g.Name, icon = _icons.GetValueOrDefault(g.Id) }),
                guildId = _guildId,
                channels = _channels,
                notes = _notes,
            }, CamelCase);
        }
        if (json == Json) return;
        Json = json;
        _ = _hub.BroadcastAsync(json);
    }

    // ---------- Vòng kết nối ----------

    private async Task<NamedPipeClientStream?> OpenPipeAsync(CancellationToken ct)
    {
        for (var i = 0; i < 10; i++)
        {
            var p = new NamedPipeClientStream(".", $"discord-ipc-{i}", PipeDirection.InOut, PipeOptions.Asynchronous);
            try
            {
                await p.ConnectAsync(300, ct);
                return p;
            }
            catch (Exception e) when (e is TimeoutException or IOException)
            {
                p.Dispose();
            }
        }
        return null;
    }

    private async Task SessionAsync(CancellationToken ct)
    {
        SetStatus("connecting", "");
        _pipe = await OpenPipeAsync(ct) ?? throw new NoDiscordException();
        await WriteAsync(0, new { v = 1, client_id = _cfg.DiscordClientId }, ct);
        var (op, ready) = await ReadFrameAsync(_pipe, ct).WaitAsync(TimeSpan.FromSeconds(10), ct);
        if (op == 2) throw new IOException("Discord không nhận app (kiểm tra Client ID): " + Str(ready, "message"));

        var loop = ReadLoopAsync(ct);
        await AuthAsync(ct);
        foreach (var evt in new[] { "VOICE_SETTINGS_UPDATE", "VOICE_CHANNEL_SELECT", "NOTIFICATION_CREATE" })
            await CmdAsync("SUBSCRIBE", new { }, ct, evt);
        var vs = await CmdAsync("GET_VOICE_SETTINGS", null, ct);
        lock (_lock)
        {
            _mute = Bool(vs, "mute");
            _deaf = Bool(vs, "deaf");
        }
        await LoadVoiceAsync(ct);
        await LoadGuildsAsync(ct);
        await LoadChannelsAsync(ct);
        SetStatus("ready", "");

        // Danh sách người trong từng kênh không có sự kiện riêng cho mọi kênh: hỏi lại mỗi 10 giây.
        for (var tick = 1; !loop.IsCompleted; tick++)
        {
            await Task.WhenAny(loop, Task.Delay(10_000, ct));
            if (loop.IsCompleted) break;
            if (tick % 6 == 0) await LoadGuildsAsync(ct);
            await LoadChannelsAsync(ct);
            Push();
        }
        await loop; // ném lỗi làm vòng đọc dừng (Discord tắt...)
    }

    public async Task RunAsync(CancellationToken ct)
    {
        while (!ct.IsCancellationRequested)
        {
            var pause = TimeSpan.FromSeconds(5);
            if (_cfg.DiscordClientId.Length == 0 || _cfg.DiscordClientSecret.Length == 0)
            {
                SetStatus("need_setup", "");
                pause = Timeout.InfiniteTimeSpan; // chờ Studio nhập Client ID/Secret
            }
            else
            {
                using var conn = CancellationTokenSource.CreateLinkedTokenSource(ct);
                _conn = conn;
                try
                {
                    await SessionAsync(conn.Token);
                }
                catch (OperationCanceledException) when (conn.IsCancellationRequested && !ct.IsCancellationRequested)
                {
                    pause = TimeSpan.Zero; // Studio bấm kết nối lại
                }
                catch (NoDiscordException e)
                {
                    SetStatus("no_discord", e.Message);
                }
                catch (Exception e) when (!ct.IsCancellationRequested)
                {
                    // Từ chối ở hộp "Cho phép": không hỏi lại liên tục, chờ người dùng bấm Kết nối lại trong Studio.
                    if (Status == "authorizing") pause = Timeout.InfiniteTimeSpan;
                    SetStatus("error", e.Message);
                }
                finally
                {
                    _conn = null;
                    _pipe?.Dispose();
                    _pipe = null;
                    lock (_lock)
                    {
                        _voiceId = null;
                        _members = [];
                        _speaking.Clear();
                        _guilds = [];
                        _channels = [];
                    }
                }
            }
            if (ct.IsCancellationRequested) break;
            try
            {
                await _wake.WaitAsync(pause, ct);
            }
            catch (OperationCanceledException)
            {
                break;
            }
        }
    }

    /// <summary>Ngắt kết nối hiện tại và thử lại ngay (sau khi đổi Client ID/Secret).</summary>
    public void Reconnect()
    {
        try
        {
            _conn?.Cancel();
        }
        catch (ObjectDisposedException)
        {
        }
        _wake.Release();
    }

    public string? Setup(string clientId, string secret)
    {
        clientId = clientId.Trim();
        secret = secret.Trim();
        if (clientId.Length is < 17 or > 20 || !clientId.All(char.IsAsciiDigit))
            return "Client ID (Application ID) là dãy 17–20 chữ số, chép ở trang General Information của app.";
        if (secret.Length is < 20 or > 64 || !secret.All(c => char.IsAsciiLetterOrDigit(c) || c is '-' or '_'))
            return "Client Secret chép ở trang OAuth2 của app (bấm Reset Secret nếu chưa thấy).";
        if (clientId != _cfg.DiscordClientId) ClearSession(); // app khác: phiên cũ không dùng được
        _cfg.DiscordClientId = clientId;
        _cfg.DiscordClientSecret = secret;
        _cfg.Save();
        Reconnect();
        return null;
    }

    public void Unlink()
    {
        _cfg.DiscordClientId = "";
        _cfg.DiscordClientSecret = "";
        ClearSession();
        Reconnect();
    }

    // ---------- Lệnh từ điện thoại ----------

    public async Task ActAsync(string id, JsonElement root)
    {
        var ct = _conn?.Token ?? CancellationToken.None;
        if (Status != "ready") return;
        var value = Str(root, "value");
        try
        {
            switch (id)
            {
                case "discord.mute":
                case "discord.deaf":
                    bool mute, deaf;
                    lock (_lock) (mute, deaf) = (_mute, _deaf);
                    var d = await CmdAsync("SET_VOICE_SETTINGS",
                        id == "discord.mute" ? new { mute = !mute } : (object)new { deaf = !deaf }, ct);
                    lock (_lock)
                    {
                        _mute = Bool(d, "mute");
                        _deaf = Bool(d, "deaf");
                    }
                    break;
                case "discord.join" when value is { Length: > 0 } && value.All(char.IsAsciiDigit):
                    // force: đang ở kênh khác thì vẫn chuyển (điện thoại đã hỏi lại người dùng trước khi gửi).
                    await CmdAsync("SELECT_VOICE_CHANNEL", new { channel_id = value, force = true }, ct);
                    await LoadVoiceAsync(ct);
                    await LoadChannelsAsync(ct);
                    break;
                case "discord.leave":
                    await CmdAsync("SELECT_VOICE_CHANNEL", new { channel_id = (string?)null }, ct);
                    await LoadVoiceAsync(ct);
                    await LoadChannelsAsync(ct);
                    break;
                case "discord.guild" when value != null:
                    lock (_lock)
                    {
                        if (_guilds.All(g => g.Id != value)) return;
                        _guildId = value;
                        _channels = [];
                    }
                    Push();
                    await LoadChannelsAsync(ct);
                    break;
            }
            Error = "";
        }
        catch (Exception e) when (e is DiscordError or IOException or TimeoutException)
        {
            Error = e.Message;
        }
        Push();
    }
}
