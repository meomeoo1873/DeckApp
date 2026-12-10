using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using DeckAgent;

// Bản cài đặt (Release) chạy không có cửa sổ: hiện icon ở khay, ghi ra %APPDATA%\DeckApp\agent.log (mở sau khi chắc chỉ có một DeckAgent).
var headless = GetConsoleWindow() == IntPtr.Zero;
if (!headless) Console.OutputEncoding = Encoding.UTF8;

// Tự kiểm tra (chỉ chạy ở bản Debug; sai thì dừng ngay với thông báo).
Lyrics.SelfTest();
SpotifyLink.SelfTest();
DiscordIpc.SelfTest();
KeyActions.SelfTest();
ObsLink.SelfTest();

// Chương trình khác đang giữ cổng thì dừng ngay, kẻo điện thoại nói chuyện nhầm với nó.
if (IPGlobalProperties.GetIPGlobalProperties().GetActiveTcpListeners().Any(e => e.Port == DeckServer.Port))
{
    if (headless)
    {
        // Bấm shortcut lần nữa khi DeckAgent đang chạy: nhờ bản đang chạy hiện cửa sổ Studio thay vì báo lỗi.
        if ((await GetLocalAsync("/"))?.StartsWith("DeckAgent", StringComparison.Ordinal) == true)
        {
            // Bản đang chạy là bản cũ, chưa có cửa sổ Studio: mở bằng trình duyệt
            if (await GetLocalAsync("/studio-window") == null) Tray.OpenStudio(AppConfig.LoadOrCreate());
            return 0;
        }
        Tray.Error($"Cổng {DeckServer.Port} đang bị chương trình khác dùng. Tắt chương trình đó rồi mở lại DeckAgent.");
        return 1;
    }
    Console.WriteLine($"Cổng {DeckServer.Port} đang bị chương trình khác dùng. Tắt chương trình đó (hoặc DeckAgent đang chạy sẵn) rồi chạy lại.");
    return 1;
}

if (headless)
{
    Directory.CreateDirectory(AppConfig.Dir);
    var log = new StreamWriter(Path.Combine(AppConfig.Dir, "agent.log"), append: false) { AutoFlush = true };
    Console.SetOut(log);
    Console.SetError(log);
}

var cfg = AppConfig.LoadOrCreate();
var hub = new Hub();
var layout = new LayoutStore();
var media = new MediaController();
HardwareSensors? sensors = null;
try
{
    sensors = new HardwareSensors();
}
catch (Exception e)
{
    Console.WriteLine("Không mở được cảm biến nhiệt độ/GPU: " + e.Message);
}
var spotify = new SpotifyLink(cfg);
var sampler = new Sampler(hub, media, sensors, spotify);
var discord = new DiscordLink(cfg, hub);
var audio = new AudioLink(hub);
var obs = new ObsLink(hub);
var keys = new KeyActions(layout, discord, audio, media, obs);
var server = new DeckServer(cfg, hub, layout, sampler, media, spotify, discord, audio, keys, obs);
layout.Changed = async () => await hub.BroadcastAsync(await keys.IconsJsonAsync());
var usb = new UsbBridge();
var discovery = new Discovery(cfg);

// Tìm wwwroot cạnh file .exe, không theo thư mục hiện tại: chạy từ shortcut hay bản cài đặt vẫn mở được Studio.
var builder = WebApplication.CreateBuilder(new WebApplicationOptions { Args = args.Where(a => a != "--background").ToArray(), ContentRootPath = AppContext.BaseDirectory });
builder.WebHost.ConfigureKestrel(o => o.ListenAnyIP(DeckServer.Port));
builder.Logging.SetMinimumLevel(LogLevel.Warning);

var app = builder.Build();

// Studio và API chỉ dành cho chính máy này (điện thoại trong mạng LAN không mở được).
app.Use(async (ctx, next) =>
{
    var path = ctx.Request.Path;
    var local = ctx.Connection.RemoteIpAddress is { } ip && IPAddress.IsLoopback(ip);
    if (!local && !path.StartsWithSegments("/ws") && path != "/" && path != "/hello")
    {
        ctx.Response.StatusCode = StatusCodes.Status403Forbidden;
        return;
    }
    await next();
});

app.UseWebSockets();
// wwwroot/studio.html, studio.css, studio.js. no-cache: cập nhật agent là trình duyệt lấy Studio mới ngay.
app.UseStaticFiles(new StaticFileOptions
{
    OnPrepareResponse = f => f.Context.Response.Headers.CacheControl = "no-cache"
});
app.MapGet("/", () => "DeckAgent đang chạy");
// DeckAgent mở lần hai gọi vào đây (chỉ từ chính máy này, xem đoạn chặn ở trên) rồi tự tắt.
app.MapGet("/studio-window", () =>
{
    if (headless) Tray.ShowStudio(cfg);
    else Tray.OpenStudio(cfg);
    return "ok";
});
app.Map("/ws", async context => await server.HandleAsync(context));
// Điện thoại hỏi ở đây khi UDP không tới được: qua cáp (adb reverse chỉ chuyển TCP), hoặc IP đã nhớ nằm ở mạng con khác
// (hai router nối nhau: tin phát UDP không qua được router). Chỉ trả tên máy và mã máy, như trả lời UDP.
app.MapGet("/hello", () => Results.Text(Discovery.Reply(cfg), "application/json; charset=utf-8"));

