using System.Collections.Concurrent;
using System.Net.WebSockets;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace DeckAgent;

/// <summary>
/// Xử lý kết nối từ điện thoại.
/// Giao thức: điện thoại gửi {"type":"hello","code":"123456"} đầu tiên.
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

            string? code = null;
            try
            {
                using var doc = JsonDocument.Parse(first);
                var root = doc.RootElement;
                if (root.TryGetProperty("type", out var typeEl) &&
                    typeEl.GetString() == "hello" &&
                    root.TryGetProperty("code", out var codeEl))
                {
                    code = codeEl.GetString();
                }
            }
            catch
            {
                code = null;
            }

            if (IsLocked(ip))
            {
                await client.SendAsync(Err("locked"));
                return;
            }

            if (code == null || !CodeOk(code))
            {
                RegisterFailure(ip);
                await Task.Delay(500);
                await client.SendAsync(Err("bad_code"));
                return;
            }

            _fails.TryRemove(ip, out _);

            // 2) Gửi trạng thái ban đầu rồi mới đưa vào danh sách phát tin
            await client.SendAsync(JsonSerializer.Serialize(new { type = "welcome", name = Environment.MachineName }));
            await client.SendAsync(_layout.Message());
            if (_sampler.StatsJson != "") await client.SendAsync(_sampler.StatsJson);
            if (_sampler.ArtJson != "") await client.SendAsync(_sampler.ArtJson);
            if (_sampler.LyricsJson != "") await client.SendAsync(_sampler.LyricsJson);
            if (_sampler.QueueJson != "") await client.SendAsync(_sampler.QueueJson);
            if (_sampler.MediaJson != "") await client.SendAsync(_sampler.MediaJson);
            if (_discord.Json != "") await client.SendAsync(_discord.Json);
            if (_audio.Json != "") await client.SendAsync(_audio.Json);
            if (_obs.Json != "") await client.SendAsync(_obs.Json);
            await client.SendAsync(await _keys.IconsJsonAsync());

            client.Authed = true;
            _hub.Add(client);
            announced = true;
            Console.WriteLine($"[+] Điện thoại đã kết nối: {ip}");

            // 3) Nhận lệnh từ điện thoại
            while (ws.State == WebSocketState.Open)
            {
                var msg = await Client.ReceiveTextAsync(ws, ctx.RequestAborted);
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
