using System.Diagnostics;
using System.Drawing;
using System.Windows.Forms;

namespace DeckAgent;

/// <summary>
/// Icon ở khay hệ thống (góc phải thanh Taskbar) khi chạy bản cài đặt, vì bản đó không có cửa sổ.
/// Bấm trái: mở Studio. Bấm phải: mở Studio, xem mã ghép đôi, thoát.
/// </summary>
internal static class Tray
{
    public static void Start(AppConfig cfg, Action quit)
    {
        var thread = new Thread(() =>
        {
            Application.EnableVisualStyles();
            using var icon = new NotifyIcon
            {
                Icon = Icon.ExtractAssociatedIcon(Environment.ProcessPath!),
                Text = "DeckAgent đang chạy",
                Visible = true,
            };
            using var menu = new ContextMenuStrip();
            menu.Items.Add("Mở Studio", null, (_, _) => OpenStudio(cfg));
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
                if (e.Button == MouseButtons.Left) OpenStudio(cfg);
            };
            Application.Run();
        })
        { IsBackground = true, Name = "Tray" };
        thread.SetApartmentState(ApartmentState.STA); // NotifyIcon cần luồng STA có vòng thông điệp riêng
        thread.Start();
    }

    public static void OpenStudio(AppConfig cfg) =>
        Process.Start(new ProcessStartInfo($"http://localhost:{DeckServer.Port}/studio.html#k={cfg.StudioToken}") { UseShellExecute = true })?.Dispose();

    public static void Error(string msg) =>
        MessageBox.Show(msg, "DeckAgent", MessageBoxButtons.OK, MessageBoxIcon.Warning);
}
