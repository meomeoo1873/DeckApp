namespace DeckAgent;

/// <summary>Chạy các vòng lặp nền (thông số, USB, Spotify, Discord, âm thanh, OBS).</summary>
internal static class Background
{
    /// <summary>Chờ một lúc; trả về false nếu agent đang tắt (thoát vòng lặp).</summary>
    public static async Task<bool> PauseAsync(TimeSpan delay, CancellationToken ct)
    {
        try
        {
            await Task.Delay(delay, ct);
            return true;
        }
        catch (OperationCanceledException)
        {
            return false;
        }
    }

    /// <summary>
    /// Chạy một vòng lặp nền. Lỗi không lường trước làm nó dừng thì ghi ra cửa sổ agent và chạy lại sau 5 giây,
    /// thay vì tính năng đó im lặng chết tới lúc tắt agent. Vòng lặp tự kết thúc (vd. không có adb) thì thôi.
    /// </summary>
    public static void Run(string name, Func<CancellationToken, Task> loop, CancellationToken ct) => _ = Task.Run(async () =>
    {
        while (!ct.IsCancellationRequested)
        {
            try
            {
                await loop(ct);
                return;
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                return;
            }
            catch (Exception e)
            {
                Console.WriteLine($"[{name}] Lỗi không lường trước, chạy lại sau 5 giây: {e.GetType().Name}: {e.Message}");
            }
            if (!await PauseAsync(TimeSpan.FromSeconds(5), ct)) return;
        }
    });
}
