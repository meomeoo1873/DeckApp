using System.Text.Json;
using System.Text.Json.Nodes;

namespace DeckAgent;

/// <summary>
/// Đọc layout.json, kiểm tra hợp lệ, và đẩy sang điện thoại mỗi khi file được lưu.
/// Đây là bước đệm cho trình chỉnh layout sau này: trình chỉnh chỉ cần ghi file này.
/// </summary>
public sealed class LayoutStore
{
    private string _lastGood = DefaultLayout.Json;
    private FileSystemWatcher? _watcher;
    private CancellationTokenSource? _pending;

    private bool TryLoad()
    {
        try
        {
            var text = File.ReadAllText(AppConfig.LayoutPath);
            if (JsonNode.Parse(text) is not JsonObject) return false;
            _lastGood = text;
            return true;
        }
        catch
        {
            // file đang được ghi dở hoặc sai cú pháp: giữ bản hợp lệ gần nhất
            return false;
        }
    }

    /// <summary>Nội dung layout hợp lệ gần nhất (dùng cho Studio).</summary>
    public string Raw()
    {
        TryLoad();
        return _lastGood;
    }

    /// <summary>Kiểm tra layout do Studio gửi lên. Trả về câu báo lỗi, hoặc null nếu hợp lệ.</summary>
    public static string? Validate(string text)
    {
        JsonNode? root;
        try
        {
            root = JsonNode.Parse(text);
        }
        catch (JsonException e)
        {
            return "JSON sai cú pháp: " + e.Message;
        }

        if (root is not JsonObject obj || obj["pages"] is not JsonArray pages) return "Thiếu mảng \"pages\".";
        if (pages.Count is < 1 or > 20) return "Cần từ 1 đến 20 trang.";

        foreach (var pageNode in pages)
        {
            if (pageNode is not JsonObject page) return "Mỗi trang phải là một object.";
            int cols = Int(page["cols"]), rows = Int(page["rows"]);
            if (cols is < 1 or > 48 || rows is < 1 or > 48) return "cols và rows phải từ 1 đến 48.";
            if (page["widgets"] is not JsonArray widgets) return "Trang thiếu mảng \"widgets\".";

            foreach (var widgetNode in widgets)
            {
                if (widgetNode is not JsonObject w) return "Mỗi widget phải là một object.";
                if (w["kind"] is not JsonValue kindVal || !kindVal.TryGetValue<string>(out var kind) ||
                    string.IsNullOrWhiteSpace(kind) || kind.Length > 40)
                {
                    return "Widget thiếu \"kind\".";
                }
                int x = Int(w["x"]), y = Int(w["y"]), ww = Int(w["w"]), h = Int(w["h"]);
                if (x < 0 || y < 0 || ww < 1 || h < 1 || x + ww > cols || y + h > rows)
                {
                    return $"Widget \"{kind}\" nằm ngoài lưới {cols}×{rows}.";
                }
            }
        }
        return null;
    }

    private static int Int(JsonNode? n)
    {
        try
        {
            return n is JsonValue v && v.TryGetValue<int>(out var i) ? i : -1;
        }
        catch
        {
            return -1;
        }
    }

    /// <summary>Ghi layout (đã kiểm tra). Ghi ra file tạm rồi đổi tên để điện thoại không bao giờ đọc file ghi dở.
    /// FileSystemWatcher sẽ tự đẩy bản mới sang điện thoại.</summary>
    public void Save(string text)
    {
        var tmp = AppConfig.LayoutPath + ".tmp";
        File.WriteAllText(tmp, text);
        File.Move(tmp, AppConfig.LayoutPath, overwrite: true);
        _lastGood = text;
    }

    /// <summary>Tin nhắn {"type":"layout","layout":{...}} để gửi cho điện thoại.</summary>
    public string Message()
    {
        TryLoad();
        var node = JsonNode.Parse(_lastGood);
        var msg = new JsonObject
        {
            ["type"] = "layout",
            ["layout"] = node
        };
        return msg.ToJsonString();
    }

    /// <summary>Gọi sau mỗi lần layout đổi và đã gửi đi (ví dụ: gửi lại icon các phím mở app).</summary>
    public Func<Task>? Changed { get; set; }

    public void Watch(Hub hub)
    {
        _watcher = new FileSystemWatcher(AppConfig.Dir, "layout.json")
        {
            NotifyFilter = NotifyFilters.LastWrite | NotifyFilters.Size | NotifyFilters.FileName,
            EnableRaisingEvents = true
        };

        void Trigger()
        {
            var cts = new CancellationTokenSource();
            var old = Interlocked.Exchange(ref _pending, cts);
            old?.Cancel();
            old?.Dispose();
            _ = Task.Run(async () =>
            {
                try
                {
                    await Task.Delay(400, cts.Token); // chờ trình soạn thảo ghi xong
                    await hub.BroadcastAsync(Message());
                    if (Changed != null) await Changed();
                    Console.WriteLine("Layout đã cập nhật, đã gửi sang điện thoại.");
                }
                catch (OperationCanceledException)
                {
                }
            });
        }

        _watcher.Changed += (_, _) => Trigger();
        _watcher.Created += (_, _) => Trigger();
        _watcher.Renamed += (_, _) => Trigger();
    }
}
