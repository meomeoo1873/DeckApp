using LibreHardwareMonitor.Hardware;

namespace DeckAgent;

/// <summary>
/// Nhiệt độ CPU/GPU và tải GPU qua LibreHardwareMonitor.
/// GPU (NVIDIA/AMD) đọc được bằng quyền thường; nhiệt độ CPU thường cần chạy agent bằng quyền Admin
/// (thư viện phải nạp driver PawnIO). Thiếu cảm biến nào thì trả null, điện thoại hiện "--".
/// </summary>
public sealed class HardwareSensors
{
    private readonly Computer _pc = new() { IsCpuEnabled = true, IsGpuEnabled = true };
    // Thư viện không chịu được hai luồng đọc cùng lúc (Sampler và dòng in lúc khởi động): đọc lần lượt
    private readonly Lock _gate = new();

    public HardwareSensors() => _pc.Open();

    /// <summary>Lần đọc gần nhất có nhiệt độ CPU không (cho Studio biết có cần hướng dẫn bật không).</summary>
    public bool CpuTempOk { get; private set; }

    /// <summary>Driver PawnIO đã cài chưa: bộ cài tạo khóa dịch vụ này trong registry.</summary>
    public static bool PawnIoInstalled
    {
        get
        {
            using var key = Microsoft.Win32.Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Services\PawnIO");
            return key != null;
        }
    }

    public static bool IsAdmin =>
        new System.Security.Principal.WindowsPrincipal(System.Security.Principal.WindowsIdentity.GetCurrent())
            .IsInRole(System.Security.Principal.WindowsBuiltInRole.Administrator);

    public (double? CpuTemp, double? GpuLoad, double? GpuTemp) Read()
    {
        lock (_gate) return ReadLocked();
    }

    private (double? CpuTemp, double? GpuLoad, double? GpuTemp) ReadLocked()
    {
        double? cpuTemp = null;
        IHardware? gpu = null;
        foreach (var hw in _pc.Hardware)
        {
            hw.Update();
            if (hw.HardwareType == HardwareType.Cpu)
            {
                cpuTemp ??= Pick(hw, SensorType.Temperature, "CPU Package", "Core Average", "Core Max");
            }
            // Ưu tiên card rời; chỉ có card tích hợp (Intel) thì dùng nó.
            else if (hw.HardwareType is HardwareType.GpuNvidia or HardwareType.GpuAmd ||
                     (hw.HardwareType == HardwareType.GpuIntel && gpu == null))
            {
                gpu = hw;
            }
        }

        CpuTempOk = cpuTemp != null;
        return (cpuTemp,
            gpu == null ? null : Pick(gpu, SensorType.Load, "GPU Core", "D3D 3D"),
            gpu == null ? null : Pick(gpu, SensorType.Temperature, "GPU Core", "GPU Hot Spot"));
    }

    /// <summary>Lấy cảm biến theo tên ưu tiên; không có thì lấy cảm biến đầu tiên cùng loại có giá trị.</summary>
    private static double? Pick(IHardware hw, SensorType type, params string[] names)
    {
        var sensors = hw.Sensors.Where(s => s.SensorType == type && s.Value is > 0).ToList();
        var hit = names.Select(n => sensors.FirstOrDefault(s => s.Name == n)).FirstOrDefault(s => s != null)
                  ?? sensors.FirstOrDefault();
        return hit?.Value;
    }

    /// <summary>In một lần lúc khởi động để biết máy này đọc được gì.</summary>
    public void PrintSummary()
    {
        var (cpu, load, temp) = Read();
        string Show(double? v, string unit) => v is { } x ? $"{x:0}{unit}" : "không đọc được";
        var hint = cpu != null ? "" :
            !PawnIoInstalled ? " (cần cài driver PawnIO, xem Studio › Kết nối thiết bị)" :
            !IsAdmin ? " (cần chạy DeckAgent bằng quyền Admin)" : "";
        Console.WriteLine($"  Nhiệt độ CPU: {Show(cpu, "°C")}{hint}");
        Console.WriteLine($"  GPU         : tải {Show(load, "%")}, nhiệt độ {Show(temp, "°C")}");
    }
}
