using System.Collections.Concurrent;
using System.Diagnostics;
using System.Net.WebSockets;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace DeckAgent;

/// <summary>
/// Điều khiển OBS Studio qua obs-websocket (có sẵn trong OBS 28 trở lên), ws://127.0.0.1:4455.
/// Mật khẩu đọc từ file cấu hình của chính OBS trên máy này: người dùng chỉ cần bật máy chủ WebSocket trong OBS.
/// Gửi cho điện thoại {"type":"obs", status, rec, live, scene, scenes, audio, sources...} mỗi khi OBS đổi trạng thái.
/// </summary>
public sealed class ObsLink
{
    private readonly Hub _hub;
    private readonly SemaphoreSlim _sendLock = new(1, 1), _refreshLock = new(1, 1);
    private readonly ConcurrentDictionary<string, TaskCompletionSource<JsonObject>> _pending = new();
    private ClientWebSocket? _ws;
    private int _seq, _refreshQueued;
    private State _st = State.Empty;

    public ObsLink(Hub hub) => _hub = hub;

    /// <summary>off: OBS chưa mở · disabled: chưa bật máy chủ WebSocket · auth: sai mật khẩu · ready.</summary>
    public string Status { get; private set; } = "off";
    public string Json { get; private set; } = "";
    public IReadOnlyList<string> Scenes => _st.Scenes;
    public IEnumerable<string> AudioNames => _st.Audio.Select(a => a.Name);
    public IReadOnlyList<string> SourceNames => _st.AllSources;

    private sealed record State(
        List<string> Scenes, string Scene, bool Rec, bool RecPaused, long RecMs, bool Live, long LiveMs, bool Vcam, bool? Replay,
        List<(string Name, bool Muted)> Audio, List<(string Name, int Id, bool On)> Items, List<string> AllSources)
    {
        public static readonly State Empty = new([], "", false, false, 0, false, 0, false, null, [], [], []);
    }

    private sealed class ObsError(string message) : Exception(message);

    // ---------- Kết nối ----------

