using System.Security.Cryptography;
using System.Text.Json;

namespace DeckAgent;

/// <summary>Cấu hình lưu ở %APPDATA%\DeckApp\config.json (mã ghép đôi 6 số, tạo ngẫu nhiên lần đầu).</summary>
public sealed class AppConfig
{
    public string Code { get; set; } = "";

    /// <summary>Khóa bí mật để Studio gọi API. Cáp USB (adb reverse) cũng đi vào 127.0.0.1,
    /// nên chỉ kiểm tra "máy mình" là chưa đủ: app khác trên điện thoại cũng gọi được.</summary>
    public string StudioToken { get; set; } = "";

    public static string Dir =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "DeckApp");

    public static string ConfigPath => Path.Combine(Dir, "config.json");
    public static string LayoutPath => Path.Combine(Dir, "layout.json");

    public static AppConfig LoadOrCreate()
    {
        Directory.CreateDirectory(Dir);

        AppConfig? cfg = null;
        if (File.Exists(ConfigPath))
        {
            try
            {
                cfg = JsonSerializer.Deserialize<AppConfig>(File.ReadAllText(ConfigPath));
            }
            catch
            {
                cfg = null;
            }
        }

        cfg ??= new AppConfig();
        var changed = false;
        if (cfg.Code is not { Length: 6 })
        {
            cfg.Code = RandomNumberGenerator.GetInt32(100000, 1000000).ToString();
            changed = true;
        }
        if (cfg.StudioToken is not { Length: 32 })
        {
            cfg.StudioToken = Convert.ToHexString(RandomNumberGenerator.GetBytes(16)).ToLowerInvariant();
            changed = true;
        }
        if (changed)
        {
            var opts = new JsonSerializerOptions { WriteIndented = true };
            File.WriteAllText(ConfigPath, JsonSerializer.Serialize(cfg, opts));
        }

        if (!File.Exists(LayoutPath))
        {
            File.WriteAllText(LayoutPath, DefaultLayout.Json);
        }

        return cfg;
    }
}
