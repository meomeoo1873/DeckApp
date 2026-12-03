namespace DeckAgent;

/// <summary>
/// Layout mặc định. Lần chạy đầu tiên được ghi ra %APPDATA%\DeckApp\layout.json.
/// Sau đó bạn có thể sửa file đó (bằng VS Code chẳng hạn): lưu xong là điện thoại đổi ngay.
/// Mỗi trang là một lưới cols x rows; mỗi widget chiếm ô (x, y) với kích thước w x h.
/// </summary>
public static class DefaultLayout
{
    public const string Json = """
    {
      "pages": [
        {
          "name": "Hệ thống",
          "cols": 12,
          "rows": 6,
          "widgets": [
            { "kind": "clock", "x": 0, "y": 0, "w": 3, "h": 2 },
            { "kind": "net",   "x": 0, "y": 2, "w": 3, "h": 4 },
            { "kind": "cpu",   "x": 3, "y": 0, "w": 5, "h": 3 },
            { "kind": "ram",   "x": 3, "y": 3, "w": 5, "h": 3 },
            { "kind": "disks", "x": 8, "y": 0, "w": 4, "h": 6 }
          ]
        },
        {
          "name": "Media",
          "cols": 12,
          "rows": 6,
          "widgets": [
            { "kind": "media", "x": 0, "y": 0, "w": 12, "h": 6 }
          ]
        },
        {
          "name": "Discord",
          "cols": 12,
          "rows": 6,
          "widgets": [
            { "kind": "discord.voice",   "x": 0, "y": 0, "w": 3, "h": 6 },
            { "kind": "discord.servers", "x": 3, "y": 0, "w": 5, "h": 6 },
            { "kind": "discord.notes",   "x": 8, "y": 0, "w": 4, "h": 6 }
          ]
        }
      ]
    }
    """;
}
