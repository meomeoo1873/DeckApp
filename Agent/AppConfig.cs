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

    /// <summary>Mã nhận diện máy này (không bí mật): điện thoại dùng để nhớ khóa riêng cho từng máy tính.</summary>
    public string PcId { get; set; } = "";

    /// <summary>Điện thoại đã ghép bằng cách chạm tên máy rồi bấm Cho phép. Chỉ lưu mã băm của khóa.</summary>
    public List<PairedDevice> Devices { get; set; } = [];

    private static readonly object SaveLock = new();

    private static string Hash(string token) => Convert.ToHexString(SHA256.HashData(System.Text.Encoding.UTF8.GetBytes(token)));

    public List<PairedDevice> DeviceList()
    {
        lock (SaveLock) return [.. Devices];
    }

    public PairedDevice? DeviceByToken(string token)
    {
        var h = System.Text.Encoding.ASCII.GetBytes(Hash(token));
        lock (SaveLock)
            return Devices.FirstOrDefault(d => CryptographicOperations.FixedTimeEquals(System.Text.Encoding.ASCII.GetBytes(d.TokenHash), h));
    }

    /// <summary>Ghép (hoặc ghép lại) một điện thoại, trả về khóa mới để gửi cho nó. Khóa gốc không lưu lại.</summary>
    public string AddDevice(string id, string name)
    {
        var token = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32)).TrimEnd('=').Replace('+', '-').Replace('/', '_');
        lock (SaveLock)
        {
            Devices.RemoveAll(d => d.Id == id);
            Devices.Add(new PairedDevice { Id = id, Name = name, TokenHash = Hash(token), Added = DateTime.Now });
            Save();
        }
        return token;
    }

    public bool RemoveDevice(string id)
    {
        lock (SaveLock)
        {
            if (Devices.RemoveAll(d => d.Id == id) == 0) return false;
            Save();
            return true;
        }
    }

    public void Save()
    {
        lock (SaveLock)
        {
            // Ghi ra file tạm rồi thay: máy tắt giữa chừng cũng không để lại config.json dở dang.
            var tmp = ConfigPath + ".tmp";
            File.WriteAllText(tmp, JsonSerializer.Serialize(this, new JsonSerializerOptions { WriteIndented = true }));
            File.Move(tmp, ConfigPath, overwrite: true);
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
            catch (Exception e) when (e is JsonException or IOException or UnauthorizedAccessException)
            {
                // Giữ lại file hỏng để còn cứu tay được (có liên kết Spotify/Discord), không ghi đè lên nó.
                var bad = ConfigPath + ".bad";
                try { File.Move(ConfigPath, bad, overwrite: true); } catch (IOException) { }
                Console.WriteLine($"config.json bị hỏng, đã tạo cài đặt mới. File cũ để ở: {bad}");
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
        if (cfg.PcId is not { Length: 16 })
        {
            cfg.PcId = Convert.ToHexString(RandomNumberGenerator.GetBytes(8)).ToLowerInvariant();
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

public sealed class PairedDevice
{
    public string Id { get; set; } = "";
    public string Name { get; set; } = "";
    public string TokenHash { get; set; } = "";
    public DateTime Added { get; set; }
}