    private static string ConfigPath => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "obs-studio", "plugin_config", "obs-websocket", "config.json");

    private static (int Port, string Password) ReadObsConfig()
    {
        try
        {
            var j = JsonNode.Parse(File.ReadAllText(ConfigPath));
            return ((int?)j?["server_port"] ?? 4455, (string?)j?["server_password"] ?? "");
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException)
        {
            return (4455, "");
        }
    }

    /// <summary>Mã xác thực của obs-websocket: base64(sha256(base64(sha256(mật khẩu + salt)) + challenge)).</summary>
    public static string AuthString(string password, string salt, string challenge)
    {
        static string B64Sha(string s) => Convert.ToBase64String(SHA256.HashData(Encoding.UTF8.GetBytes(s)));
        return B64Sha(B64Sha(password + salt) + challenge);
    }

    private static async Task<(JsonObject? Msg, int? Close)> ReceiveAsync(ClientWebSocket ws, CancellationToken ct)
    {
        var buf = new byte[16 * 1024];
        using var ms = new MemoryStream();
        while (true)
        {
            var r = await ws.ReceiveAsync(buf, ct);
            if (r.MessageType == WebSocketMessageType.Close) return (null, (int?)ws.CloseStatus);
            ms.Write(buf, 0, r.Count);
            if (r.EndOfMessage) return (JsonNode.Parse(ms.ToArray()) as JsonObject, null);
        }
    }

    private async Task SendAsync(int op, JsonObject d)
    {
        var ws = _ws ?? throw new ObsError("Chưa nối OBS");
        var bytes = Encoding.UTF8.GetBytes(new JsonObject { ["op"] = op, ["d"] = d }.ToJsonString());
        await _sendLock.WaitAsync();
        try
        {
            await ws.SendAsync(bytes, WebSocketMessageType.Text, true, CancellationToken.None);
        }
        finally
        {
            _sendLock.Release();
        }
    }

    /// <summary>Gửi một yêu cầu, chờ OBS trả lời; OBS báo lỗi thì ném ObsError.</summary>
    private async Task<JsonObject> ReqAsync(string type, JsonObject? data = null)
    {
        var id = Interlocked.Increment(ref _seq).ToString();
        var tcs = new TaskCompletionSource<JsonObject>(TaskCreationOptions.RunContinuationsAsynchronously);
        _pending[id] = tcs;
        try
        {
            var d = new JsonObject { ["requestType"] = type, ["requestId"] = id };
            if (data != null) d["requestData"] = data;
            await SendAsync(6, d);
            return await tcs.Task.WaitAsync(TimeSpan.FromSeconds(5));
        }
        finally
        {
            _pending.TryRemove(id, out _);
        }
    }

    private async Task<JsonObject?> TryReqAsync(string type, JsonObject? data = null)
    {
        try
        {
            return await ReqAsync(type, data);
        }
        catch (ObsError)
        {
            return null;
        }
    }

    public async Task RunAsync(CancellationToken ct)
    {
        while (!ct.IsCancellationRequested)
        {
            var (port, password) = ReadObsConfig();
            var ws = new ClientWebSocket();
            ws.Options.AddSubProtocol("obswebsocket.json");
            try
            {
                await ws.ConnectAsync(new Uri($"ws://127.0.0.1:{port}"), ct);
                var (hello, _) = await ReceiveAsync(ws, ct);
                var identify = new JsonObject { ["rpcVersion"] = 1 };
                if (hello?["d"]?["authentication"] is JsonObject a)
                    identify["authentication"] = AuthString(password, (string?)a["salt"] ?? "", (string?)a["challenge"] ?? "");
                _ws = ws;
                await SendAsync(1, identify);
                var (ok, close) = await ReceiveAsync(ws, ct);
                if ((int?)ok?["op"] != 2)
                {
                    await SetStatusAsync(close == 4009 ? "auth" : "disabled");
                }
                else
                {
                    await SetStatusAsync("ready");
                    QueueRefresh();
                    await ReadLoopAsync(ws, ct);
                }
            }
            catch (Exception e) when (e is WebSocketException or ObsError or JsonException or IOException)
            {
                // OBS đang chạy mà không nối được: máy chủ WebSocket trong OBS chưa bật.
                await SetStatusAsync(Process.GetProcessesByName("obs64").Length > 0 ? "disabled" : "off");
            }
            catch (OperationCanceledException)
            {
                break;
            }
            finally
            {
                _ws = null;
                foreach (var p in _pending.Values) p.TrySetException(new ObsError("Mất kết nối OBS"));
                ws.Dispose();
            }
            if (Status == "ready") await SetStatusAsync(Process.GetProcessesByName("obs64").Length > 0 ? "disabled" : "off");
            try
            {
                await Task.Delay(3000, ct);
            }
            catch (OperationCanceledException)
            {
                break;
            }
        }
    }

    private async Task ReadLoopAsync(ClientWebSocket ws, CancellationToken ct)
    {
        while (ws.State == WebSocketState.Open)
        {
            var (msg, _) = await ReceiveAsync(ws, ct);
            if (msg == null) return;
            var d = msg["d"] as JsonObject;
            switch ((int?)msg["op"])
            {
                case 5: // sự kiện: đổi cảnh, bắt đầu ghi, tắt tiếng... -> hỏi lại toàn bộ trạng thái
                    QueueRefresh();
                    break;
                case 7 when d != null && (string?)d["requestId"] is { } id && _pending.TryGetValue(id, out var tcs):
                    if (d["requestStatus"]?["result"]?.GetValue<bool>() == true)
                        tcs.TrySetResult(d["responseData"] as JsonObject ?? []);
                    else
                        tcs.TrySetException(new ObsError((string?)d["requestStatus"]?["comment"] ?? "OBS báo lỗi"));
                    break;
            }
        }
    }

    // ---------- Trạng thái ----------

    private void QueueRefresh()
    {
        // Nhiều sự kiện liền nhau (đổi cảnh kéo theo vài sự kiện) chỉ hỏi lại một lần.
        if (Interlocked.Exchange(ref _refreshQueued, 1) == 1) return;
        _ = Task.Run(async () =>
        {
            await Task.Delay(150);
            Interlocked.Exchange(ref _refreshQueued, 0);
            await _refreshLock.WaitAsync();
            try
            {
                await RefreshAsync();
            }
            catch (Exception e)
            {
                // Chạy nền nên không ai bắt lỗi: in ra để còn biết (mất kết nối thì vòng kết nối tự thử lại).
                Console.WriteLine("OBS: không đọc được trạng thái: " + e.GetType().Name + " " + e.Message);
                // OBS vừa bật máy chủ có thể chưa sẵn sàng trả lời: thử lại, kẻo danh sách cảnh rỗng tới sự kiện sau.
                _ = Task.Delay(2000).ContinueWith(_ => { if (Status == "ready") QueueRefresh(); });
            }
            finally
            {
                _refreshLock.Release();
            }
        });
    }

    private static bool B(JsonObject? o, string k) => o?[k] is JsonValue v && v.TryGetValue<bool>(out var b) && b;
    private static long L(JsonObject? o, string k) => o?[k] is JsonValue v && v.TryGetValue<long>(out var n) ? n : 0;

    private async Task RefreshAsync()
    {
        var sl = await ReqAsync("GetSceneList");
        // OBS liệt kê cảnh từ dưới lên; đảo lại cho giống danh sách trong OBS.
        var scenes = (sl["scenes"]?.AsArray() ?? []).Select(s => (string?)s?["sceneName"] ?? "").Where(s => s != "").Reverse().ToList();
        var scene = (string?)sl["currentProgramSceneName"] ?? "";
        var rec = await ReqAsync("GetRecordStatus");
        var live = await ReqAsync("GetStreamStatus");
        var vcam = await TryReqAsync("GetVirtualCamStatus");
        var replay = await TryReqAsync("GetReplayBufferStatus"); // lỗi = chưa bật Replay Buffer trong cài đặt OBS

        var audio = new List<(string, bool)>();
        foreach (var i in (await ReqAsync("GetInputList"))["inputs"]?.AsArray() ?? [])
        {
            if ((string?)i?["inputName"] is not { } name) continue;
            // Chỉ nguồn có âm thanh mới trả lời được GetInputMute.
            if (await TryReqAsync("GetInputMute", new JsonObject { ["inputName"] = name }) is { } m) audio.Add((name, B(m, "inputMuted")));
        }

        var items = new List<(string, int, bool)>();
        var all = new List<string>();
        foreach (var s in scenes)
        {
            var list = (await ReqAsync("GetSceneItemList", new JsonObject { ["sceneName"] = s }))["sceneItems"]?.AsArray() ?? [];
            foreach (var it in list)
            {
                if ((string?)it?["sourceName"] is not { } src) continue;
                if (!all.Contains(src)) all.Add(src);
                if (s == scene) items.Add((src, (int?)it["sceneItemId"] ?? 0, B(it as JsonObject, "sceneItemEnabled")));
            }
        }

        _st = new State(scenes, scene, B(rec, "outputActive"), B(rec, "outputPaused"), L(rec, "outputDuration"),
            B(live, "outputActive"), L(live, "outputDuration"), B(vcam, "outputActive"), replay == null ? null : B(replay, "outputActive"),
            audio, items, all);
        await PushAsync();
    }

    private async Task SetStatusAsync(string status)
    {
        if (status != "ready") _st = State.Empty;
        if (Status == status && Json != "") return;
        Status = status;
        await PushAsync();
    }

    private async Task PushAsync()
    {
        var s = _st;
        var json = JsonSerializer.Serialize(new
        {
            type = "obs",
            status = Status,
            scene = s.Scene,
            scenes = s.Scenes,
            rec = s.Rec,
            recPaused = s.RecPaused,
            recMs = s.RecMs,
            live = s.Live,
            liveMs = s.LiveMs,
            vcam = s.Vcam,
            replay = s.Replay,
            audio = s.Audio.Select(a => new { name = a.Name, muted = a.Muted }),
            sources = s.Items.Select(i => new { name = i.Name, on = i.On }),
        });
        if (json == Json) return;
        Json = json;
        await _hub.BroadcastAsync(json);
    }

    // ---------- Lệnh từ phím ----------

    public async Task ActAsync(string kind, string target)
    {
        if (Status != "ready") return;
        var s = _st;
        try
        {
            switch (kind)
            {
                case "obs.rec": await ReqAsync("ToggleRecord"); break;
                case "obs.pause" when s.Rec: await ReqAsync("ToggleRecordPause"); break;
                case "obs.live": await ReqAsync("ToggleStream"); break;
                case "obs.vcam": await ReqAsync("ToggleVirtualCam"); break;
                case "obs.scene" when target != "": await ReqAsync("SetCurrentProgramScene", new JsonObject { ["sceneName"] = target }); break;
                case "obs.audio" when target != "": await ReqAsync("ToggleInputMute", new JsonObject { ["inputName"] = target }); break;
                case "obs.source":
                    // Bật/tắt nguồn trong cảnh đang phát.
                    foreach (var (name, id, on) in s.Items.Where(i => i.Name == target))
                    {
                        await ReqAsync("SetSceneItemEnabled", new JsonObject { ["sceneName"] = s.Scene, ["sceneItemId"] = id, ["sceneItemEnabled"] = !on });
                    }
                    break;
                case "obs.shot":
                    // Giống phím tắt "Chụp ảnh màn hình đầu ra" của OBS: lưu ảnh vào thư mục ghi hình.
                    await ReqAsync("TriggerHotkeyByName", new JsonObject { ["hotkeyName"] = "OBSBasic.Screenshot" });
                    break;
                case "obs.replay":
                    // Replay chưa chạy thì bấm lần đầu để bật, đang chạy thì lưu đoạn vừa qua.
                    await ReqAsync(s.Replay == true ? "SaveReplayBuffer" : "StartReplayBuffer");
                    break;
            }
        }
        catch (Exception e) when (e is ObsError or TimeoutException or WebSocketException)
        {
            Console.WriteLine($"OBS không làm được {kind} {target}: {e.Message}");
        }
    }

    [Conditional("DEBUG")]
    public static void SelfTest()
    {
        // Ví dụ trong tài liệu giao thức obs-websocket 5.
        Debug.Assert(AuthString("supersecretpassword", "lM1GncleQOaCu9lT1yeUZhFYnqhsLLP1G5lAGo3ixaI=", "+IxH4CnCiqpX1rM9scsNynZzbOe4KhDeYcTNS3PDaeY=")
            == "1Ct943GAT+6YQUUX47Ia/ncufilbe6+oD6lY+5kaCu4=", "mã xác thực OBS sai");
    }
}
