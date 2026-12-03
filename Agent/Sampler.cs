using System.Text.Json;

namespace DeckAgent;

/// <summary>Mỗi giây đọc thông số máy và trạng thái nhạc rồi phát cho các điện thoại đang kết nối.</summary>
public sealed class Sampler
{
    private readonly SystemStats _stats;
    private readonly MediaController _media;
    private readonly Hub _hub;

    public string StatsJson { get; private set; } = "";
    public string MediaJson { get; private set; } = "";

    private readonly SpotifyLink _spotify;

    public Sampler(Hub hub, MediaController media, HardwareSensors? sensors, SpotifyLink spotify)
    {
        _hub = hub;
        _media = media;
        _spotify = spotify;
        _stats = new SystemStats { Sensors = sensors };
    }

    private static double R(double v) => Math.Round(v, 1);
    private static double? R(double? v) => v is { } x ? Math.Round(x, 1) : null;

    private static string BuildStats(StatsSnap s)
    {
        var disks = s.Disks.Select(d => new
        {
            name = d.Name,
            label = d.Label,
            pct = R(d.Pct),
            usedGb = R(d.UsedGb),
            totalGb = R(d.TotalGb)
        }).ToList();

        return JsonSerializer.Serialize(new
        {
            type = "stats",
            cpu = R(s.Cpu),
            ramUsedGb = R(s.RamUsedGb),
            ramTotalGb = R(s.RamTotalGb),
            disks,
            netDown = R(s.NetDown),
            netUp = R(s.NetUp),
            cpuTemp = R(s.CpuTemp), // null khi không đọc được (thường do thiếu quyền Admin)
            gpu = s.GpuLoad == null && s.GpuTemp == null ? null : new { load = R(s.GpuLoad), temp = R(s.GpuTemp) }
        });
    }

    private string BuildMedia(MediaSnap m)
    {
        return JsonSerializer.Serialize(new
        {
            type = "media",
            available = m.Available,
            title = m.Title,
            artist = m.Artist,
            app = m.App,
            playing = m.Playing,
            pos = R(m.Pos),
            dur = R(m.Dur),
            shuffle = m.Shuffle,
            repeat = m.Repeat,
            artKey = m.ArtKey,
            // Âm lượng của Spotify (chỉ khi đã liên kết và nhạc đang phát từ Spotify); null thì điện thoại ẩn thanh âm lượng.
            volume = m.App == "Spotify" ? _spotify.Volume : null
        });
    }

    /// <summary>Ảnh bìa gửi riêng, chỉ khi đổi bài (không gửi mỗi giây vì nặng hơn nhiều).</summary>
    public string ArtJson { get; private set; } = "";
    private readonly Lyrics _lyrics = new();
    public string LyricsJson => _lyrics.Json;
    private string _artKey = "";

    // Vòng mỗi giây và nút bấm trên điện thoại cùng gọi PushMediaAsync: cho chạy lần lượt,
    // kẻo cùng đổi ảnh bìa/lời bài hát hai lần.
    private readonly SemaphoreSlim _mediaLock = new(1, 1);

    /// <summary>Đọc trạng thái nhạc và phát đi (mỗi giây, và ngay sau khi điện thoại bấm nút).</summary>
    public async Task PushMediaAsync()
    {
        await _mediaLock.WaitAsync();
        try
        {
            await PushMediaCoreAsync();
        }
        finally
        {
            _mediaLock.Release();
        }
    }

    private async Task PushMediaCoreAsync()
    {
        var snap = await _media.GetAsync();
        MediaJson = BuildMedia(snap);
        _lyrics.OnTrack(snap, json => _hub.BroadcastAsync(json));
        if (snap.ArtKey != _artKey)
        {
            _artKey = snap.ArtKey;
            ArtJson = snap.ArtKey.Length == 0 ? "" :
                JsonSerializer.Serialize(new { type = "art", key = snap.ArtKey, data = _media.ArtBase64 });
            if (ArtJson.Length > 0) await _hub.BroadcastAsync(ArtJson);
        }
        await _hub.BroadcastAsync(MediaJson);
    }

    public async Task RunAsync(CancellationToken ct)
    {
        try
        {
            _stats.Sample(); // lần đọc đầu chỉ để lấy mốc so sánh
        }
        catch (Exception ex)
        {
            Console.WriteLine("Lỗi khởi tạo thông số: " + ex.Message);
        }

        while (!ct.IsCancellationRequested)
        {
            if (!await Background.PauseAsync(TimeSpan.FromSeconds(1), ct)) break;

            try
            {
                StatsJson = BuildStats(_stats.Sample());
                await _hub.BroadcastAsync(StatsJson);
                await PushMediaAsync();
            }
            catch (Exception ex)
            {
                Console.WriteLine("Lỗi khi đọc thông số: " + ex.Message);
            }
        }
    }
}
