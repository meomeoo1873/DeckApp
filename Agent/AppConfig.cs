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

    /// <summary>Client ID của app Spotify do người dùng tự tạo (PKCE nên không cần client secret).</summary>
    public string SpotifyClientId { get; set; } = "";

    /// <summary>Refresh token Spotify (sống 6 tháng). Ai có nó thì điều khiển được Spotify của bạn: không chia sẻ config.json.</summary>
    public string SpotifyRefreshToken { get; set; } = "";

    /// <summary>App Discord do người dùng tự tạo ở Developer Portal (RPC cần cả client secret để đổi mã đăng nhập).</summary>
    public string DiscordClientId { get; set; } = "";
    public string DiscordClientSecret { get; set; } = "";

    /// <summary>Phiên Discord (giữ quyền điều khiển Discord của bạn: không chia sẻ config.json).</summary>
    public string DiscordAccessToken { get; set; } = "";
    public string DiscordRefreshToken { get; set; } = "";
    public DateTime DiscordTokenExpires { get; set; }

    private static readonly object SaveLock = new();

    public void Save()
    {
        lock (SaveLock)
        {
            var opts = new JsonSerializerOptions { WriteIndented = true };
            File.WriteAllText(ConfigPath, JsonSerializer.Serialize(this, opts));
        }
    }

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
        if (changed) cfg.Save();

        if (!File.Exists(LayoutPath))
        {
            File.WriteAllText(LayoutPath, DefaultLayout.Json);
        }

        return cfg;
    }
}
