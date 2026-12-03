using System.Runtime.InteropServices;
using System.Text.Json;
using NAudio.CoreAudioApi;

namespace DeckAgent;

/// <summary>
/// Âm thanh Windows: danh sách loa/tai nghe, đổi thiết bị phát mặc định, tắt tiếng toàn máy.
/// Gửi cho điện thoại tin {"type":"audio", muted, outputs:[{id,name,def}]} mỗi khi có thay đổi.
/// </summary>
public sealed class AudioLink
{
    private readonly Hub _hub;
    private readonly object _lock = new();

    public AudioLink(Hub hub) => _hub = hub;

    public string Json { get; private set; } = "";

    // Windows không có API công khai để đổi thiết bị mặc định. IPolicyConfig là giao diện nội bộ
    // mà SoundSwitch, EarTrumpet... cùng dùng; chạy trên Windows 7–11.
    // Chỉ cần đúng THỨ TỰ các hàm (vị trí trong bảng hàm COM); tham số các hàm không dùng để IntPtr.
    [ComImport, Guid("f8679f50-850a-41cf-9c72-430f290290c8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IPolicyConfig
    {
        int GetMixFormat(IntPtr a, IntPtr b);
        int GetDeviceFormat(IntPtr a, int b, IntPtr c);
        int ResetDeviceFormat(IntPtr a);
        int SetDeviceFormat(IntPtr a, IntPtr b, IntPtr c);
        int GetProcessingPeriod(IntPtr a, int b, IntPtr c, IntPtr d);
        int SetProcessingPeriod(IntPtr a, IntPtr b);
        int GetShareMode(IntPtr a, IntPtr b);
        int SetShareMode(IntPtr a, IntPtr b);
        int GetPropertyValue(IntPtr a, int b, IntPtr c, IntPtr d);
        int SetPropertyValue(IntPtr a, int b, IntPtr c, IntPtr d);
        int SetDefaultEndpoint([MarshalAs(UnmanagedType.LPWStr)] string deviceId, int role);
    }

    [ComImport, Guid("870af99c-171d-4f9e-af0d-e63df40c2bc9")]
    private class PolicyConfigClient;

    private static MMDevice DefaultOutput(MMDeviceEnumerator e) => e.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia);

    private string Build()
    {
        using var e = new MMDeviceEnumerator();
        string? defId = null;
        var muted = false;
        try
        {
            using var def = DefaultOutput(e);
            defId = def.ID;
            muted = def.AudioEndpointVolume.Mute;
        }
        catch (COMException)
        {
            // không có thiết bị phát nào
        }
        var outputs = e.EnumerateAudioEndPoints(DataFlow.Render, DeviceState.Active)
            .Select(d =>
            {
                using (d) return new { id = d.ID, name = d.FriendlyName, def = d.ID == defId };
            })
            .ToList();
        return JsonSerializer.Serialize(new { type = "audio", muted, outputs });
    }

    public async Task PushAsync()
    {
        string json;
        lock (_lock) json = Build();
        if (json == Json) return;
        Json = json;
        await _hub.BroadcastAsync(json);
    }

    /// <summary>Đổi loa/tai nghe phát mặc định (cho cả nhạc, game và cuộc gọi).</summary>
    public async Task SetOutputAsync(string id)
    {
        lock (_lock)
        {
            using var e = new MMDeviceEnumerator();
            // Chỉ nhận id của thiết bị phát đang hoạt động, không nhận chuỗi lạ từ điện thoại.
            var active = e.EnumerateAudioEndPoints(DataFlow.Render, DeviceState.Active).ToList();
            var known = active.Any(d => d.ID == id);
            foreach (var d in active) d.Dispose();
            if (!known) return;
            var policy = (IPolicyConfig)new PolicyConfigClient();
            try
            {
                for (var role = 0; role < 3; role++) policy.SetDefaultEndpoint(id, role); // console, multimedia, communications
            }
            finally
            {
                Marshal.ReleaseComObject(policy);
            }
        }
        await PushAsync();
    }

    public async Task ToggleMuteAsync()
    {
        lock (_lock)
        {
            using var e = new MMDeviceEnumerator();
            using var def = DefaultOutput(e);
            def.AudioEndpointVolume.Mute = !def.AudioEndpointVolume.Mute;
        }
        await PushAsync();
    }

    /// <summary>Hỏi lại mỗi 2 giây: cắm/rút tai nghe hay đổi trong Windows thì điện thoại cũng thấy.</summary>
    public async Task RunAsync(CancellationToken ct)
    {
        while (!ct.IsCancellationRequested)
        {
            try
            {
                await PushAsync();
            }
            catch (Exception e) when (e is COMException or InvalidCastException or UnauthorizedAccessException)
            {
                // dịch vụ âm thanh Windows đang khởi động lại: thử lần sau
            }
            if (!await Background.PauseAsync(TimeSpan.FromSeconds(2), ct)) break;
        }
    }
}