var api = app.MapGroup("/api").AddEndpointFilter(async (ctx, next) =>
{
    var sent = Encoding.UTF8.GetBytes(ctx.HttpContext.Request.Headers["X-Studio-Token"].ToString());
    var want = Encoding.UTF8.GetBytes(cfg.StudioToken);
    if (!CryptographicOperations.FixedTimeEquals(sent, want)) return Results.StatusCode(StatusCodes.Status401Unauthorized);
    return await next(ctx);
});

api.MapGet("/layout", () => Results.Text(layout.Raw(), "application/json; charset=utf-8"));

api.MapPut("/layout", async (HttpRequest req) =>
{
    if (req.ContentLength is > 512 * 1024) return Results.BadRequest(new { error = "Layout quá lớn." });
    using var reader = new StreamReader(req.Body, Encoding.UTF8);
    var text = await reader.ReadToEndAsync();
    var error = LayoutStore.Validate(text);
    if (error != null) return Results.BadRequest(new { error });
    layout.Save(text);
    return Results.Ok(new { ok = true });
});

api.MapGet("/status", () => new
{
    machine = Environment.MachineName,
    port = DeckServer.Port,
    code = cfg.Code,
    ips = LocalIps().Select(x => new { ip = x.Ip, nic = x.Nic }),
    phones = hub.Remotes,
    pcName = Discovery.PcName,
    devices = cfg.DeviceList().Select(d => new { id = d.Id, name = d.Name, added = d.Added.ToString("dd/MM/yyyy"), online = hub.HasDevice(d.Id) }),
    layoutPath = AppConfig.LayoutPath,
    usb = new { adb = usb.AdbPath, devices = usb.Devices },
    cpuTemp = new { ok = sensors?.CpuTempOk == true, pawnio = HardwareSensors.PawnIoInstalled, admin = HardwareSensors.IsAdmin },
    spotify = new { linked = spotify.Linked, clientId = cfg.SpotifyClientId, error = spotify.Error, redirectUri = SpotifyLink.RedirectUri },
    discord = new { status = discord.Status, error = discord.Error, clientId = cfg.DiscordClientId, redirectUri = DiscordLink.RedirectUri },
    obs = new { status = obs.Status, scenes = obs.Scenes, audio = obs.AudioNames, sources = obs.SourceNames },
    // Chỉ bản cài đặt (chạy ẩn) mới có công tắc; chạy bằng dotnet run thì Studio ẩn nó đi.
    autostart = new { supported = headless, on = AutoStart.On }
});

// Gỡ điện thoại đã ghép: lần sau nó phải xin Cho phép lại.
api.MapPost("/devices/remove", async (HttpRequest req) =>
{
    var body = await req.ReadFromJsonAsync<Dictionary<string, string>>();
    var id = body?.GetValueOrDefault("id") ?? "";
    if (!cfg.RemoveDevice(id)) return Results.BadRequest(new { error = "Không tìm thấy điện thoại này." });
    hub.Kick(id);
    return Results.Ok(new { ok = true });
});

// Công tắc "Khởi động cùng Windows" trong Studio.
api.MapPost("/autostart", async (HttpRequest req) =>
{
    if (!headless) return Results.BadRequest(new { error = "Chỉ bật được ở bản cài đặt của DeckAgent." });
    var body = await req.ReadFromJsonAsync<Dictionary<string, bool>>();
    if (body == null || !body.TryGetValue("on", out var on)) return Results.BadRequest(new { error = "Thiếu giá trị bật / tắt." });
    AutoStart.Set(on);
    return Results.Ok(new { ok = true });
});

// Liên kết Spotify: Studio gửi Client ID, nhận link đăng nhập rồi mở ở tab mới.
api.MapPost("/spotify/start", async (HttpRequest req) =>
{
    var body = await req.ReadFromJsonAsync<Dictionary<string, string>>();
    var clientId = body?.GetValueOrDefault("clientId")?.Trim() ?? "";
    if (clientId.Length != 32 || !clientId.All(char.IsAsciiLetterOrDigit))
        return Results.BadRequest(new { error = "Client ID gồm 32 chữ và số, chép ở trang app trên developer.spotify.com." });
    return Results.Ok(new { url = spotify.StartLogin(clientId) });
});
api.MapPost("/spotify/unlink", () =>
{
    spotify.Unlink();
    return Results.Ok(new { ok = true });
});

