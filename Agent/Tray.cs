using System.Diagnostics;
using System.Drawing;
using System.Windows.Forms;

namespace DeckAgent;

/// <summary>
/// Icon ở khay hệ thống (góc phải thanh Taskbar) khi chạy bản cài đặt, vì bản đó không có cửa sổ.
/// Bấm trái: mở cửa sổ Studio. Bấm phải: mở Studio, xem mã ghép đôi, thoát.
/// </summary>
internal static class Tray
{
    static Control? _ui; // nhận lệnh từ luồng khác để chạy trên luồng khay (cửa sổ WinForms chỉ sống trên luồng tạo ra nó)

    public static void Start(AppConfig cfg, Action quit)
    {
        using var ready = new ManualResetEventSlim();
        var thread = new Thread(() =>
        {
            Application.EnableVisualStyles();
            _ui = new Control();
            _ = _ui.Handle;
            ready.Set();
            using var icon = new NotifyIcon
            {
                Icon = Icon.ExtractAssociatedIcon(Environment.ProcessPath!),
                Text = "DeckAgent đang chạy",
                Visible = true,
            };
            using var menu = new ContextMenuStrip();
            menu.Items.Add("Mở Studio", null, (_, _) => StudioWindow.ShowOrActivate(cfg));
            menu.Items.Add($"Mã ghép đôi: {cfg.Code[..3]} {cfg.Code[3..]}").Enabled = false;
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("Thoát DeckAgent", null, (_, _) =>
            {
                icon.Visible = false;
                quit();
                Application.ExitThread();
            });
            icon.ContextMenuStrip = menu;
            icon.MouseClick += (_, e) =>
            {
                if (e.Button == MouseButtons.Left) StudioWindow.ShowOrActivate(cfg);
            };
            Application.Run();
        })
        { IsBackground = true, Name = "Tray" };
        thread.SetApartmentState(ApartmentState.STA); // NotifyIcon cần luồng STA có vòng thông điệp riêng
        thread.Start();
        ready.Wait();
    }

    /// <summary>Mở (hoặc đưa lên trên) cửa sổ Studio, gọi được từ bất kỳ luồng nào.</summary>
    public static void ShowStudio(AppConfig cfg) => _ui?.BeginInvoke(() => StudioWindow.ShowOrActivate(cfg));

    /// <summary>Mở Studio bằng trình duyệt (chạy dotnet run, hoặc máy thiếu WebView2).</summary>
    public static void OpenStudio(AppConfig cfg) =>
        Process.Start(new ProcessStartInfo($"http://localhost:{DeckServer.Port}/studio.html#k={cfg.StudioToken}") { UseShellExecute = true })?.Dispose();

    static int _picking;

    /// <summary>
    /// Hộp chọn file của Windows cho phím Mở ứng dụng (app không có trong menu Start). Trả null nếu bấm Hủy
    /// hoặc hộp đang mở sẵn. Chạy trên luồng STA riêng nên dùng được cả khi chạy bằng dotnet run.
    /// </summary>
    public static Task<string?> PickAppFile()
    {
        if (Interlocked.CompareExchange(ref _picking, 1, 0) == 1) return Task.FromResult<string?>(null);
        var done = new TaskCompletionSource<string?>();
        var thread = new Thread(() =>
        {
            try
            {
                // Cửa sổ chủ vô hình, luôn trên cùng, giữa màn hình: hộp chọn file hiện ra trước Studio thay vì nấp phía sau
                var area = Screen.PrimaryScreen!.WorkingArea;
                using var owner = new Form
                {
                    TopMost = true, ShowInTaskbar = false, FormBorderStyle = FormBorderStyle.None, Opacity = 0,
                    StartPosition = FormStartPosition.Manual, Bounds = new Rectangle(area.X + area.Width / 2, area.Y + area.Height / 3, 1, 1),
                };
                owner.Show();
                owner.Activate();
                using var dialog = new OpenFileDialog
                {
                    Title = "Chọn app cho phím",
                    Filter = "Ứng dụng và lối tắt (.exe, .lnk)|*.exe;*.lnk;*.bat;*.cmd;*.url|Mọi file|*.*",
                    // Giữ nguyên lối tắt (.lnk) thay vì đổi sang file .exe: lối tắt có thể kèm tham số riêng (ví dụ hồ sơ Chrome)
                    DereferenceLinks = false,
                    InitialDirectory = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
                };
                done.SetResult(dialog.ShowDialog(owner) == DialogResult.OK ? dialog.FileName : null);
            }
            catch (Exception e)
            {
                done.SetException(e);
            }
            finally
            {
                _picking = 0;
            }
        })
        { IsBackground = true, Name = "Chọn file" };
        thread.SetApartmentState(ApartmentState.STA); // hộp thoại của Windows cần luồng STA
        thread.Start();
        return done.Task;
    }

    public static void Error(string msg) =>
        MessageBox.Show(msg, "DeckAgent", MessageBoxButtons.OK, MessageBoxIcon.Warning);
}
