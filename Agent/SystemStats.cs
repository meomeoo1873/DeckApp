using System.Net.NetworkInformation;
using System.Runtime.InteropServices;

namespace DeckAgent;

public sealed record DiskSnap(string Name, string Label, double Pct, double UsedGb, double TotalGb);

public sealed record StatsSnap(
    double Cpu,
    double RamUsedGb,
    double RamTotalGb,
    List<DiskSnap> Disks,
    double NetDown,
    double NetUp,
    double? CpuTemp,
    double? GpuLoad,
    double? GpuTemp);

/// <summary>
/// CPU, RAM, ổ đĩa, mạng đọc bằng API có sẵn của Windows; nhiệt độ và GPU qua HardwareSensors.
/// </summary>
public sealed class SystemStats
{
    private const double Gb = 1024.0 * 1024.0 * 1024.0;

    // ---- CPU ----
    [StructLayout(LayoutKind.Sequential)]
    private struct FileTime
    {
        public uint Low;
        public uint High;
        public ulong Value => ((ulong)High << 32) | Low;
    }

    [DllImport("kernel32.dll")]
    private static extern bool GetSystemTimes(out FileTime idle, out FileTime kernel, out FileTime user);

    private ulong _idle, _kernel, _user;
    private bool _hasCpu;

    private double ReadCpu()
    {
        if (!GetSystemTimes(out var i, out var k, out var u)) return 0;

        double cpu = 0;
        if (_hasCpu)
        {
            var di = i.Value - _idle;
            var dk = k.Value - _kernel; // kernel đã bao gồm thời gian idle
            var du = u.Value - _user;
            var total = dk + du;
            if (total > 0) cpu = ((double)total - di) * 100.0 / total;
        }

        _idle = i.Value;
        _kernel = k.Value;
        _user = u.Value;
        _hasCpu = true;
        return Math.Clamp(cpu, 0, 100);
    }

    // ---- RAM ----
    [StructLayout(LayoutKind.Sequential)]
    private struct MemoryStatusEx
    {
        public uint Length;
        public uint MemoryLoad;
        public ulong TotalPhys;
        public ulong AvailPhys;
        public ulong TotalPageFile;
        public ulong AvailPageFile;
        public ulong TotalVirtual;
        public ulong AvailVirtual;
        public ulong AvailExtendedVirtual;
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GlobalMemoryStatusEx(ref MemoryStatusEx buffer);

    private static (double usedGb, double totalGb) ReadRam()
    {
        var m = new MemoryStatusEx { Length = (uint)Marshal.SizeOf<MemoryStatusEx>() };
        if (!GlobalMemoryStatusEx(ref m)) return (0, 0);
        var total = m.TotalPhys / Gb;
        var used = (m.TotalPhys - m.AvailPhys) / Gb;
        return (used, total);
    }

    // ---- Ổ đĩa ----
    private static List<DiskSnap> ReadDisks()
    {
        var list = new List<DiskSnap>();
        foreach (var d in DriveInfo.GetDrives())
        {
            try
            {
                if (d.DriveType != DriveType.Fixed || !d.IsReady) continue;
                var total = d.TotalSize;
                if (total <= 0) continue;
                var used = total - d.AvailableFreeSpace;

                var label = "";
                try { label = d.VolumeLabel; } catch { /* bỏ qua */ }

                list.Add(new DiskSnap(
                    d.Name.TrimEnd('\\'),
                    label,
                    used * 100.0 / total,
                    used / Gb,
                    total / Gb));
            }
            catch
            {
                // ổ đĩa lỗi hoặc bị ngắt: bỏ qua
            }
        }
        return list;
    }

    // ---- Mạng ----
    private Dictionary<string, (long Rx, long Tx)> _lastNic = new();
    private DateTime _lastNet;
    private bool _hasNet;

    private static bool IsVirtualNic(NetworkInterface nic)
    {
        var text = (nic.Name + " " + nic.Description).ToLowerInvariant();
        return text.Contains("vethernet") ||
               text.Contains("hyper-v") ||
               text.Contains("vmware") ||
               text.Contains("virtualbox") ||
               text.Contains("pseudo") ||
               text.Contains("loopback");
    }

    private (double down, double up) ReadNet()
    {
        // Theo dõi từng card mạng riêng, chỉ tính phần tăng thêm của card có mặt ở cả hai lần đọc.
        // Nhờ vậy cắm thêm VPN hoặc USB tether không làm tốc độ vọt lên bất thường.
        var current = new Dictionary<string, (long Rx, long Tx)>();
        foreach (var nic in NetworkInterface.GetAllNetworkInterfaces())
        {
            if (nic.OperationalStatus != OperationalStatus.Up) continue;
            if (nic.NetworkInterfaceType == NetworkInterfaceType.Loopback ||
                nic.NetworkInterfaceType == NetworkInterfaceType.Tunnel) continue;
            if (IsVirtualNic(nic)) continue;
            try
            {
                var s = nic.GetIPv4Statistics();
                current[nic.Id] = (s.BytesReceived, s.BytesSent);
            }
            catch
            {
                // một số adapter không hỗ trợ
            }
        }

        var now = DateTime.UtcNow;
        double down = 0, up = 0;
        if (_hasNet)
        {
            var dt = (now - _lastNet).TotalSeconds;
            if (dt > 0.1)
            {
                long drx = 0, dtx = 0;
                foreach (var kv in current)
                {
                    if (_lastNic.TryGetValue(kv.Key, out var prev))
                    {
                        drx += Math.Max(0, kv.Value.Rx - prev.Rx);
                        dtx += Math.Max(0, kv.Value.Tx - prev.Tx);
                    }
                }
                down = drx * 8.0 / 1_000_000.0 / dt;
                up = dtx * 8.0 / 1_000_000.0 / dt;
            }
        }

        _lastNic = current;
        _lastNet = now;
        _hasNet = true;
        return (down, up);
    }

    public HardwareSensors? Sensors { get; init; }

    public StatsSnap Sample()
    {
        var cpu = ReadCpu();
        var (usedGb, totalGb) = ReadRam();
        var disks = ReadDisks();
        var (down, up) = ReadNet();
        var (cpuTemp, gpuLoad, gpuTemp) = Sensors?.Read() ?? (null, null, null);
        return new StatsSnap(cpu, usedGb, totalGb, disks, down, up, cpuTemp, gpuLoad, gpuTemp);
    }
}
