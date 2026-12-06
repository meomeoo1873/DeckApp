using System.Net;
using System.Net.Http.Headers;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace DeckAgent;

/// <summary>
/// Liên kết Spotify Web API (đăng nhập PKCE, không cần client secret).
/// Dùng để: xem hàng chờ (danh sách bài sắp phát) và đọc/đặt âm lượng của Spotify.
/// Yêu cầu: chủ app Spotify (người dùng tự tạo ở developer.spotify.com) có Premium.
/// </summary>
public sealed class SpotifyLink
{
    public static string RedirectUri => $"http://127.0.0.1:{DeckServer.Port}/spotify/callback";
    private const string Scopes = "user-read-playback-state user-read-currently-playing user-modify-playback-state";

    private static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(10) };

    private readonly AppConfig _cfg;
    private string _accessToken = "";
    private DateTime _accessExpires;
    private string _verifier = "", _state = "", _pendingClientId = "";
    // Spotify trả 429 thì chặn cả app (mọi lệnh, kể cả âm lượng): không gọi gì tới hạn này, gọi tiếp thì bị chặn lâu hơn.
    private DateTime _pausedUntil;
    private string _queueTrack = "";
    private DateTime _queueAt;
    private bool _queueIsError; // QueueJson đang là câu báo lỗi, chưa phải danh sách thật
    // Hàng chờ chỉ đổi khi sang bài khác hoặc người dùng thêm bài: hỏi 3 giây/lần thì Spotify chặn (429).
    private static readonly TimeSpan QueueEvery = TimeSpan.FromSeconds(30);

    public SpotifyLink(AppConfig cfg) => _cfg = cfg;

    public bool Linked => _cfg.SpotifyRefreshToken.Length > 0;
    public string Error { get; private set; } = "";

    /// <summary>Âm lượng Spotify 0..100 (null: chưa liên kết hoặc không có thiết bị đang phát).</summary>
    public int? Volume { get; private set; }

    /// <summary>Tin {"type":"queue",...}; rỗng khi chưa liên kết.</summary>
    public string QueueJson { get; private set; } = "";

    private static string B64Url(byte[] b) => Convert.ToBase64String(b).TrimEnd('=').Replace('+', '-').Replace('/', '_');

    /// <summary>Bước 1: tạo link đăng nhập Spotify cho Client ID người dùng nhập trong Studio.</summary>
    /// Client ID mới chỉ được lưu khi đăng nhập xong: bỏ dở giữa chừng thì liên kết cũ vẫn chạy.
    public string StartLogin(string clientId)
    {
        _pendingClientId = clientId.Trim();
        _verifier = B64Url(RandomNumberGenerator.GetBytes(64));
        _state = B64Url(RandomNumberGenerator.GetBytes(16));
        var challenge = B64Url(SHA256.HashData(Encoding.ASCII.GetBytes(_verifier)));
        return "https://accounts.spotify.com/authorize?response_type=code" +
               $"&client_id={Uri.EscapeDataString(_pendingClientId)}" +
               $"&scope={Uri.EscapeDataString(Scopes)}" +
               $"&redirect_uri={Uri.EscapeDataString(RedirectUri)}" +
               $"&code_challenge_method=S256&code_challenge={challenge}&state={_state}";
    }

    /// <summary>Bước 2: Spotify chuyển trình duyệt về /spotify/callback kèm code. Trả về câu báo cho người dùng.</summary>
    public async Task<string> FinishLoginAsync(string? code, string? state, string? error)
    {
        if (error != null) return "Bạn đã từ chối hoặc Spotify báo lỗi: " + error;
        // state chống trang lạ tự gọi callback để gắn tài khoản Spotify khác vào máy bạn.
        if (code == null || _state.Length == 0 || state != _state) return "Link đăng nhập đã hết hạn. Bấm Liên kết lại trong Studio.";
        _state = "";
        try
        {
            var json = await TokenAsync(new()
            {
                ["grant_type"] = "authorization_code",
                ["code"] = code,
                ["redirect_uri"] = RedirectUri,
                ["client_id"] = _pendingClientId,
                ["code_verifier"] = _verifier,
            }, _pendingClientId);
            if (json == null) return "Không đổi được mã đăng nhập: " + Error;
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException)
        {
            return "Không nói chuyện được với Spotify (mạng?): " + e.Message;
        }
        Error = "";
        return "Đã liên kết Spotify. Bạn có thể đóng tab này.";
    }

    public void Unlink()
    {
        _cfg.SpotifyRefreshToken = "";
        _cfg.Save();
        _accessToken = "";
        Volume = null;
        QueueJson = "";
        Error = "";
    }

    /// <summary>Đổi mã/gia hạn. newClientId: lúc đăng nhập mới, lưu Client ID cùng refresh token; null khi gia hạn.</summary>
    private async Task<JsonElement?> TokenAsync(Dictionary<string, string> form, string? newClientId = null)
    {
        using var r = await Http.PostAsync("https://accounts.spotify.com/api/token", new FormUrlEncodedContent(form));
        var body = await r.Content.ReadAsStringAsync();
        if (!r.IsSuccessStatusCode)
        {
            Error = $"Spotify từ chối ({(int)r.StatusCode}): {body}";
            // Refresh token hết hạn/bị thu hồi: phải đăng nhập lại. Lúc đăng nhập mới thất bại thì giữ liên kết cũ.
            if (newClientId == null && body.Contains("invalid_grant")) Unlink();
            return null;
        }
        var j = JsonDocument.Parse(body).RootElement;
        _accessToken = j.GetProperty("access_token").GetString()!;
        _accessExpires = DateTime.UtcNow.AddSeconds(j.GetProperty("expires_in").GetInt32() - 60);
        // Spotify có lúc không trả refresh token mới: khi đó giữ cái cũ.
        if (newClientId != null) _cfg.SpotifyClientId = newClientId;
        if (j.TryGetProperty("refresh_token", out var rt) && rt.GetString() is { Length: > 0 } newRt) _cfg.SpotifyRefreshToken = newRt;
        if (newClientId != null || rt.ValueKind == JsonValueKind.String) _cfg.Save();
        return j;
    }

    // Vòng hỏi 3 giây và lệnh từ điện thoại chạy song song: chỉ cho một luồng gia hạn một lúc.
    // Nếu hai luồng cùng gửi một refresh token cũ, lần thứ hai có thể bị invalid_grant và mất liên kết.
    private readonly SemaphoreSlim _tokenLock = new(1, 1);

    private async Task<bool> EnsureTokenAsync()
    {
        if (!Linked) return false;
        if (_accessToken.Length > 0 && DateTime.UtcNow < _accessExpires) return true;
        await _tokenLock.WaitAsync();
        try
        {
            // Luồng kia có thể vừa gia hạn xong trong lúc mình chờ.
            if (_accessToken.Length > 0 && DateTime.UtcNow < _accessExpires) return true;
            if (!Linked) return false;
            return await TokenAsync(new()
            {
                ["grant_type"] = "refresh_token",
                ["refresh_token"] = _cfg.SpotifyRefreshToken,
                ["client_id"] = _cfg.SpotifyClientId,
            }) != null;
        }
        finally
        {
            _tokenLock.Release();
        }
    }

    /// <summary>Gọi Web API với access token hiện tại; 401 thì bỏ token để lần sau gia hạn.</summary>
    private async Task<HttpResponseMessage> SendAsync(HttpMethod method, string path)
    {
        if (DateTime.UtcNow < _pausedUntil) return new HttpResponseMessage(HttpStatusCode.TooManyRequests);
        using var req = new HttpRequestMessage(method, "https://api.spotify.com/v1/" + path);
        req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", _accessToken);
        var r = await Http.SendAsync(req);
        if (r.StatusCode == HttpStatusCode.Unauthorized) _accessToken = "";
        if (r.StatusCode == HttpStatusCode.TooManyRequests) _pausedUntil = DateTime.UtcNow + RetryDelay(r.Headers.RetryAfter, DateTimeOffset.UtcNow);
        return r;
    }

    /// <summary>Thời gian Spotify bảo chờ (header Retry-After); không có thì 30 giây.</summary>
    public static TimeSpan RetryDelay(RetryConditionHeaderValue? h, DateTimeOffset now) =>
        h?.Delta ?? (h?.Date is { } d && d > now ? d - now : TimeSpan.FromSeconds(30));

    /// <summary>Có cần hỏi lại hàng chờ không: chưa có, vừa sang bài khác, hoặc đã quá 30 giây.</summary>
    public static bool QueueDue(bool have, string track, string lastTrack, TimeSpan age) =>
        !have || track != lastTrack || age >= QueueEvery;

    private async Task<JsonElement?> GetAsync(string path)
    {
        using var r = await SendAsync(HttpMethod.Get, path);
        if (r.StatusCode == HttpStatusCode.NoContent) return null; // không có thiết bị nào đang phát
        if (r.StatusCode == HttpStatusCode.TooManyRequests)
        {
            Error = $"Spotify tạm chặn vì hỏi quá nhiều, tự thử lại lúc {_pausedUntil.ToLocalTime():HH:mm}";
            return null;
        }
        if (!r.IsSuccessStatusCode)
        {
            Error = $"Spotify API {(int)r.StatusCode} ở {path}";
            return null;
        }
        return JsonDocument.Parse(await r.Content.ReadAsStringAsync()).RootElement;
    }

    /// <summary>Đọc hàng chờ và âm lượng; trả về true nếu hàng chờ đổi (cần gửi cho điện thoại).</summary>
    public async Task<bool> PollAsync()
    {
        if (!await EnsureTokenAsync()) return false;
        Error = ""; // lỗi cũ (mất mạng thoáng qua...) tự mất; GetAsync bên dưới ghi lại nếu vẫn lỗi

        var player = await GetAsync("me/player");
        if (player == null && Error.Length > 0) return KeepQueue();
        Volume = player is { } p && p.TryGetProperty("device", out var dev) &&
                 dev.TryGetProperty("volume_percent", out var v) && v.ValueKind == JsonValueKind.Number
            ? v.GetInt32()
            : null;

        var track = player is { } p3 && p3.TryGetProperty("item", out var it) && it.ValueKind == JsonValueKind.Object &&
                    it.TryGetProperty("uri", out var u) ? u.GetString() ?? "" : "";
        if (!QueueDue(QueueJson.Length > 0 && !_queueIsError, track, _queueTrack, DateTime.UtcNow - _queueAt)) return false;
        var queue = await GetAsync("me/player/queue");
        if (queue == null && Error.Length > 0) return KeepQueue();
        _queueTrack = track;
        _queueAt = DateTime.UtcNow;
        static object? Item(JsonElement e) =>
            e.ValueKind != JsonValueKind.Object ? null : new
            {
                title = e.TryGetProperty("name", out var n) ? n.GetString() : "",
                // Bài hát có "artists"; podcast có "show"
                artist = e.TryGetProperty("artists", out var a)
                    ? string.Join(", ", a.EnumerateArray().Select(x => x.GetProperty("name").GetString()))
                    : e.TryGetProperty("show", out var s) && s.TryGetProperty("name", out var sn) ? sn.GetString() : "",
                dur = e.TryGetProperty("duration_ms", out var d) ? Math.Round(d.GetDouble() / 1000) : 0,
            };

        var json = JsonSerializer.Serialize(new
        {
            type = "queue",
            current = queue is { } q && q.TryGetProperty("currently_playing", out var cp) ? Item(cp) : null,
            next = queue is { } q2 && q2.TryGetProperty("queue", out var list)
                ? list.EnumerateArray().Take(20).Select(Item).Where(x => x != null).ToList()
                : [],
        });
        _queueIsError = false;
        if (json == QueueJson) return false;
        QueueJson = json;
        return true;
    }

    /// <summary>
    /// Lỗi (kể cả 429): giữ danh sách đang hiện. Chưa có danh sách thì gửi câu báo lỗi,
    /// để điện thoại không báo nhầm "chưa phát bài nào". Trả về true nếu có tin mới cần gửi.
    /// </summary>
    private bool KeepQueue()
    {
        if (QueueJson.Length > 0 && !_queueIsError) return false;
        var json = JsonSerializer.Serialize(new { type = "queue", current = (object?)null, next = Array.Empty<object>(), error = Error });
        _queueIsError = true;
        if (json == QueueJson) return false;
        QueueJson = json;
        return true;
    }

    /// <summary>Hỏi Spotify mỗi 3 giây (gọi mạng, nên chạy riêng, không làm chậm vòng thông số mỗi giây).</summary>
    public async Task RunAsync(Hub hub, CancellationToken ct)
    {
        while (!ct.IsCancellationRequested)
        {
            try
            {
                if (Linked && await PollAsync()) await hub.BroadcastAsync(QueueJson);
            }
            catch (Exception e)
            {
                Error = "Lỗi khi hỏi Spotify: " + e.Message; // mất mạng: thử lại lần sau
            }
            if (!await Background.PauseAsync(TimeSpan.FromSeconds(3), ct)) break;
        }
    }

    /// <summary>Vị trí (1 = bài kế tiếp) của bài có tên này trong hàng chờ; 0 nếu không có.</summary>
    public static int FindInQueue(IEnumerable<string?> nextTitles, string title) =>
        nextTitles.Select((t, i) => (t, i)).FirstOrDefault(x => x.t == title, (null, -1)).Item2 + 1;

    [System.Diagnostics.Conditional("DEBUG")]
    public static void SelfTest()
    {
        System.Diagnostics.Debug.Assert(FindInQueue(["A", "B", "C"], "A") == 1, "bài kế tiếp phải là 1");
        System.Diagnostics.Debug.Assert(FindInQueue(["A", "B", "B"], "B") == 2, "trùng tên: lấy bài gần nhất");
        System.Diagnostics.Debug.Assert(FindInQueue(["A", "B"], "Z") == 0, "không có bài: 0");
        System.Diagnostics.Debug.Assert(FindInQueue([], "A") == 0, "hàng chờ rỗng: 0");
        var now = DateTimeOffset.UtcNow;
        System.Diagnostics.Debug.Assert(RetryDelay(new RetryConditionHeaderValue(TimeSpan.FromSeconds(120)), now) == TimeSpan.FromSeconds(120), "Retry-After số giây");
        System.Diagnostics.Debug.Assert(RetryDelay(new RetryConditionHeaderValue(now.AddMinutes(5)), now) == TimeSpan.FromMinutes(5), "Retry-After ngày giờ");
        System.Diagnostics.Debug.Assert(RetryDelay(null, now) == TimeSpan.FromSeconds(30), "không có Retry-After: 30 giây");
        System.Diagnostics.Debug.Assert(QueueDue(false, "a", "a", TimeSpan.Zero), "chưa có hàng chờ: hỏi");
        System.Diagnostics.Debug.Assert(QueueDue(true, "b", "a", TimeSpan.Zero), "đổi bài: hỏi ngay");
        System.Diagnostics.Debug.Assert(!QueueDue(true, "a", "a", TimeSpan.FromSeconds(3)), "cùng bài, mới 3 giây: không hỏi");
        System.Diagnostics.Debug.Assert(QueueDue(true, "a", "a", TimeSpan.FromSeconds(30)), "cùng bài, đủ 30 giây: hỏi");
    }

    /// <summary>
    /// Phát bài có tên này trong hàng chờ. Spotify không có lệnh "nhảy tới bài trong hàng chờ",
    /// nên bấm "bài sau" đủ số lần: giữ nguyên danh sách và thứ tự. Vị trí tính theo hàng chờ đọc lại ngay lúc này,
    /// không theo danh sách điện thoại đang thấy (cũ tới 3 giây): bấm hai lần hay bài vừa hết đều không nhảy nhầm.
    /// Trả về true nếu hàng chờ đổi.
    /// </summary>
    public async Task<bool> SkipToAsync(string title)
    {
        if (!await EnsureTokenAsync()) return false;
        var queue = await GetAsync("me/player/queue");
        var titles = queue is { } q && q.TryGetProperty("queue", out var list)
            ? list.EnumerateArray().Take(20).Select(e => e.TryGetProperty("name", out var nm) ? nm.GetString() : null)
            : [];
        var n = FindInQueue(titles, title);
        if (n == 0) return false; // bài đã phát hoặc không còn trong hàng chờ: bỏ qua lệnh
        for (var i = 0; i < n; i++)
        {
            using var r = await SendAsync(HttpMethod.Post, "me/player/next");
            if (!r.IsSuccessStatusCode)
            {
                Error = $"Không chuyển được bài ({(int)r.StatusCode}). Chỉ tài khoản Premium mới điều khiển được.";
                break;
            }
        }
        await Task.Delay(300); // cho Spotify cập nhật hàng chờ rồi mới đọc lại
        return await PollAsync();
    }

    public async Task SetVolumeAsync(int volume)
    {
        if (!await EnsureTokenAsync()) return;
        using var r = await SendAsync(HttpMethod.Put, $"me/player/volume?volume_percent={Math.Clamp(volume, 0, 100)}");
        if (r.IsSuccessStatusCode) Volume = Math.Clamp(volume, 0, 100);
        else Error = $"Không đổi được âm lượng Spotify ({(int)r.StatusCode}). Chỉ tài khoản Premium mới đổi được.";
    }
}
