using System.Runtime.InteropServices;

namespace DeckAgent;

/// <summary>
/// Âm lượng chung của loa mặc định (Core Audio, có sẵn trong Windows, không cần thư viện).
/// Mỗi lần gọi lấy lại loa mặc định, nên đổi tai nghe/loa giữa chừng vẫn đúng.
/// </summary>
public static class SystemVolume
{
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    private class MMDeviceEnumeratorCom;

    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDeviceEnumerator
    {
        int EnumAudioEndpoints(int dataFlow, int stateMask, out IntPtr devices);
        [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice device);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDevice
    {
        [PreserveSig] int Activate(ref Guid iid, int clsCtx, IntPtr activationParams,
            [MarshalAs(UnmanagedType.IUnknown)] out object endpoint);
    }

    // Thứ tự hàm phải đúng như trong endpointvolume.h (COM gọi theo vị trí).
    [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IAudioEndpointVolume
    {
        int RegisterControlChangeNotify(IntPtr notify);
        int UnregisterControlChangeNotify(IntPtr notify);
        int GetChannelCount(out uint count);
        int SetMasterVolumeLevel(float levelDb, ref Guid context);
        int SetMasterVolumeLevelScalar(float level, ref Guid context);
        int GetMasterVolumeLevel(out float levelDb);
        int GetMasterVolumeLevelScalar(out float level);
        int SetChannelVolumeLevel(uint channel, float levelDb, ref Guid context);
        int SetChannelVolumeLevelScalar(uint channel, float level, ref Guid context);
        int GetChannelVolumeLevel(uint channel, out float levelDb);
        int GetChannelVolumeLevelScalar(uint channel, out float level);
        int SetMute([MarshalAs(UnmanagedType.Bool)] bool mute, ref Guid context);
        int GetMute([MarshalAs(UnmanagedType.Bool)] out bool mute);
    }

    private static IAudioEndpointVolume? Endpoint()
    {
        var enumerator = (IMMDeviceEnumerator)new MMDeviceEnumeratorCom();
        if (enumerator.GetDefaultAudioEndpoint(0 /* eRender */, 1 /* eMultimedia */, out var device) != 0) return null;
        var iid = typeof(IAudioEndpointVolume).GUID;
        if (device.Activate(ref iid, 23 /* CLSCTX_ALL */, IntPtr.Zero, out var ep) != 0) return null;
        return (IAudioEndpointVolume)ep;
    }

    /// <summary>Âm lượng 0..100 và trạng thái tắt tiếng; null khi máy không có loa.</summary>
    public static (int Volume, bool Muted)? Get()
    {
        try
        {
            var ep = Endpoint();
            if (ep == null) return null;
            ep.GetMasterVolumeLevelScalar(out var level);
            ep.GetMute(out var muted);
            return ((int)Math.Round(level * 100), muted);
        }
        catch
        {
            return null;
        }
    }

    public static void Set(int volume)
    {
        var ep = Endpoint();
        if (ep == null) return;
        var ctx = Guid.Empty;
        ep.SetMasterVolumeLevelScalar(Math.Clamp(volume, 0, 100) / 100f, ref ctx);
        if (volume > 0) ep.SetMute(false, ref ctx); // kéo âm lượng lên thì bỏ tắt tiếng, như Windows
    }

    public static void ToggleMute()
    {
        var ep = Endpoint();
        if (ep == null) return;
        ep.GetMute(out var muted);
        var ctx = Guid.Empty;
        ep.SetMute(!muted, ref ctx);
    }
}
