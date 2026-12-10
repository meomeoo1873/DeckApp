using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;

namespace DeckAgent;

/// <summary>
/// Cho điện thoại tự tìm thấy máy này trong mạng Wi-Fi: điện thoại phát "DECKAPP?" (UDP, cùng số cổng 48765),
/// agent trả lời tên máy và mã máy. Qua cáp USB (adb reverse chỉ chuyển TCP) điện thoại hỏi GET /hello thay vì UDP.
/// </summary>
public sealed class Discovery(AppConfig cfg)
{
    public const string Ask = "DECKAPP?";

    /// <summary>Tên máy viết đúng hoa thường (Environment.MachineName luôn viết hoa, cắt còn 15 ký tự).</summary>
    public static string PcName { get; } = Dns.GetHostName();

    public static string Reply(AppConfig cfg) =>
        JsonSerializer.Serialize(new { deckapp = 1, name = PcName, id = cfg.PcId, port = DeckServer.Port });

    public async Task RunAsync(CancellationToken ct)
    {
        using var udp = new UdpClient(new IPEndPoint(IPAddress.Any, DeckServer.Port));
        var reply = Encoding.UTF8.GetBytes(Reply(cfg));
        while (!ct.IsCancellationRequested)
        {
            UdpReceiveResult r;
            try
            {
                r = await udp.ReceiveAsync(ct);
            }
            catch (SocketException)
            {
                continue; // Windows báo lỗi UDP của lần gửi trước (ICMP), không ảnh hưởng gì
            }
            if (r.Buffer.Length != Ask.Length || Encoding.ASCII.GetString(r.Buffer) != Ask) continue;
            try
            {
                await udp.SendAsync(reply, r.RemoteEndPoint, ct);
            }
            catch (SocketException)
            {
            }
        }
    }
}
