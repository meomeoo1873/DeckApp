using System.Collections.Concurrent;
using System.Net.WebSockets;
using System.Text;

namespace DeckAgent;

/// <summary>Một điện thoại đang kết nối. Gửi tin có khóa để hai luồng không gửi chồng nhau.</summary>
public sealed class Client
{
    private readonly WebSocket _ws;
    private readonly SemaphoreSlim _lock = new(1, 1);

    public volatile bool Authed;
    public string Remote { get; }
    /// <summary>Điện thoại đã ghép bằng khóa riêng (null nếu nối bằng mã 6 số).</summary>
    public string? DeviceId { get; set; }

    public Client(WebSocket ws, string remote)
    {
        _ws = ws;
        Remote = remote;
    }

    public async Task SendAsync(string json)
    {
        var bytes = Encoding.UTF8.GetBytes(json);
        // Có hạn chót 5 giây: điện thoại tắt Wi-Fi giữa chừng không được làm treo các điện thoại khác.
        using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(5));
        await _lock.WaitAsync(cts.Token);
        try
        {
            if (_ws.State == WebSocketState.Open)
            {
                await _ws.SendAsync(new ArraySegment<byte>(bytes), WebSocketMessageType.Text, true, cts.Token);
            }
        }
        finally
        {
            _lock.Release();
        }
    }

    /// <summary>
    /// Gửi ảnh chụp trạng thái lúc điện thoại vừa nối. Đọc nội dung khi đã giữ khóa: tin phát chen vào (vd. Discord vừa
    /// "ready") phải chờ và đến sau, không bị trạng thái cũ trong ảnh chụp đè lên rồi kẹt mãi vì không đổi nữa.
    /// </summary>
    public async Task SendSnapshotAsync(Func<Task<string[]>> read)
    {
        using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(15));
        await _lock.WaitAsync(cts.Token);
        try
        {
            foreach (var json in await read())
            {
                if (json == "" || _ws.State != WebSocketState.Open) continue;
                await _ws.SendAsync(new ArraySegment<byte>(Encoding.UTF8.GetBytes(json)), WebSocketMessageType.Text, true, cts.Token);
            }
        }
        finally
        {
            _lock.Release();
        }
    }

    /// <summary>Cắt hẳn kết nối (dùng khi điện thoại không còn phản hồi).</summary>
    public void Abort()
    {
        try
        {
            _ws.Abort();
        }
        catch
        {
            // đã đóng rồi
        }
    }

    /// <summary>Đọc một tin nhắn văn bản hoàn chỉnh. Trả về null nếu bên kia đóng kết nối hoặc tin quá lớn.</summary>
    public static async Task<string?> ReceiveTextAsync(WebSocket ws, CancellationToken ct)
    {
        var buf = new byte[4096];
        using var ms = new MemoryStream();
        while (true)
        {
            var r = await ws.ReceiveAsync(new ArraySegment<byte>(buf), ct);
            if (r.MessageType == WebSocketMessageType.Close) return null;
            ms.Write(buf, 0, r.Count);
            if (ms.Length > 65536) return null;
            if (r.EndOfMessage) return Encoding.UTF8.GetString(ms.ToArray());
        }
    }
}

/// <summary>Danh sách điện thoại đã ghép đôi thành công; dùng để phát tin cho tất cả.</summary>
public sealed class Hub
{
    private readonly ConcurrentDictionary<Client, byte> _clients = new();

    /// <summary>Địa chỉ các điện thoại đã ghép đôi (cho Studio hiển thị).</summary>
    public List<string> Remotes => _clients.Keys.Where(c => c.Authed).Select(c => c.Remote).ToList();

    public bool HasDevice(string id) => _clients.Keys.Any(c => c.Authed && c.DeviceId == id);

    /// <summary>Gỡ điện thoại trong Studio: cắt luôn kết nối đang mở của nó.</summary>
    public void Kick(string id)
    {
        foreach (var c in _clients.Keys.Where(c => c.DeviceId == id)) c.Abort();
    }

    public void Add(Client c) => _clients[c] = 0;

    public void Remove(Client c) => _clients.TryRemove(c, out _);

    public async Task BroadcastAsync(string json)
    {
        var tasks = new List<Task>();
        foreach (var c in _clients.Keys)
        {
            if (c.Authed) tasks.Add(SafeSend(c, json));
        }
        await Task.WhenAll(tasks);
    }

    private async Task SafeSend(Client c, string json)
    {
        try
        {
            await c.SendAsync(json);
        }
        catch
        {
            c.Abort();
            Remove(c);
        }
    }
}
