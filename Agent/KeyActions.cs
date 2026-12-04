using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace DeckAgent;

/// <summary>
/// Chạy việc của một phím. Điện thoại chỉ gửi VỊ TRÍ phím ("trang/ô"); việc cần làm (đường dẫn app,
/// trang web, tổ hợp phím...) agent đọc từ layout.json do Studio lưu, nên điện thoại không ra lệnh tùy ý được.
/// </summary>
public sealed class KeyActions
{
    private readonly LayoutStore _layout;
    private readonly DiscordLink _discord;
    private readonly AudioLink _audio;
    private readonly MediaController _media;
    private readonly ObsLink _obs;

    public KeyActions(LayoutStore layout, DiscordLink discord, AudioLink audio, MediaController media, ObsLink obs)
    {
        _layout = layout;
        _discord = discord;
        _audio = audio;
        _media = media;
        _obs = obs;
    }

    /// <summary>value = "trang/ô" (số thứ tự trong layout.json, tính từ 0).</summary>
    public async Task PressAsync(string value)
    {
        var parts = value.Split('/');
        if (parts.Length != 2 || !int.TryParse(parts[0], out var p) || !int.TryParse(parts[1], out var w)) return;
        var key = JsonNode.Parse(_layout.Raw())?["pages"]?[p]?["widgets"]?[w] as JsonObject;
        if (key == null) return;
        var kind = (string?)key["kind"] ?? "";
        if (kind == "key.macro")
        {
            // Mỗi bước: {"kind": "key.app", "target": "..."}; nghỉ một chút để app kịp mở/nhận phím.
            foreach (var step in key["steps"]?.AsArray() ?? [])
            {
                if (step is JsonObject s && (string?)s["kind"] is { } sk && sk != "key.macro" && sk != "key.keyfolder")
                    await RunAsync(sk, (string?)s["target"] ?? "");
                await Task.Delay(400);
            }
            return;
        }
        await RunAsync(kind, (string?)key["target"] ?? "");
    }

    private async Task RunAsync(string kind, string target)
    {
        switch (kind)
        {
            case "key.mic":
                await _discord.ActAsync("discord.mute", default);
                break;
            case "key.deafen":
                await _discord.ActAsync("discord.deaf", default);
                break;
            case "key.speaker":
                await _audio.ToggleMuteAsync();
                break;
            case "key.media":
                await _media.ActAsync("media.playpause", null);
                break;
            case "key.app" when target.Length > 0 && (File.Exists(target) || IsStoreApp(target)):
                Open(target);
                break;
            case "key.web" when Uri.TryCreate(target, UriKind.Absolute, out var u) && (u.Scheme == "https" || u.Scheme == "http"):
                Open(u.AbsoluteUri);
                break;
            case "key.folder" when Directory.Exists(target):
                Open(target);
                break;
            case "key.shot":
                Open("ms-screenclip:"); // công cụ cắt màn hình của Windows (như Win + Shift + S)
                break;
            case "key.hotkey":
                if (ParseHotkey(target) is { } vks) SendHotkey(vks);
                break;
            case var k when k.StartsWith("obs.", StringComparison.Ordinal):
                await _obs.ActAsync(kind, target);
                break;
            case "key.text" when target.Length > 0:
                SendText(target);
                break;
        }
    }

    private static void Open(string target)
    {
        try
        {
            Process.Start(new ProcessStartInfo(target) { UseShellExecute = true })?.Dispose();
        }
        catch (Exception e) when (e is System.ComponentModel.Win32Exception or InvalidOperationException)
        {
            Console.WriteLine("Không mở được: " + target + " (" + e.Message + ")");
        }
    }

    // ---------- Tổ hợp phím và gõ chữ (SendInput) ----------

    private static readonly Dictionary<string, ushort> Vk = BuildVk();

