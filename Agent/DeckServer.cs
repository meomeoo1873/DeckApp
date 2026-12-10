using System.Collections.Concurrent;
using System.Net;
using System.Net.WebSockets;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace DeckAgent;

/// <summary>
/// Xử lý kết nối từ điện thoại.
/// Giao thức: điện thoại gửi "hello" đầu tiên, kèm một trong ba thứ: "token" (đã ghép), "code" (mã 6 số, cách cũ),
/// hoặc chỉ "deviceId" + "device" (ghép mới: máy tính hỏi Cho phép rồi gửi "paired" kèm khóa riêng).
/// Đúng mã thì agent trả welcome, layout, stats, media rồi tiếp tục phát stats/media mỗi giây.
/// Điện thoại gửi {"type":"action","id":"media.playpause"} để điều khiển.
/// </summary>
public sealed class DeckServer
{
    // Không dùng 8765: phần mềm tai nghe Aula Hub chiếm 127.0.0.1:8765, và adb reverse (cáp USB) đi vào đúng địa chỉ đó.
    public const int Port = 48765;

    private readonly AppConfig _cfg;
    private readonly Hub _hub;
    private readonly LayoutStore _layout;
    private readonly Sampler _sampler;
    private readonly MediaController _media;
    private readonly SpotifyLink _spotify;
    private readonly DiscordLink _discord;
    private readonly AudioLink _audio;
    private readonly KeyActions _keys;
    private readonly ObsLink _obs;

    // Chống dò mã: sai 5 lần thì khóa IP đó 1 phút.
    private readonly ConcurrentDictionary<string, (int Count, DateTime LockedUntil, DateTime Last)> _fails = new();

    public DeckServer(AppConfig cfg, Hub hub, LayoutStore layout, Sampler sampler, MediaController media, SpotifyLink spotify, DiscordLink discord,
        AudioLink audio, KeyActions keys, ObsLink obs)
    {
        _cfg = cfg;
        _hub = hub;
        _layout = layout;
        _sampler = sampler;
        _media = media;
        _spotify = spotify;
        _discord = discord;
        _audio = audio;
        _keys = keys;
        _obs = obs;
    }

    private int _pairing; // chỉ một hộp hỏi Cho phép mỗi lúc

