# DeckApp v0.1

Điện thoại Android (nằm ngang) làm màn hình phụ cho máy tính Windows: xem thông số máy, điều khiển nhạc.
Layout do máy tính quyết định (file JSON), điện thoại chỉ vẽ theo.

```
D:\DeckApp
├── Agent\   Chương trình C# chạy trên Windows
└── phone\   App Flutter chạy trên điện thoại
```

## Có gì trong bản này

- Ghép đôi bằng mã 6 số (sai 5 lần thì khóa 1 phút).
- Trang **Hệ thống**: đồng hồ, CPU, RAM, ổ đĩa, mạng. Màu đổi từ xanh sang cam rồi đỏ khi máy tải nặng.
- Trang **Media**: tên bài, nghệ sĩ, tiến độ, nút prev/play/next (Spotify, YouTube trên trình duyệt, Media Player...).
- Theme **Glass** và **Cozy** (bấm nút ở thanh dưới để đổi).
- Layout lấy từ `%APPDATA%\DeckApp\layout.json`. **Sửa file rồi lưu: điện thoại đổi ngay.**
- Tự kết nối lại khi rớt mạng.

Chưa có: nhiệt độ CPU/GPU, ảnh bìa, lyrics, danh sách bài, Discord, OBS, trình chỉnh layout bằng giao diện.

## Cài đặt

### 1. Giải nén
Giải nén file zip vào `D:\DeckApp`, chọn ghi đè nếu hỏi (thư mục `Agent` và `phone` đã tạo từ trước).

### 2. Chạy agent trên máy tính

```powershell
cd D:\DeckApp\Agent
dotnet run
```

Cửa sổ hiện **Mã ghép đôi** và **địa chỉ IP**. Giữ cửa sổ này mở.

Nếu máy bạn chỉ có .NET 8: mở `Agent\Agent.csproj`, đổi `net10.0-windows10.0.19041.0` thành `net8.0-windows10.0.19041.0`.

Mở cổng cho điện thoại (PowerShell quyền Admin, làm một lần):

```powershell
netsh advfirewall firewall add rule name="DeckAgent" dir=in action=allow protocol=TCP localport=48765
```

### 3. Chuẩn bị app điện thoại

```powershell
cd D:\DeckApp\phone
flutter pub add web_socket_channel shared_preferences google_fonts
flutter pub get
```

Mở `phone\android\app\src\main\AndroidManifest.xml`:

- Thêm dòng này ngay trên thẻ `<application`:
  ```xml
  <uses-permission android:name="android.permission.INTERNET"/>
  ```
- Thêm thuộc tính này vào chính thẻ `<application`:
  ```xml
  android:usesCleartextTraffic="true"
  ```

### 4. Chạy trên điện thoại

Cắm điện thoại (đã bật Gỡ lỗi USB, cùng Wi-Fi với máy tính), mở `D:\DeckApp\phone` bằng Android Studio, chọn máy, bấm Run.
Nhập IP và mã ghép đôi từ cửa sổ agent, bấm **Kết nối**.

Dùng emulator thì nhập IP `10.0.2.2`.

## Sửa layout

**Cách dễ: DeckApp Studio.** Khi agent chạy, cửa sổ của nó in một đường link dạng
`http://localhost:48765/studio.html#k=...`. Giữ Ctrl rồi bấm vào link để mở Studio trong trình duyệt:
kéo thả ô, đổi cỡ, thêm/xóa trang. Thay đổi tự lưu vào `layout.json` và gửi sang điện thoại ngay.
Studio chỉ mở được trên chính máy tính đó; link có khóa riêng (lưu trong `config.json`), đừng gửi cho người khác.

**Cách thủ công:** mở `%APPDATA%\DeckApp\layout.json` bằng VS Code. Mỗi trang là một lưới `cols x rows`. Ví dụ đổi cỡ widget CPU:

```json
{ "kind": "cpu", "x": 3, "y": 0, "w": 5, "h": 3 }
```

Các `kind` hiện có: `clock`, `cpu`, `ram`, `disks`, `net`, `media`.
Lưu file là điện thoại cập nhật sau chưa tới 1 giây. File sai cú pháp thì agent giữ bản đúng gần nhất.

## Giao thức (để sau này viết trình chỉnh layout)

Điện thoại gửi:
- `{"type":"hello","code":"123456"}` (tin đầu tiên)
- `{"type":"action","id":"media.playpause"}` (hoặc `media.next`, `media.prev`)

Agent gửi:
- `{"type":"welcome","name":"TEN-MAY"}`
- `{"type":"layout","layout":{...}}`
- `{"type":"stats",...}` và `{"type":"media",...}` mỗi giây
- `{"type":"error","reason":"bad_code"}` hoặc `"locked"`

## Lỗi thường gặp

| Triệu chứng | Cách xử lý |
|---|---|
| "Không kết nối được" | Cùng Wi-Fi chưa, đã chạy lệnh firewall chưa, IP đúng chưa (`ipconfig`), đã thêm `usesCleartextTraffic` chưa |
| Nhập đúng mà báo sai mã | Mã nằm ở `%APPDATA%\DeckApp\config.json`; xóa file này để tạo mã mới |
| Trang Media báo không có nhạc | Phát nhạc trước (Spotify hoặc YouTube), một số app chỉ báo SMTC khi đang phát |
| Mạng hiện số lớn bất thường | Agent cộng mọi card mạng đang bật, kể cả ảo (VPN, Hyper-V); sẽ có tùy chọn chọn card sau |
