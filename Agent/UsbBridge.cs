using System.Diagnostics;

namespace DeckAgent;

/// <summary>
/// Kết nối qua cáp USB: cứ vài giây hỏi `adb devices`; thấy điện thoại đã cho phép gỡ lỗi
/// thì chạy `adb reverse`, để app trên điện thoại gặp agent ở 127.0.0.1.
/// Không đóng gói adb.exe (giấy phép chưa rõ), chỉ tìm adb có sẵn trên máy.
/// </summary>
public sealed class UsbBridge
{
    public sealed record Device(string Serial, string State, bool Forwarded);

    public string? AdbPath { get; } = FindAdb();
    public IReadOnlyList<Device> Devices { get; private set; } = [];

    private readonly HashSet<string> _forwarded = [];

    private static string? FindAdb()
    {
        var dirs = new List<string?>
        {
            Environment.GetEnvironmentVariable("ANDROID_HOME"),
            Environment.GetEnvironmentVariable("ANDROID_SDK_ROOT"),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Android", "Sdk"),
        };
        var candidates = dirs.Where(d => !string.IsNullOrEmpty(d))
            .Select(d => Path.Combine(d!, "platform-tools", "adb.exe"))
            .Concat((Environment.GetEnvironmentVariable("PATH") ?? "")
                .Split(';', StringSplitOptions.RemoveEmptyEntries)
                .Select(p => Path.Combine(p.Trim(), "adb.exe")));
        return candidates.FirstOrDefault(File.Exists);
    }

    /// <summary>Đọc kết quả `adb devices`: mỗi dòng "serial\ttrạng thái" (device, unauthorized, offline…).</summary>
    public static List<(string Serial, string State)> ParseDevices(string output) =>
        output.Split('\n')
            .Select(l => l.Trim().Split('\t'))
            .Where(p => p.Length == 2 && p[0].Length > 0)
            .Select(p => (p[0], p[1]))
            .ToList();

    public async Task RunAsync(CancellationToken ct)
    {
        if (AdbPath == null)
        {
            Console.WriteLine("Không tìm thấy adb.exe: kết nối qua cáp USB tắt. Cài Android SDK Platform Tools để dùng cáp.");
            return;
        }

        while (!ct.IsCancellationRequested)
        {
            try
            {
                var list = ParseDevices(await AdbAsync("devices", ct));
                _forwarded.IntersectWith(list.Select(d => d.Serial)); // rút cáp thì quên, cắm lại sẽ mở lại

                foreach (var (serial, state) in list)
                {
                    if (state != "device" || _forwarded.Contains(serial)) continue;
                    await AdbAsync($"-s {serial} reverse tcp:{DeckServer.Port} tcp:{DeckServer.Port}", ct);
                    _forwarded.Add(serial);
                    Console.WriteLine($"[USB] Đã mở đường cáp cho điện thoại {serial}.");
                }

                Devices = list.Select(d => new Device(d.Serial, d.State, _forwarded.Contains(d.Serial))).ToList();
            }
            catch (OperationCanceledException)
            {
                break;
            }
            catch (Exception e)
            {
                Console.WriteLine($"[USB] Lỗi khi gọi adb: {e.Message}");
            }

            try
            {
                await Task.Delay(TimeSpan.FromSeconds(3), ct);
            }
            catch (OperationCanceledException)
            {
                break;
            }
        }
    }

    private async Task<string> AdbAsync(string args, CancellationToken ct)
    {
        using var p = Process.Start(new ProcessStartInfo(AdbPath!, args)
        {
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            UseShellExecute = false,
            CreateNoWindow = true,
        })!;
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(ct);
        timeout.CancelAfter(TimeSpan.FromSeconds(10)); // adb treo (cáp lỏng) không được làm treo vòng lặp
        string output;
        try
        {
            output = await p.StandardOutput.ReadToEndAsync(timeout.Token);
            await p.WaitForExitAsync(timeout.Token);
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested)
        {
            p.Kill(entireProcessTree: true);
            throw new TimeoutException($"adb {args} quá 10 giây không trả lời");
        }
        if (p.ExitCode != 0) throw new InvalidOperationException((await p.StandardError.ReadToEndAsync(ct)).Trim());
        return output;
    }
}
