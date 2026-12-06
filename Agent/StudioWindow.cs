using System.Diagnostics;
using System.Drawing;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace DeckAgent;

/// <summary>
/// Cửa sổ "DeckApp Studio" của bản cài đặt: hiện Studio bằng WebView2 (bộ hiển thị web có sẵn trong Windows 11),
/// không mở trình duyệt. Đóng cửa sổ thì DeckAgent vẫn chạy ở khay. Chỉ dùng trên luồng khay (Tray).
/// </summary>
internal sealed class StudioWindow : Form
{
    static StudioWindow? _open;
    static readonly string BoundsPath = Path.Combine(AppConfig.Dir, "window.txt");

    readonly string _home;

    public static void ShowOrActivate(AppConfig cfg)
    {
        if (_open is { IsDisposed: false } w)
        {
            if (w.WindowState == FormWindowState.Minimized) w.WindowState = FormWindowState.Normal;
            w.Activate();
            return;
        }
        _open = new StudioWindow(cfg);
        _open.Show();
        _open.Activate();
    }

    StudioWindow(AppConfig cfg)
    {
        _home = $"http://localhost:{DeckServer.Port}/";
        Text = "DeckApp Studio";
        Icon = Icon.ExtractAssociatedIcon(Environment.ProcessPath!);
        BackColor = Color.FromArgb(20, 21, 23); // cùng màu nền tối của Studio (--desk)
        MinimumSize = new Size(900, 600);
        LoadBounds();

        var web = new WebView2
        {
            Dock = DockStyle.Fill,
            DefaultBackgroundColor = BackColor,
            // Mặc định WebView2 ghi dữ liệu cạnh file .exe (Program Files, không ghi được): để ở %LOCALAPPDATA%\DeckApp
            CreationProperties = new CoreWebView2CreationProperties
            {
                UserDataFolder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "DeckApp", "WebView2"),
            },
        };
        Controls.Add(web);

        web.CoreWebView2InitializationCompleted += (_, e) =>
        {
            if (!e.IsSuccess)
            {
                // Máy thiếu WebView2: vẫn dùng được Studio qua trình duyệt như trước
                Console.WriteLine("Không mở được WebView2: " + e.InitializationException?.Message);
                Tray.OpenStudio(cfg);
                Close();
                return;
            }
            var core = web.CoreWebView2;
            core.Settings.AreDevToolsEnabled = false;
            // Link ra ngoài (trang Spotify/Discord, đăng nhập Spotify) mở bằng trình duyệt của người dùng
            core.NewWindowRequested += (_, a) =>
            {
                a.Handled = true;
                OpenExternal(a.Uri);
            };
            core.NavigationStarting += (_, a) =>
            {
                if (a.Uri.StartsWith(_home, StringComparison.OrdinalIgnoreCase)) return;
                a.Cancel = true;
                OpenExternal(a.Uri);
            };
        };
        web.Source = new Uri($"{_home}studio.html#k={cfg.StudioToken}");

        FormClosing += (_, _) => SaveBounds();
    }

    static void OpenExternal(string uri)
    {
        if (uri.StartsWith("http://", StringComparison.OrdinalIgnoreCase) || uri.StartsWith("https://", StringComparison.OrdinalIgnoreCase))
            Process.Start(new ProcessStartInfo(uri) { UseShellExecute = true })?.Dispose();
    }

    // Nhớ kích thước, vị trí, phóng to hay không giữa các lần mở: "x,y,rộng,cao,1|0"
    void LoadBounds()
    {
        StartPosition = FormStartPosition.CenterScreen;
        Size = new Size(1280, 820);
        try
        {
            var p = File.ReadAllText(BoundsPath).Split(',').Select(int.Parse).ToArray();
            var r = new Rectangle(p[0], p[1], p[2], p[3]);
            // Màn hình phụ đã rút ra thì bỏ vị trí cũ, kẻo cửa sổ nằm ngoài màn hình
            if (!Screen.AllScreens.Any(s => s.WorkingArea.IntersectsWith(r))) return;
            StartPosition = FormStartPosition.Manual;
            Bounds = r;
            if (p[4] == 1) WindowState = FormWindowState.Maximized;
        }
        catch (Exception e) when (e is IOException or FormatException or IndexOutOfRangeException or UnauthorizedAccessException)
        {
            // Chưa có file hoặc file hỏng: dùng kích thước mặc định
        }
    }

    void SaveBounds()
    {
        var r = WindowState == FormWindowState.Normal ? Bounds : RestoreBounds;
        try
        {
            File.WriteAllText(BoundsPath, $"{r.X},{r.Y},{r.Width},{r.Height},{(WindowState == FormWindowState.Maximized ? 1 : 0)}");
        }
        catch (IOException)
        {
            // Không lưu được vị trí cửa sổ thì thôi, lần sau mở ở giữa màn hình
        }
    }
}