// Discord: Studio gửi Client ID + Client Secret của app người dùng tự tạo; agent tự kết nối với app Discord.
api.MapPost("/discord/setup", async (HttpRequest req) =>
{
    var body = await req.ReadFromJsonAsync<Dictionary<string, string>>();
    var error = discord.Setup(body?.GetValueOrDefault("clientId") ?? "", body?.GetValueOrDefault("clientSecret") ?? "");
    return error == null ? Results.Ok(new { ok = true }) : Results.BadRequest(new { error });
});
api.MapPost("/discord/reconnect", () =>
{
    discord.Reconnect();
    return Results.Ok(new { ok = true });
});
api.MapPost("/discord/unlink", () =>
{
    discord.Unlink();
    return Results.Ok(new { ok = true });
});

// Danh sách app trong menu Start để Studio chọn cho phím mở app.
api.MapGet("/apps", () => KeyActions.StartMenuApps().Select(a => new { name = a.Name, path = a.Path }));
// App không có trong menu Start: Studio nhờ agent mở hộp chọn file của Windows (trang web không tự lấy được đường dẫn file).
api.MapPost("/pick-app", async () => Results.Ok(new { path = await Tray.PickAppFile() }));

// Spotify chuyển trình duyệt về đây sau khi đăng nhập (không có khóa Studio; được bảo vệ bằng "state").
app.MapGet("/spotify/callback", async (string? code, string? state, string? error) =>
{
    var msg = await spotify.FinishLoginAsync(code, state, error);
    return Results.Content(
        $"<!doctype html><meta charset=utf-8><title>DeckApp</title>" +
        $"<body style=\"font:16px system-ui;background:#111421;color:#eef1fb;padding:40px\">{WebUtility.HtmlEncode(msg)}</body>",
        "text/html; charset=utf-8");
});

layout.Watch(hub);
var stopping = app.Lifetime.ApplicationStopping;
Background.Run("Thông số", sampler.RunAsync, stopping);
Background.Run("USB", usb.RunAsync, stopping);
Background.Run("Tìm máy", discovery.RunAsync, stopping);
Background.Run("Spotify", ct => spotify.RunAsync(hub, ct), stopping);
Background.Run("Discord", discord.RunAsync, stopping);
Background.Run("Âm thanh", audio.RunAsync, stopping);
Background.Run("OBS", obs.RunAsync, stopping);
PrintBanner();
if (headless)
{
    Tray.Start(cfg, app.Lifetime.StopApplication);
    // Tự chạy lúc bật máy (--background) thì im lặng; người dùng tự mở từ menu Start thì mở luôn Studio.
    if (!args.Contains("--background")) app.Lifetime.ApplicationStarted.Register(() => Tray.ShowStudio(cfg));
}
app.Run();
return 0;

[DllImport("kernel32.dll")]
static extern IntPtr GetConsoleWindow();

// Hỏi DeckAgent đang chạy trên máy này; lỗi hoặc không có trang đó thì trả về null.
static async Task<string?> GetLocalAsync(string path)
{
    try
    {
        using var http = new HttpClient { Timeout = TimeSpan.FromSeconds(2) };
        return await http.GetStringAsync($"http://localhost:{DeckServer.Port}{path}");
    }
    catch (Exception e) when (e is HttpRequestException or TaskCanceledException)
    {
        return null;
    }
}

static List<(string Ip, string Nic)> LocalIps()
{
    var list = new List<(string, string)>();
    foreach (var nic in NetworkInterface.GetAllNetworkInterfaces())
    {
        if (nic.OperationalStatus != OperationalStatus.Up) continue;
        if (nic.NetworkInterfaceType == NetworkInterfaceType.Loopback) continue;
        foreach (var ua in nic.GetIPProperties().UnicastAddresses)
        {
            if (ua.Address.AddressFamily == AddressFamily.InterNetwork) list.Add((ua.Address.ToString(), nic.Name));
        }
    }
    return list;
}

void PrintBanner()
{
    Console.WriteLine("==================== DeckAgent ====================");
    Console.WriteLine($"  Mã ghép đôi : {cfg.Code}");
    Console.WriteLine($"  Cổng        : {DeckServer.Port}");
    Console.WriteLine("  Địa chỉ IP của máy tính (nhập vào app điện thoại):");
    foreach (var (ip, nic) in LocalIps()) Console.WriteLine($"    {ip,-16} ({nic})");
    sensors?.PrintSummary();
    Console.WriteLine($"  Layout      : {AppConfig.LayoutPath}");
    Console.WriteLine("  Studio (chỉnh layout, Ctrl + bấm để mở):");
    Console.WriteLine($"    http://localhost:{DeckServer.Port}/studio.html#k={cfg.StudioToken}");
    Console.WriteLine("====================================================");
}
