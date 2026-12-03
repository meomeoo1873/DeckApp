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

    public Sampler(Hub hub, MediaController media, HardwareSensors? sensors)
    {
        _hub = hub;
        _media = media;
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

    private static string BuildMedia(MediaSnap m)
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
            dur = R(m.Dur)
        });
    }

    /// <summary>Đọc lại trạng thái nhạc ngay và phát đi (gọi sau khi điện thoại bấm nút).</summary>
    public async Task PushMediaAsync()
    {
        MediaJson = BuildMedia(await _media.GetAsync());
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
            try
            {
                await Task.Delay(1000, ct);
            }
            catch (OperationCanceledException)
            {
                break;
            }

            try
            {
                StatsJson = BuildStats(_stats.Sample());
                MediaJson = BuildMedia(await _media.GetAsync());
                await _hub.BroadcastAsync(StatsJson);
                await _hub.BroadcastAsync(MediaJson);
            }
            catch (Exception ex)
            {
                Console.WriteLine("Lỗi khi đọc thông số: " + ex.Message);
            }
        }
    }
}
