using Windows.Media;
using Windows.Media.Control;

namespace DeckAgent;

public sealed record MediaSnap(
    bool Available,
    string Title,
    string Artist,
    string App,
    bool Playing,
    double Pos,
    double Dur,
    bool? Shuffle,   // null: app nhạc không cho đổi -> điện thoại ẩn nút
    string? Repeat,  // "none" | "track" | "list" | null
    string ArtKey)   // đổi khi ảnh bìa đổi; ảnh gửi riêng trong tin "art"
{
    public static readonly MediaSnap None = new(false, "", "", "", false, 0, 0, null, null, "");
}

/// <summary>
/// Đọc và điều khiển trình phát nhạc đang hoạt động qua SMTC của Windows
/// (Spotify, YouTube trên trình duyệt, Media Player...).
/// </summary>
public sealed class MediaController
{
    private const int MaxArtBytes = 512 * 1024; // ảnh bìa SMTC thường ~20-100 KB; quá lớn thì bỏ

    private GlobalSystemMediaTransportControlsSessionManager? _mgr;
    private string _trackKey = "";
    private int _artTries;

    /// <summary>Ảnh bìa bài hiện tại (base64, thường là JPEG); rỗng nếu không có.</summary>
    public string ArtBase64 { get; private set; } = "";

    private async Task<GlobalSystemMediaTransportControlsSession?> CurrentAsync()
    {
        try
        {
            _mgr ??= await GlobalSystemMediaTransportControlsSessionManager.RequestAsync();
            return _mgr.GetCurrentSession();
        }
        catch
        {
            return null;
        }
    }

    public async Task<MediaSnap> GetAsync()
    {
        try
        {
            var s = await CurrentAsync();
            if (s == null) return MediaSnap.None;

            var props = await s.TryGetMediaPropertiesAsync();
            var timeline = s.GetTimelineProperties();
            var playback = s.GetPlaybackInfo();

            var playing = playback.PlaybackStatus ==
                          GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing;

            var dur = (timeline.EndTime - timeline.StartTime).TotalSeconds;
            var pos = timeline.Position.TotalSeconds;
            if (playing && dur > 0)
            {
                // Position chỉ được cập nhật thỉnh thoảng, nên cộng thêm thời gian đã trôi qua.
                // Chỉ làm khi trình phát có báo độ dài (livestream thì không có mốc thời gian).
                var elapsed = (DateTimeOffset.Now - timeline.LastUpdatedTime).TotalSeconds;
                if (elapsed > 0) pos += elapsed;
            }
            if (dur > 0) pos = Math.Min(pos, dur);
            if (pos < 0) pos = 0;
            if (dur < 0) dur = 0;

            var app = PrettyApp(s.SourceAppUserModelId ?? "");
            await UpdateArtAsync(props, $"{props.Title}\n{props.Artist}\n{app}");

            var controls = playback.Controls;
            bool? shuffle = controls.IsShuffleEnabled ? playback.IsShuffleActive ?? false : null;
            string? repeat = !controls.IsRepeatEnabled ? null : playback.AutoRepeatMode switch
            {
                MediaPlaybackAutoRepeatMode.Track => "track",
                MediaPlaybackAutoRepeatMode.List => "list",
                _ => "none"
            };

            return new MediaSnap(
                true,
                props.Title ?? "",
                props.Artist ?? "",
                app,
                playing,
                pos,
                dur,
                shuffle,
                repeat,
                ArtBase64.Length == 0 ? "" : _trackKey.GetHashCode().ToString("x"));
        }
        catch
        {
            return MediaSnap.None;
        }
    }

    /// <summary>Chỉ đọc ảnh khi đổi bài. App như Spotify gửi ảnh trễ một chút, nên thử lại vài lần.</summary>
    private async Task UpdateArtAsync(GlobalSystemMediaTransportControlsSessionMediaProperties props, string key)
    {
        if (key != _trackKey)
        {
            _trackKey = key;
            ArtBase64 = "";
            _artTries = 0;
        }
        if (ArtBase64.Length > 0 || _artTries >= 5 || props.Thumbnail == null) return;
        _artTries++;
        try
        {
            using var ras = await props.Thumbnail.OpenReadAsync();
            if (ras.Size == 0 || ras.Size > MaxArtBytes) return;
            using var stream = ras.AsStreamForRead();
            using var ms = new MemoryStream();
            await stream.CopyToAsync(ms);
            ArtBase64 = Convert.ToBase64String(ms.ToArray());
        }
        catch
        {
            // thử lại ở giây sau
        }
    }

    /// <summary>Lệnh từ điện thoại. value: giây (media.seek) hoặc 0..100 (media.volume).</summary>
    public async Task ActAsync(string id, double? value)
    {
        try
        {
            switch (id)
            {
                case "media.volume" when value is { } v:
                    SystemVolume.Set((int)Math.Round(v));
                    return;
                case "media.mute":
                    SystemVolume.ToggleMute();
                    return;
            }

            var s = await CurrentAsync();
            if (s == null) return;
            var playback = s.GetPlaybackInfo();
            switch (id)
            {
                case "media.playpause":
                    await s.TryTogglePlayPauseAsync();
                    break;
                case "media.next":
                    await s.TrySkipNextAsync();
                    break;
                case "media.prev":
                    await s.TrySkipPreviousAsync();
                    break;
                case "media.seek" when value is { } sec:
                    var t = s.GetTimelineProperties();
                    await s.TryChangePlaybackPositionAsync((t.StartTime + TimeSpan.FromSeconds(Math.Max(0, sec))).Ticks);
                    break;
                case "media.shuffle":
                    await s.TryChangeShuffleActiveAsync(!(playback.IsShuffleActive ?? false));
                    break;
                case "media.repeat":
                    // Tắt -> lặp cả danh sách -> lặp một bài -> tắt (giống Spotify)
                    await s.TryChangeAutoRepeatModeAsync(playback.AutoRepeatMode switch
                    {
                        MediaPlaybackAutoRepeatMode.None => MediaPlaybackAutoRepeatMode.List,
                        MediaPlaybackAutoRepeatMode.List => MediaPlaybackAutoRepeatMode.Track,
                        _ => MediaPlaybackAutoRepeatMode.None
                    });
                    break;
            }
        }
        catch
        {
            // app nhạc có thể không hỗ trợ lệnh này
        }
    }

    private static string PrettyApp(string id)
    {
        var l = id.ToLowerInvariant();
        if (l.Contains("spotify")) return "Spotify";
        if (l.Contains("chrome")) return "Chrome";
        if (l.Contains("msedge")) return "Edge";
        if (l.Contains("firefox")) return "Firefox";
        if (l.Contains("zune") || l.Contains("media.player")) return "Media Player";
        return id.Length > 24 ? id.Substring(0, 24) : id;
    }
}
