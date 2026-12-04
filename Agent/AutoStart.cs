using Microsoft.Win32;

namespace DeckAgent;

/// <summary>
/// Tự chạy DeckAgent (ẩn, không mở Studio) khi đăng nhập Windows: một dòng trong Run của người dùng hiện tại,
/// không cần quyền Admin. Bộ cài .msi tạo sẵn đúng dòng này; công tắc trong Studio bật / tắt nó.
/// </summary>
internal static class AutoStart
{
    const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    const string Name = "DeckAgent";

    public static bool On
    {
        get
        {
            using var key = Registry.CurrentUser.OpenSubKey(RunKey);
            return key?.GetValue(Name) != null;
        }
    }

    public static void Set(bool on)
    {
        using var key = Registry.CurrentUser.CreateSubKey(RunKey);
        if (on) key.SetValue(Name, $"\"{Environment.ProcessPath}\" --background");
        else key.DeleteValue(Name, throwOnMissingValue: false);
    }
}
