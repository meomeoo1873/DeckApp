using System.Collections.Concurrent;
using System.IO.Pipes;
using System.Text.Json;

namespace DeckAgent;

/// <summary>Discord trả lời lệnh bằng evt = ERROR (vd. phiên hết hạn, không có quyền).</summary>
internal sealed class DiscordError(int code, string message) : Exception(message)
{
    public int Code { get; } = code;
}

/// <summary>
/// Kênh nội bộ tới app Discord (named pipe \\.\pipe\discord-ipc-N): đóng/mở khung tin, gửi lệnh và chờ đúng câu trả lời,
/// vòng đọc tin. Mỗi phiên kết nối là một đối tượng mới; DiscordLink lo đăng nhập, trạng thái và lệnh từ điện thoại.
/// </summary>
internal sealed class DiscordIpc : IDisposable
{
    private readonly NamedPipeClientStream _pipe;
    private readonly SemaphoreSlim _write = new(1, 1);
    private readonly ConcurrentDictionary<string, TaskCompletionSource<JsonElement>> _pending = new();

    private DiscordIpc(NamedPipeClientStream pipe) => _pipe = pipe;

    public void Dispose() => _pipe.Dispose();

    /// <summary>Mở kênh tới app Discord đang chạy; null nếu Discord chưa mở.</summary>
    public static async Task<DiscordIpc?> OpenAsync(CancellationToken ct)
    {
        for (var i = 0; i < 10; i++)
        {
            var p = new NamedPipeClientStream(".", $"discord-ipc-{i}", PipeDirection.InOut, PipeOptions.Asynchronous);
            try
            {
                await p.ConnectAsync(300, ct);
                return new DiscordIpc(p);
            }
            catch (Exception e) when (e is TimeoutException or IOException)
            {
                p.Dispose();
            }
        }
        return null;
    }

    // ---------- Khung tin: 4 byte mã lệnh + 4 byte độ dài (little-endian) + JSON ----------

    private static byte[] Frame(int op, object payload)
    {
        var body = JsonSerializer.SerializeToUtf8Bytes(payload);
        var buf = new byte[8 + body.Length];
        BitConverter.TryWriteBytes(buf.AsSpan(0, 4), op);
        BitConverter.TryWriteBytes(buf.AsSpan(4, 4), body.Length);
        body.CopyTo(buf, 8);
        return buf;
    }

    private static async Task<(int Op, JsonElement Body)> ReadFrameAsync(Stream s, CancellationToken ct)
    {
        var head = new byte[8];
        await s.ReadExactlyAsync(head, ct);
        int op = BitConverter.ToInt32(head, 0), len = BitConverter.ToInt32(head, 4);
        if (len is < 0 or > 8 * 1024 * 1024) throw new IOException("Discord gửi khung tin lỗi.");
        var body = new byte[len];
        await s.ReadExactlyAsync(body, ct);
        return (op, JsonDocument.Parse(body).RootElement.Clone());
    }

    /// <summary>Đọc một khung tin (dùng cho lời chào đầu phiên, trước khi vòng đọc chạy).</summary>
    public Task<(int Op, JsonElement Body)> ReadFrameAsync(CancellationToken ct) => ReadFrameAsync(_pipe, ct);

    [System.Diagnostics.Conditional("DEBUG")]
    public static void SelfTest()
    {
        var ms = new MemoryStream(Frame(1, new { cmd = "X", nonce = "n1" }));
        var (op, body) = ReadFrameAsync(ms, default).GetAwaiter().GetResult();
        System.Diagnostics.Debug.Assert(op == 1 && body.GetProperty("nonce").GetString() == "n1", "khung tin Discord đọc sai");
        System.Diagnostics.Debug.Assert(Frame(0, new { }).Length == 10 && Frame(0, new { })[4] == 2, "độ dài khung tin sai");
    }

    public async Task WriteAsync(int op, object payload, CancellationToken ct)
    {
        var buf = Frame(op, payload);
        await _write.WaitAsync(ct);
        try
        {
            await _pipe.WriteAsync(buf, ct);
            await _pipe.FlushAsync(ct);
        }
        finally
        {
            _write.Release();
        }
    }

    /// <summary>Gửi một lệnh và chờ Discord trả lời đúng lệnh đó (khớp bằng nonce).</summary>
    public async Task<JsonElement> CmdAsync(string cmd, object? args, CancellationToken ct, string? evt = null, int timeoutMs = 8000)
    {
        var nonce = Guid.NewGuid().ToString();
        var tcs = new TaskCompletionSource<JsonElement>(TaskCreationOptions.RunContinuationsAsynchronously);
        _pending[nonce] = tcs;
        try
        {
            var payload = new Dictionary<string, object?> { ["cmd"] = cmd, ["args"] = args ?? new { }, ["nonce"] = nonce };
            if (evt != null) payload["evt"] = evt;
            await WriteAsync(1, payload, ct);
            var reply = await tcs.Task.WaitAsync(TimeSpan.FromMilliseconds(timeoutMs), ct);
            var data = reply.TryGetProperty("data", out var d) ? d : default;
            if (reply.TryGetProperty("evt", out var e) && e.GetString() == "ERROR")
            {
                throw new DiscordError(
                    data.ValueKind == JsonValueKind.Object && data.TryGetProperty("code", out var c) ? c.GetInt32() : 0,
                    data.ValueKind == JsonValueKind.Object && data.TryGetProperty("message", out var m) ? m.GetString() ?? cmd : cmd);
            }
            return data;
        }
        finally
        {
            _pending.TryRemove(nonce, out _);
        }
    }

    /// <summary>Đọc tin tới khi mất kết nối (ném lỗi). Trả lời lệnh thì giao cho CmdAsync đang chờ, sự kiện thì gọi onEvent.</summary>
    public async Task ReadLoopAsync(Action<string, JsonElement> onEvent, CancellationToken ct)
    {
        try
        {
            while (true)
            {
                var (op, body) = await ReadFrameAsync(_pipe, ct);
                if (op == 2) throw new IOException("Discord đóng kết nối: " + Str(body, "message"));
                if (op == 3)
                {
                    await WriteAsync(4, body, ct); // PING → PONG
                    continue;
                }
                if (op != 1) continue;
                if (Str(body, "nonce") is { } n && _pending.TryGetValue(n, out var tcs))
                {
                    tcs.TrySetResult(body);
                    continue;
                }
                if (Str(body, "cmd") == "DISPATCH" && Str(body, "evt") is { } evt && body.TryGetProperty("data", out var data))
                    onEvent(evt, data);
            }
        }
        finally
        {
            foreach (var p in _pending.Values) p.TrySetException(new IOException("Mất kết nối với Discord."));
        }
    }

    public static string? Str(JsonElement e, string name) =>
        e.ValueKind == JsonValueKind.Object && e.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;

    public static bool Bool(JsonElement e, string name) =>
        e.ValueKind == JsonValueKind.Object && e.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.True;
}