    private static Dictionary<string, ushort> BuildVk()
    {
        var d = new Dictionary<string, ushort>(StringComparer.OrdinalIgnoreCase)
        {
            ["ctrl"] = 0x11, ["control"] = 0x11, ["shift"] = 0x10, ["alt"] = 0x12, ["win"] = 0x5B,
            ["enter"] = 0x0D, ["tab"] = 0x09, ["esc"] = 0x1B, ["space"] = 0x20, ["backspace"] = 0x08,
            ["delete"] = 0x2E, ["del"] = 0x2E, ["insert"] = 0x2D, ["home"] = 0x24, ["end"] = 0x23,
            ["pgup"] = 0x21, ["pgdn"] = 0x22, ["up"] = 0x26, ["down"] = 0x28, ["left"] = 0x25, ["right"] = 0x27,
            ["printscreen"] = 0x2C, ["prtsc"] = 0x2C,
            ["playpause"] = 0xB3, ["nexttrack"] = 0xB0, ["prevtrack"] = 0xB1,
            ["volup"] = 0xAF, ["voldown"] = 0xAE, ["volmute"] = 0xAD,
            ["-"] = 0xBD, ["="] = 0xBB, [","] = 0xBC, ["."] = 0xBE, ["/"] = 0xBF, [";"] = 0xBA, ["`"] = 0xC0,
            ["["] = 0xDB, ["]"] = 0xDD, ["\\"] = 0xDC, ["'"] = 0xDE,
        };
        for (var c = 'A'; c <= 'Z'; c++) d[c.ToString()] = c;
        for (var c = '0'; c <= '9'; c++) d[c.ToString()] = c;
        for (var i = 1; i <= 24; i++) d["F" + i] = (ushort)(0x6F + i);
        return d;
    }

