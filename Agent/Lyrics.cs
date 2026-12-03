using System.Diagnostics;
using System.Globalization;
using System.Net;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace DeckAgent;

/// <summary>
/// Lời bài hát có mốc thời gian từ LRCLIB (lrclib.net, miễn phí). Mỗi lần đổi bài gửi đi tên bài,
/// nghệ sĩ, album, độ dài; kết quả giữ trong bộ nhớ nên quay lại bài cũ không hỏi lại.
/// </summary>
public sealed partial class Lyrics
{
    private static readonly HttpClient Http = new()
    {
        BaseAddress = new Uri("https://lrclib.net/"),
        Timeout = TimeSpan.FromSeconds(10),
        DefaultRequestHeaders = { { "User-Agent", "DeckApp/0.1" } } // LRCLIB đề nghị ghi tên app
    };

    private readonly System.Collections.Concurrent.ConcurrentDictionary<string, string> _cache = new();
    private string _key = "";
    private CancellationTokenSource? _cts;

    /// <summary>Tin {"type":"lyrics",...} cho bài hiện tại; rỗng khi chưa có bài.</summary>
    public string Json { get; private set; } = "";

    [GeneratedRegex(@"\[(\d+):(\d+(?:\.\d+)?)\]")]
    private static partial Regex Stamp();

    /// <summary>Đọc LRC: "[01:23.45] lời" (một dòng có thể có nhiều mốc). Trả về danh sách đã xếp theo thời gian.</summary>
    public static List<(double Sec, string Text)> ParseLrc(string lrc)
    {
        var list = new List<(double, string)>();
        foreach (var raw in lrc.Split('\n'))
        {
            var stamps = Stamp().Matches(raw);
            if (stamps.Count == 0) continue;
            var text = raw[(stamps[^1].Index + stamps[^1].Length)..].Trim();
            foreach (Match m in stamps)
            {
                var sec = int.Parse(m.Groups[1].Value) * 60 +
                          double.Parse(m.Groups[2].Value, CultureInfo.InvariantCulture);
                list.Add((sec, text));
            }
        }
        list.Sort((a, b) => a.Item1.CompareTo(b.Item1));
        return list;
    }

    [Conditional("DEBUG")]
    public static void SelfTest()
    {
        var l = ParseLrc("[00:12.50] Một\n[ar: x]\n[01:02.00][00:05.00] Hai\n");
        Debug.Assert(l.Count == 3 && l[0] == (5.0, "Hai") && l[1] == (12.5, "Một") && l[2] == (62.0, "Hai"), "ParseLrc sai");
    }

    /// <summary>Gọi mỗi giây; đổi bài thì tìm lời ở nền rồi gọi onReady để phát cho điện thoại.</summary>
    public void OnTrack(MediaSnap m, Func<string, Task> onReady)
    {
        var key = m.Available && m.Title.Length > 0 ? $"{m.Title}\n{m.Artist}" : "";
        if (key == _key) return;
        _key = key;
        _cts?.Cancel();
        if (key.Length == 0)
        {
            Json = "";
            return;
        }

        if (_cache.TryGetValue(key, out var cached))
        {
            Json = cached;
            _ = onReady(Json);
            return;
        }

        Json = Message(key, "loading", null, null);
        _ = onReady(Json);
        var cts = _cts = new CancellationTokenSource();
        _ = Task.Run(async () =>
        {
            string result;
            try
            {
                result = await FetchAsync(key, m, cts.Token);
            }
            catch (Exception) when (!cts.IsCancellationRequested)
            {
                result = Message(key, "error", null, null); // mất mạng: không cache, lần sau thử lại
                if (_key == key) { Json = result; await onReady(result); }
                return;
            }
            catch (OperationCanceledException)
            {
                return;
            }
            _cache[key] = result;
            if (_key == key)
            {
                Json = result;
                await onReady(result);
            }
        });
    }

    private async Task<string> FetchAsync(string key, MediaSnap m, CancellationToken ct)
    {
        JsonElement? hit = null;
        if (m.Album.Length > 0 && m.Dur > 0)
        {
            var url = $"api/get?track_name={Uri.EscapeDataString(m.Title)}&artist_name={Uri.EscapeDataString(m.Artist)}" +
                      $"&album_name={Uri.EscapeDataString(m.Album)}&duration={Math.Round(m.Dur)}";
            using var r = await Http.GetAsync(url, ct);
            if (r.IsSuccessStatusCode) hit = JsonDocument.Parse(await r.Content.ReadAsStringAsync(ct)).RootElement;
            else if (r.StatusCode != HttpStatusCode.NotFound) r.EnsureSuccessStatusCode();
        }

        if (hit == null || !HasSynced(hit.Value))
        {
            // Không khớp chính xác: tìm theo tên + nghệ sĩ, lấy bản có lời đồng bộ và độ dài gần nhất.
            var url = $"api/search?track_name={Uri.EscapeDataString(m.Title)}&artist_name={Uri.EscapeDataString(m.Artist)}";
            var list = JsonDocument.Parse(await Http.GetStringAsync(url, ct)).RootElement.EnumerateArray().ToList();
            var best = list.Where(HasSynced)
                .OrderBy(e => m.Dur > 0 && e.TryGetProperty("duration", out var d) && d.ValueKind == JsonValueKind.Number
                    ? Math.Abs(d.GetDouble() - m.Dur) : 0)
                .Cast<JsonElement?>().FirstOrDefault();
            hit = best ?? hit ?? list.Cast<JsonElement?>().FirstOrDefault();
        }

        if (hit is not { } e2) return Message(key, "none", null, null);
        if (e2.TryGetProperty("instrumental", out var ins) && ins.ValueKind == JsonValueKind.True)
            return Message(key, "instrumental", null, null);
        if (HasSynced(e2))
            return Message(key, "synced", ParseLrc(e2.GetProperty("syncedLyrics").GetString()!), null);
        var plain = e2.TryGetProperty("plainLyrics", out var p) && p.ValueKind == JsonValueKind.String ? p.GetString() : null;
        return plain is { Length: > 0 } ? Message(key, "plain", null, plain) : Message(key, "none", null, null);
    }

    private static bool HasSynced(JsonElement e) =>
        e.TryGetProperty("syncedLyrics", out var s) && s.ValueKind == JsonValueKind.String && s.GetString()!.Length > 0;

    // status: loading | synced | plain | instrumental | none | error
    private static string Message(string key, string status, List<(double Sec, string Text)>? lines, string? plain) =>
        JsonSerializer.Serialize(new
        {
            type = "lyrics",
            key = key.GetHashCode().ToString("x"),
            status,
            lines = lines?.Select(l => new object[] { Math.Round(l.Sec, 2), l.Text }),
            plain
        });
}