    /// <summary>
    /// Ghép đôi mới: gửi mã 4 số cho điện thoại, hiện hộp Cho phép / Từ chối trên máy tính, chờ tối đa 60 giây.
    /// Trả thêm lệnh đọc WebSocket còn đang chờ (để vòng nhận tin dùng tiếp, không đọc chồng hai lệnh).
    /// </summary>
    private async Task<(bool Ok, Task<string?>? Pending)> PairAsync(Client client, WebSocket ws, string ip, string name, CancellationToken aborted)
    {
        if (Interlocked.CompareExchange(ref _pairing, 1, 0) != 0)
        {
            await client.SendAsync(Err("busy"));
            return (false, null);
        }
        try
        {
            var code = RandomNumberGenerator.GetInt32(1000, 10000).ToString();
            await client.SendAsync(JsonSerializer.Serialize(new { type = "pairing", code, name = Discovery.PcName }));
            // Điện thoại không gửi gì khi đang chờ: đọc được gì (hoặc mất kết nối) nghĩa là người dùng đã bấm Hủy.
            var recv = Client.ReceiveTextAsync(ws, aborted);
            using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(60));
            var usb = IPAddress.TryParse(ip, out var addr) && IPAddress.IsLoopback(addr);
            var ask = Tray.AskPairAsync(name, usb, code, cts.Token);
            if (await Task.WhenAny(ask, recv) != ask)
            {
                cts.Cancel();
                await ask;
                return (false, null);
            }
            var answer = await ask;
            if (answer == true)
            {
                Console.WriteLine($"[+] Đã cho phép {name} ({ip}) kết nối.");
                return (true, recv);
            }
            if (answer == false) RegisterFailure(ip); // bấm Từ chối 5 lần thì khóa 1 phút, chống bị hỏi dồn dập
            await client.SendAsync(Err(answer == false ? "denied" : "timeout"));
            return (false, null);
        }
        finally
        {
            _pairing = 0;
        }
    }

    private bool IsLocked(string ip) =>
        _fails.TryGetValue(ip, out var f) && f.LockedUntil > DateTime.UtcNow;

    private void RegisterFailure(string ip)
    {
        var now = DateTime.UtcNow;
        _fails.AddOrUpdate(
            ip,
            _ => (1, DateTime.MinValue, now),
            (_, f) =>
            {
                // Lần sai cuối đã quá 10 phút thì tính lại từ đầu, tránh sai rải rác nhiều ngày bị khóa.
                var n = (now - f.Last > TimeSpan.FromMinutes(10) ? 0 : f.Count) + 1;
                return n >= 5 ? (0, now.AddMinutes(1), now) : (n, f.LockedUntil, now);
            });
    }

    private bool CodeOk(string code)
    {
        var a = Encoding.UTF8.GetBytes(code);
        var b = Encoding.UTF8.GetBytes(_cfg.Code);
        return CryptographicOperations.FixedTimeEquals(a, b);
    }

    private static string Err(string reason) =>
        JsonSerializer.Serialize(new { type = "error", reason });

    private static async Task CloseQuietly(WebSocket ws)
    {
        try
        {
            if (ws.State == WebSocketState.Open || ws.State == WebSocketState.CloseReceived)
            {
                await ws.CloseOutputAsync(WebSocketCloseStatus.NormalClosure, "", CancellationToken.None);
            }
        }
        catch
        {
            // đã đóng rồi
        }
    }

    public async Task HandleAsync(HttpContext ctx)
    {
        if (!ctx.WebSockets.IsWebSocketRequest)
        {
            ctx.Response.StatusCode = 400;
            return;
        }

        var ip = ctx.Connection.RemoteIpAddress?.ToString() ?? "?";
        using var ws = await ctx.WebSockets.AcceptWebSocketAsync();
        var client = new Client(ws, ip);
        var announced = false;
        Task<string?>? pending = null; // tin đang chờ đọc từ lúc hỏi Cho phép (WebSocket chỉ cho một lệnh đọc một lúc)

        try
        {
            // 1) Chờ tin "hello" trong tối đa 8 giây
            string? first;
            using (var helloCts = CancellationTokenSource.CreateLinkedTokenSource(ctx.RequestAborted))
            {
                helloCts.CancelAfter(TimeSpan.FromSeconds(8));
                first = await Client.ReceiveTextAsync(ws, helloCts.Token);
            }
            if (first == null) return;

            string? code = null, token = null, deviceId = null, device = null;
            try
            {
                using var doc = JsonDocument.Parse(first);
                var root = doc.RootElement;
                if (root.TryGetProperty("type", out var typeEl) && typeEl.GetString() == "hello")
                {
                    string? Str(string name) => root.TryGetProperty(name, out var el) && el.ValueKind == JsonValueKind.String ? el.GetString() : null;
                    code = Str("code");
                    token = Str("token");
                    deviceId = Str("deviceId");
                    device = Str("device");
                }
            }
            catch
            {
            }

            if (IsLocked(ip))
            {
                await client.SendAsync(Err("locked"));
                return;
            }

            if (code != null)
            {
                // Cách cũ, vẫn giữ làm dự phòng: nhập IP và mã 6 số
                if (!CodeOk(code))
                {
                    RegisterFailure(ip);
                    await Task.Delay(500);
                    await client.SendAsync(Err("bad_code"));
                    return;
                }
            }
            else if (token != null)
            {
                var d = _cfg.DeviceByToken(token);
                if (d == null)
                {
                    RegisterFailure(ip);
                    await Task.Delay(500);
                    await client.SendAsync(Err("unpaired")); // đã bị gỡ trong Studio: điện thoại xóa khóa, ghép lại
                    return;
                }
                client.DeviceId = d.Id;
            }
            else
            {
                if (deviceId is not { Length: > 0 and <= 64 })
                {
                    await client.SendAsync(Err("bad_request"));
                    return;
                }
                var name = string.IsNullOrWhiteSpace(device) ? "Điện thoại" : device.Trim()[..Math.Min(device.Trim().Length, 40)];
                (var ok, pending) = await PairAsync(client, ws, ip, name, ctx.RequestAborted);
                if (!ok) return;
                client.DeviceId = deviceId;
                await client.SendAsync(JsonSerializer.Serialize(new { type = "paired", token = _cfg.AddDevice(deviceId, name), id = _cfg.PcId }));
            }

            _fails.TryRemove(ip, out _);

            // 2) Chào và gửi layout, rồi vào danh sách phát tin TRƯỚC khi gửi ảnh chụp trạng thái:
            // Discord/OBS/âm thanh chỉ phát khi đổi, đổi đúng lúc đang gửi thì điện thoại vẫn nhận được.
            await client.SendAsync(JsonSerializer.Serialize(new { type = "welcome", name = Discovery.PcName, id = _cfg.PcId }));
            await client.SendAsync(_layout.Message());
            client.Authed = true;
            _hub.Add(client);
            announced = true;
            await client.SendSnapshotAsync(async () => new[] { _sampler.StatsJson, _sampler.ArtJson, _sampler.LyricsJson,
                _spotify.QueueJson, _sampler.MediaJson, _discord.Json, _audio.Json, _obs.Json, await _keys.IconsJsonAsync() });
            Console.WriteLine($"[+] Điện thoại đã kết nối: {ip}");

            // 3) Nhận lệnh từ điện thoại
            while (ws.State == WebSocketState.Open)
            {
                var msg = await (pending ?? Client.ReceiveTextAsync(ws, ctx.RequestAborted));
                pending = null;
                if (msg == null) break;
                await OnMessageAsync(msg);
            }
        }
        catch (OperationCanceledException)
        {
        }
        catch (WebSocketException)
        {
        }
        finally
        {
            _hub.Remove(client);
            if (announced) Console.WriteLine($"[-] Điện thoại đã ngắt: {ip}");
            await CloseQuietly(ws);
        }
    }

    private async Task OnMessageAsync(string msg)
    {
        try
        {
            using var doc = JsonDocument.Parse(msg);
            var root = doc.RootElement;
            if (!root.TryGetProperty("type", out var typeEl)) return;
            var type = typeEl.GetString();

            if (type == "action" && root.TryGetProperty("id", out var idEl))
            {
                var id = idEl.GetString() ?? "";
                if (id == "spotify.skip" && root.TryGetProperty("value", out var tEl) && tEl.GetString() is { Length: > 0 } title)
                {
                    if (await _spotify.SkipToAsync(title)) await _hub.BroadcastAsync(_spotify.QueueJson);
                    await _sampler.PushMediaAsync();
                }
                else if (id == "key.press" && root.TryGetProperty("value", out var kEl) && kEl.GetString() is { } where)
                {
                    await _keys.PressAsync(where);
                }
                else if (id == "audio.output" && root.TryGetProperty("value", out var oEl) && oEl.GetString() is { } dev)
                {
                    await _audio.SetOutputAsync(dev);
                }
                else if (id == "audio.mute")
                {
                    await _audio.ToggleMuteAsync();
                }
                else if (id.StartsWith("discord.", StringComparison.Ordinal))
                {
                    await _discord.ActAsync(id, root);
                }
                else if (id.StartsWith("media.", StringComparison.Ordinal))
                {
                    double? value = root.TryGetProperty("value", out var v) && v.ValueKind == JsonValueKind.Number
                        ? v.GetDouble()
                        : null;
                    if (id == "media.volume" && value is { } vol) await _spotify.SetVolumeAsync((int)Math.Round(vol));
                    else await _media.ActAsync(id, value);
                    await Task.Delay(150); // cho trình phát kịp đổi trạng thái
                    await _sampler.PushMediaAsync();
                }
            }
        }
        catch
        {
            // tin nhắn sai định dạng: bỏ qua
        }
    }
}
