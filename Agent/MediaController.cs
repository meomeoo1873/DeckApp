using Windows.Media.Control;

namespace DeckAgent;

public sealed record MediaSnap(
    bool Available,
    string Title,
    string Artist,
    string App,
    bool Playing,
    double Pos,
    double Dur)
{
    public static readonly MediaSnap None = new(false, "", "", "", false, 0, 0);
}

/// <summary>
/// Đọc và điều khiển trình phát nhạc đang hoạt động qua SMTC của Windows
/// (Spotify, YouTube trên trình duyệt, Media Player...).
/// </summary>
public sealed class MediaController
{
    private GlobalSystemMediaTransportControlsSessionManager? _mgr;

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

            return new MediaSnap(
                true,
                props.Title ?? "",
                props.Artist ?? "",
                PrettyApp(s.SourceAppUserModelId ?? ""),
                playing,
                pos,
                dur);
        }
        catch
        {
            return MediaSnap.None;
        }
    }

    public async Task ActAsync(string id)
    {
        try
        {
            var s = await CurrentAsync();
            if (s == null) return;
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