    /// <summary>"Ctrl+Shift+M" → mã phím; null nếu có tên phím lạ.</summary>
    public static ushort[]? ParseHotkey(string text)
    {
        var names = text.Split('+', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries);
        if (names.Length == 0) return null;
        var list = new List<ushort>();
        foreach (var n in names)
        {
            if (!Vk.TryGetValue(n, out var v)) return null;
            list.Add(v);
        }
        return [.. list];
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct KEYBDINPUT
    {
        public ushort wVk, wScan;
        public uint dwFlags, time;
        public IntPtr dwExtraInfo;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct MOUSEINPUT
    {
        public int dx, dy;
        public uint mouseData, dwFlags, time;
        public IntPtr dwExtraInfo;
    }

    [StructLayout(LayoutKind.Explicit)]
    private struct InputUnion
    {
        [FieldOffset(0)] public MOUSEINPUT mi;
        [FieldOffset(0)] public KEYBDINPUT ki;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct INPUT
    {
        public uint type; // 1 = bàn phím
        public InputUnion u;
    }

    [DllImport("user32.dll", SetLastError = true)]
    private static extern uint SendInput(uint n, INPUT[] inputs, int size);

    private const uint KeyUp = 0x0002, Unicode = 0x0004, Extended = 0x0001;

    private static INPUT Key(ushort vk, ushort scan, uint flags) =>
        new() { type = 1, u = new InputUnion { ki = new KEYBDINPUT { wVk = vk, wScan = scan, dwFlags = flags } } };

    // Phím mũi tên, Home/End... cần cờ "extended", không thì Windows hiểu thành phím số bên phải.
    private static uint Ext(ushort vk) => vk is >= 0x21 and <= 0x2E or 0x5B ? Extended : 0;

    private static void SendHotkey(ushort[] vks)
    {
        // Nhấn lần lượt, nhả theo thứ tự ngược lại (Ctrl xuống, Shift xuống, M xuống, M lên, Shift lên, Ctrl lên).
        var inputs = vks.Select(v => Key(v, 0, Ext(v)))
            .Concat(vks.Reverse().Select(v => Key(v, 0, Ext(v) | KeyUp)))
            .ToArray();
        SendInput((uint)inputs.Length, inputs, Marshal.SizeOf<INPUT>());
    }

    private static void SendText(string text)
    {
        // Gõ từng ký tự dạng Unicode: tiếng Việt có dấu, emoji đều được, không phụ thuộc bộ gõ đang bật.
        var inputs = text.Replace("\r\n", "\n")
            .SelectMany(ch => ch == '\n'
                ? new[] { Key(0x0D, 0, 0), Key(0x0D, 0, KeyUp) }
                : new[] { Key(0, ch, Unicode), Key(0, ch, Unicode | KeyUp) })
            .ToArray();
        SendInput((uint)inputs.Length, inputs, Marshal.SizeOf<INPUT>());
    }

    // ---------- App trong menu Start (cho Studio chọn) và icon app ----------

    // App Store (MSIX) như Claude, Netflix không có file .lnk: mở bằng "shell:AppsFolder\<AUMID>",
    // AUMID dạng "HọGói_mãsố!App" (dấu ! là dấu hiệu app Store).
    private const string AppsFolder = @"shell:AppsFolder\";

    private static bool IsStoreApp(string target) =>
        target.StartsWith(AppsFolder, StringComparison.OrdinalIgnoreCase) && target.IndexOf('!') > AppsFolder.Length;

    /// <summary>App trong menu Start: lối tắt .lnk, rồi tới app Store chưa có lối tắt cùng tên.</summary>
    public static List<(string Name, string Path)> StartMenuApps()
    {
        var dirs = new[]
        {
            Environment.GetFolderPath(Environment.SpecialFolder.CommonStartMenu),
            Environment.GetFolderPath(Environment.SpecialFolder.StartMenu),
        };
        return dirs.Where(Directory.Exists)
            .SelectMany(d => Directory.EnumerateFiles(d, "*.lnk", SearchOption.AllDirectories))
            .Select(f => (Name: System.IO.Path.GetFileNameWithoutExtension(f), Path: f))
            .Concat(StoreApps())
            .Where(x => !x.Name.Contains("uninstall", StringComparison.OrdinalIgnoreCase) && !x.Name.StartsWith("Gỡ cài đặt"))
            .DistinctBy(x => x.Name, StringComparer.OrdinalIgnoreCase)
            .OrderBy(x => x.Name, StringComparer.CurrentCultureIgnoreCase)
            .ToList();
    }

    // Danh sách app giống menu Start của Windows (Get-StartApps), chỉ lấy app Store.
    private static List<(string Name, string Path)> StoreApps()
    {
        var list = new List<(string Name, string Path)>();
        if (Type.GetTypeFromProgID("Shell.Application") is not { } t) return list;
        dynamic shell = Activator.CreateInstance(t)!;
        try
        {
            var items = shell.NameSpace("shell:AppsFolder").Items();
            for (var i = 0; i < (int)items.Count; i++)
            {
                var item = items.Item(i);
                string name = item.Name, id = item.Path;
                if (IsStoreApp(AppsFolder + id)) list.Add((name, AppsFolder + id));
            }
        }
        catch (Exception e) when (e is COMException or Microsoft.CSharp.RuntimeBinder.RuntimeBinderException)
        {
            Console.WriteLine("Không đọc được danh sách app Store: " + e.Message);
        }
        finally
        {
            Marshal.FinalReleaseComObject(shell);
        }
        return list;
    }

    /// <summary>Icon của file (exe hoặc lối tắt) hay app Store dạng ảnh, do Windows vẽ sẵn; null nếu không lấy được.</summary>
    public static async Task<byte[]?> IconAsync(string path)
    {
        try
        {
            Windows.Storage.Streams.IRandomAccessStreamWithContentType? thumb;
            if (IsStoreApp(path))
            {
                thumb = await StoreLogoAsync(path[AppsFolder.Length..]);
            }
            else
            {
                // WinRT từ chối mở file .lnk: lấy file icon / exe mà lối tắt trỏ tới.
                if (path.EndsWith(".lnk", StringComparison.OrdinalIgnoreCase)) path = ShortcutIconFile(path) ?? path;
                var file = await Windows.Storage.StorageFile.GetFileFromPathAsync(path);
                thumb = await file.GetThumbnailAsync(Windows.Storage.FileProperties.ThumbnailMode.SingleItem, 96);
            }
            using var owned = thumb;
            if (thumb == null || thumb.Size == 0 || thumb.Size > 512 * 1024) return null;
            using var s = thumb.AsStreamForRead();
            using var ms = new MemoryStream();
            await s.CopyToAsync(ms);
            return ms.ToArray();
        }
        catch (Exception e)
        {
            Console.WriteLine($"Không lấy được icon {path}: {e.GetType().Name} {e.Message}");
            return null; // file đã bị xóa, không có quyền...
        }
    }

    // Logo app Store lấy từ gói cài của chính app (của người dùng hiện tại, không cần quyền Admin).
    private static async Task<Windows.Storage.Streams.IRandomAccessStreamWithContentType?> StoreLogoAsync(string aumid)
    {
        var family = aumid[..aumid.IndexOf('!')];
        foreach (var pkg in new Windows.Management.Deployment.PackageManager().FindPackagesForUser(string.Empty, family))
            foreach (var entry in await pkg.GetAppListEntriesAsync())
                if (string.Equals(entry.AppUserModelId, aumid, StringComparison.OrdinalIgnoreCase))
                    return await entry.DisplayInfo.GetLogo(new Windows.Foundation.Size(96, 96)).OpenReadAsync();
        return null;
    }

    private static string? ShortcutIconFile(string lnk)
    {
        if (Type.GetTypeFromProgID("WScript.Shell") is not { } t) return null;
        dynamic shell = Activator.CreateInstance(t)!;
        try
        {
            var s = shell.CreateShortcut(lnk);
            // IconLocation dạng "C:\...\app.ico,0"; trống thì dùng chính file exe.
            var icon = Environment.ExpandEnvironmentVariables(((string)s.IconLocation).Split(',')[0]);
            if (icon.Length > 0 && File.Exists(icon)) return icon;
            var target = Environment.ExpandEnvironmentVariables((string)s.TargetPath);
            return File.Exists(target) ? target : null;
        }
        finally
        {
            Marshal.FinalReleaseComObject(shell);
        }
    }

    // Icon theo đường dẫn app, giữ suốt phiên: mỗi lần điện thoại kết nối hay lưu layout không phải trích lại.
    // shortcut: app đổi icon ở cùng đường dẫn thì phải khởi động lại agent mới thấy icon mới.
    private readonly System.Collections.Concurrent.ConcurrentDictionary<string, string?> _iconCache = new(StringComparer.OrdinalIgnoreCase);

    /// <summary>Tin {"type":"keyicons", icons:{"trang/ô": base64}} cho mọi phím mở app trong layout.</summary>
    public async Task<string> IconsJsonAsync()
    {
        var icons = new Dictionary<string, string>();
        var cache = _iconCache;
        var pages = JsonNode.Parse(_layout.Raw())?["pages"]?.AsArray() ?? [];
        for (var p = 0; p < pages.Count; p++)
        {
            var widgets = pages[p]?["widgets"]?.AsArray() ?? [];
            for (var w = 0; w < widgets.Count; w++)
            {
                if ((string?)widgets[w]?["kind"] != "key.app" || (string?)widgets[w]?["target"] is not { Length: > 0 } t) continue;
                if (!cache.TryGetValue(t, out var b64))
                    cache[t] = b64 = await IconAsync(t) is { } bytes ? Convert.ToBase64String(bytes) : null;
                if (b64 != null) icons[$"{p}/{w}"] = b64;
            }
        }
        return JsonSerializer.Serialize(new { type = "keyicons", icons });
    }

    [Conditional("DEBUG")]
    public static void SelfTest()
    {
        Debug.Assert(Marshal.SizeOf<INPUT>() == (IntPtr.Size == 8 ? 40 : 28), "INPUT sai kích thước: SendInput sẽ không chạy");
        Debug.Assert(ParseHotkey("Ctrl+Shift+M") is [0x11, 0x10, 0x4D], "Ctrl+Shift+M");
        Debug.Assert(ParseHotkey("win + f5") is [0x5B, 0x74], "không phân biệt hoa thường, có khoảng trắng");
        Debug.Assert(ParseHotkey("Ctrl+Foo") == null && ParseHotkey("") == null, "tên phím lạ: null");
        Debug.Assert(IsStoreApp(@"shell:AppsFolder\Claude_pzs8sxrjxfjjc!Claude"), "AUMID app Store");
        Debug.Assert(!IsStoreApp(@"shell:AppsFolder\!x") && !IsStoreApp(@"C:\a!b.exe"), "không phải app Store");
    }
}
