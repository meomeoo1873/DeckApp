# DeckApp: tài liệu bàn giao toàn bộ dự án

> Tài liệu này tổng hợp mọi thứ đã bàn và làm trong phiên đầu tiên (27–30/11/2026): ý tưởng, yêu cầu, quyết định,
> ngôn ngữ thiết kế, kiến trúc, giao thức, code hiện có, rủi ro và lộ trình.
> Mục đích: đưa cho một phiên Claude mới (tài khoản Claude Max) đọc xong là làm tiếp được ngay, không phải hỏi lại từ đầu.
> Nếu dùng Claude Code, có thể đổi tên file này thành `CLAUDE.md` để nó tự được đọc ở đầu mỗi phiên.

---

## 0. Đọc nhanh (cho Claude ở phiên mới)

- **Người dùng:** Duy, người Việt, làm video/nội dung. Không có nền tảng IT, chỉ biết lập trình cơ bản, đang học làm app Flutter.
  Cách làm việc quen thuộc: Claude đưa **file hoàn chỉnh**, Duy dán vào dự án, nếu lỗi thì chụp màn hình gửi lại.
- **Ngôn ngữ trao đổi:** tiếng Việt. Duy thích câu trả lời **chi tiết, có giải thích lý do**, không trả lời qua loa.
  Không cần giải thích lại các khái niệm sáng tạo nội dung cơ bản; nhưng với lập trình thì giải thích đơn giản, từng bước.
- **Dự án:** app giống Stream Deck / Corsair iCUE Xeneon Edge. Điện thoại Android (nằm ngang) làm màn hình phụ cho máy tính Windows:
  xem thông số máy, điều khiển nhạc, sau này Discord và OBS. Layout tùy biến, do app trên máy tính quyết định.
- **Trạng thái:** đã có bản code v0.1 (agent C# + app Flutter) và bản mockup giao diện. **Code chưa từng được biên dịch hay chạy thử**
  (môi trường viết code không có .NET/Flutter). Bước đầu tiên ở phiên mới: nhờ Duy chạy thử và báo lỗi (xem mục 9).
- **Thư mục dự án trên máy Duy:** `D:\DeckApp` gồm `Agent\` (C#), `phone\` (Flutter), `design\` (mockup tham chiếu).
  Flutter/Android Studio đã cài sẵn (Android SDK ở `D:\Android\Sdk`, có emulator Pixel 10 Pro). Dự án Flutter khác của Duy nằm ở `D:\Android\`, tách riêng.

---

## 1. Ý tưởng và mục tiêu

Một bộ gồm hai phần, mô hình giống phần mềm Stream Deck:

1. **App Windows ("agent")**: chạy nền, đọc thông số máy, điều khiển media, về sau nói chuyện với OBS và Discord.
   Giữ **file layout** và là nơi chỉnh layout (giống phần mềm Stream Deck trên PC).
2. **App điện thoại Android**: chỉ **vẽ theo layout JSON** nhận từ agent và gửi lệnh khi người dùng bấm. Không tự quyết định hiển thị gì.

Ưu tiên của Duy: làm app điện thoại điều khiển trước, kèm app/trang trên máy tính để kết nối và tùy chỉnh layout trên điện thoại.
Tương lai: dùng thêm một màn hình rời (có thể cảm ứng) cắm vào máy tính làm màn hình hiển thị, giống Xeneon Edge hoặc một số vỏ case có màn hình.

---

## 2. Yêu cầu chức năng

### Đã chốt
| Nhóm | Yêu cầu |
|---|---|
| Thông số máy | Xem usage Windows: CPU, RAM, GPU, ổ đĩa, mạng, nhiệt độ. Trang kiểu iCUE "Hardware Monitor XL": màu đổi dần sang cam/đỏ khi máy nóng. |
| Media | Màn hình điều khiển nhạc: nút điều khiển, **danh sách bài hát**, **lyrics**. Liên kết Spotify "giống Stream Deck" nếu được. |
| Discord | Bật/tắt mic (mute/deafen) qua liên kết với Discord. |
| OBS | Điều khiển OBS "nếu được" (chuyển scene, stream, record, nguồn âm thanh). |
| Giao diện | Nhiều trang vuốt ngang (trang 1 hệ thống, trang 2 media, trang 3 Discord/OBS...). Tùy biến sâu như Xeneon Edge: widget xếp trên lưới, đổi cỡ, nhiều layout. |
| Theme | **Chỉ giữ 2 theme: Glass và Cozy.** Terminal và Cyberpunk đã bị loại vì "xấu". |
| Màn hình | Điện thoại ngang, tỉ lệ khoảng 18:9 đến 20:9 (iPhone và Android phổ biến). |

### Muốn có về sau
- Dùng màn hình rời (tùy chọn cảm ứng) làm "màn hình hiển thị" cho máy tính (xem mục 8.6).
- Một số vỏ case có màn hình tích hợp.
- Bản màn hình dọc (chưa làm, Duy chưa quyết).

---

## 3. Quyết định kỹ thuật đã chốt và lý do

| Quyết định | Lý do |
|---|---|
| **Điện thoại: Flutter** | Duy đã có sẵn toolchain và đã làm một app Flutter khác. Một codebase cho Android (và iOS sau này). |
| **Agent Windows: C# (.NET)** | SMTC (media), Core Audio, LibreHardwareMonitor, obs-websocket đều có thư viện/API chính chủ tốt nhất ở .NET. |
| **Mô hình: PC giữ layout, điện thoại chỉ vẽ** | Giống Stream Deck. Thêm widget mới = thêm một `kind`. Điện thoại không cần cập nhật khi đổi layout. |
| **Giao tiếp: WebSocket + JSON qua LAN** | Hai chiều, thời gian thực, đơn giản. Cổng **48765**, đường dẫn `/ws`. |
| **Trình chỉnh layout (sau này): trang web do agent phục vụ**, mở bằng trình duyệt, về sau bọc vào cửa sổ riêng | Tránh phải viết giao diện desktop ở bản đầu. Cũng dùng lại được cho màn hình rời. |
| **Ghép đôi bằng mã 6 số** (QR để sau) | Đủ an toàn cho LAN, đơn giản để làm. Sai 5 lần khóa IP đó 1 phút. |
| **Glass KHÔNG dùng `BackdropFilter`** | Duy đã gặp giật lag vì BackdropFilter trong app Flutter khác. Giả kính bằng nền trong suốt + viền sáng. |
| **Cố định ngang (landscape), toàn màn hình** | App dùng như màn hình phụ đặt cố định. |
| **Mốc làm việc nhỏ, mỗi mốc chạy được rồi mới sang mốc kế, `git commit` mỗi mốc** | Duy không có nền IT; mốc nhỏ dễ gỡ lỗi. |
| **Kết nối qua cáp USB bằng ADB** (`adb reverse tcp:48765 tcp:48765`), chốt 02/12/2026 | Không cần Wi‑Fi (kể cả mạng khách/chặn thiết bị), trễ thấp, vừa sạc. Chấp nhận việc phải bật Gỡ lỗi USB một lần. Không dùng chia sẻ mạng USB (Windows có thể đi Internet bằng dữ liệu di động của điện thoại). Chi tiết ở 8.8. |
| **.NET 10** (LTS) | .NET 8 đã hết hỗ trợ từ 11/2026. Nếu máy Duy chỉ có .NET 8 thì đổi TFM trong `Agent.csproj`. |

Đã cân nhắc và không chọn: viết cả hai phía bằng Flutter (Windows API khó hơn nhiều), điện thoại nối thẳng vào OBS (phải mở cổng OBS ra LAN), đặt widget tự do thay vì lưới (nhiều lỗi hơn).

---

## 4. Ngôn ngữ thiết kế

Nguồn cảm hứng: Corsair **iCUE Xeneon Edge** (canvas widget, lưới ô, đổi cỡ, nhiều layout) và widget **Hardware Monitor XL** của Atomic
(4 cỡ S/M/L/XL, nhiều theme và bảng màu, màu chạy từ accent sang cam rồi đỏ khi gần ngưỡng, widget đi kèm: Dials, Thời tiết, Lịch, Đồng hồ, Pin, Now Playing, FPS, Fan).

### 4.1 Nguyên tắc
- **Tối giản, nhiều thẻ (card) bo tròn trên nền gradient.** Mỗi thẻ là một widget độc lập.
- **Phản hồi trạng thái thật**: nút/toggle đổi màu theo trạng thái nhận từ agent, không theo lần bấm cuối.
- **Màu "nóng"**: giá trị càng cao màu chạy từ `accent` → `mid` (cam) → `hot` (đỏ). Bản mockup dùng nhiệt độ từ 55°C đến 85°C; bản code v0.1 dùng % tải từ 60% đến 95%.
- **Vùng chạm tối thiểu 44px.** Mọi nút trên thanh dưới cao 44px.
- Không icon emoji. Icon dạng nét (stroke) hoặc Material Icons rounded.
- Số liệu dùng **tabular figures** để không nhảy khi đổi.
- Chữ không dùng độ mờ (opacity) để hạ màu; dùng màu `muted` riêng để giữ độ tương phản.

### 4.2 Font
**Space Grotesk** (Google Fonts) cho toàn bộ giao diện.

### 4.3 Bảng màu (design tokens)

| Token | Glass (tối) | Cozy (sáng) |
|---|---|---|
| nền | gradient `#241C5E → #0C1228 → #0B4A66` (chéo từ trên-trái xuống dưới-phải) | gradient `#F1EADC → #EBE1CC` |
| card | trắng 8% (`#14FFFFFF`) | `#FBF7EF` |
| viền | trắng 16% (`#29FFFFFF`) | `#DCCDB3` |
| track (nền thanh) | trắng 14% (`#24FFFFFF`) | `#E6DCC8` |
| chữ | `#F2F5FF` | `#2B2116` |
| chữ phụ (muted) | `#AAB5D3` | `#6A5A46` |
| accent | `#5EE0FF` (cyan) | `#1F7A6D` (xanh ngọc) |
| accent2 | `#B08CFF` (tím) | `#C0662A` (cam đất) |
| mid (cảnh báo) | `#FFB020` | `#B86E00` |
| hot (nguy hiểm) | `#FF5A3C` | `#C42E1A` |
| chữ trên accent | `#07101A` | `#FFFFFF` |
| bo góc card | 16 | 14 |

Mockup HTML có thêm màu "hi" (nền dòng đang chọn): Glass trắng 10%, Cozy accent 12%.

### 4.4 Kích thước và bố cục chuẩn
- **Khung thiết kế: 844 × 390** (tỉ lệ ~2.16:1, tương đương 19.5:9; là màn ngang của iPhone 12–16, gần với Android 20:9; màn 18:9 hẹp hơn một chút nên dùng cột chia theo `fr`).
- Lề ngoài `10px 20px`, khoảng cách giữa thẻ `8px`. Thật ra phải dùng `env(safe-area-inset-*)` ở bản thật (tai thỏ iPhone ngang khuyết 47–59px một bên).
- **Thanh dưới cao 52px**: các tab trang (nút tròn 44px), bên phải nút đổi theme (một nút bấm chuyển vòng Glass ↔ Cozy) và nút ngắt kết nối.
- Tab đang chọn: nền `accent`, chữ `onAccent`. Tab chưa làm (Discord, OBS) hiển thị mờ, viền nét đứt, vô hiệu hóa.

### 4.5 Trang 1: Hệ thống (lưới 3 cột `0.85fr / 1.5fr / 1fr`)
- **Cột trái:** đồng hồ lớn (≈50px đậm) + thứ, ngày; phía dưới thẻ **Mạng** (tải xuống/lên Mbps + đồ thị đường).
- **Cột giữa:** hai thẻ xếp chồng **CPU** và **GPU**. Mỗi thẻ: nhãn + mô tả nhỏ, **số nhiệt độ lớn (≈54px) đổi màu theo "heat"**, bên phải 3 dòng thông số (Tải, Xung nhịp, Công suất; GPU thay Xung nhịp bằng VRAM), dưới cùng đồ thị đường có vùng tô nhạt.
- **Cột phải:** thẻ **RAM** (thanh + "12.8 / 32 GB") và **Ổ đĩa** (3 ổ: C, D, E, mỗi ổ một thanh, % ở bên phải).
- Mockup có nút "Tải nặng" để giả lập máy nóng (thấy màu đổi từ cyan sang cam sang đỏ).

### 4.6 Trang 2: Media (3 cột `264px / 1fr / 1.2fr`)
- **Cột trái, đang phát:** ảnh bìa 120px (gradient + icon nốt nhạc khi chưa có ảnh), nhãn "ĐANG PHÁT", tên bài 16px đậm, nghệ sĩ; nút thích; thanh tiến độ + thời gian; hàng nút Ngẫu nhiên / Trước / Phát-Tạm dừng (nút chính 52px, nền accent) / Sau / Lặp; hàng âm lượng (tắt tiếng, −, thanh, +).
- **Cột giữa, danh sách bài:** dòng cao 44px; số thứ tự (bài đang phát đổi thành icon equalizer 3 vạch), ô bìa nhỏ 26px, tên bài + nghệ sĩ, thời lượng. Bài đang phát tô nền `hi`, tên màu accent. Cuộn dọc được.
- **Cột phải, lyrics:** 6 dòng hiển thị, mỗi dòng cao 44px. Dòng hiện tại 18px đậm màu accent, dòng trước màu `muted`, các dòng sau 14px màu chữ chính. **Bấm vào dòng để tua tới đó.**
- Dữ liệu trong mockup là **bản nhạc mẫu tự viết** (tên bài, nghệ sĩ, lời đều do Claude tạo, không phải bài thật).

### 4.7 Tinh thần "canvas widget" (Xeneon Edge)
- Widget là đơn vị cơ bản. Mỗi widget có thể có nhiều cỡ (S/M/L/XL) và **tự đổi cách hiển thị theo cỡ** (ví dụ CPU cỡ nhỏ chỉ số %, cỡ lớn thêm đồ thị và từng nhân).
- Chế độ chỉnh sửa riêng: kéo thả, kéo góc đổi cỡ, ngăn "thêm widget".
- Nhiều layout/profile (Làm việc, Stream, Chơi game), tự chuyển theo ngữ cảnh (ví dụ OBS bắt đầu stream thì nhảy sang layout Stream).
- Cài đặt riêng từng widget + theme chung bằng design tokens.

### 4.8 File mockup tham chiếu
Thư mục `design/` chứa bản mockup tương tác (định dạng "Design Component", dữ liệu giả):
- `design/Main.dc.html`: trang 1.
- `design/Media.dc.html`: trang 2.

Đây là bản **nguồn tham chiếu thiết kế**, không phải code chạy trong app. Nó từng được dựng bằng công cụ Artifact (Design) của tài khoản Claude cũ; bản trực tuyến không truy cập được từ tài khoản khác, nên đã xuất sang file này. Có thể mở trực tiếp để xem cấu trúc, màu, kích thước; nếu cần xem sống, nhờ Claude dựng lại thành HTML thường.

---

## 5. Kiến trúc

```
┌──────────────────────────┐   WebSocket (JSON)   ┌──────────────────────────┐
│   Điện thoại Android     │ <───── LAN :48765 ──> │   DeckAgent (Windows)    │
│   Flutter                │                      │   C# / ASP.NET Core      │
│  - vẽ theo layout JSON   │   layout, stats,     │  - thông số máy          │
│  - gửi lệnh khi bấm      │   media  ───────────>│  - SMTC (media)          │
│  - Glass / Cozy          │   hello, action ───> │  - giữ layout.json       │
└──────────────────────────┘                      │  - (sau) OBS, Discord    │
                                                  └──────────────────────────┘
```

Về sau: agent còn phục vụ **trang web chỉnh layout** và có thể mở **cửa sổ hiển thị trên màn hình rời** (cùng giao diện).

### 5.1 Giao thức
Mọi tin là JSON dạng text trên WebSocket `ws://<IP>:48765/ws`.

**Điện thoại → agent**
```json
{"type":"hello","code":"123456"}                 // tin ĐẦU TIÊN, trong 8 giây
{"type":"action","id":"media.playpause"}         // hoặc media.next, media.prev
```

**Agent → điện thoại**
```json
{"type":"welcome","name":"TEN-MAY"}
{"type":"layout","layout":{ "pages":[ ... ]}}
{"type":"stats","cpu":23.4,"ramUsedGb":12.3,"ramTotalGb":31.9,
 "disks":[{"name":"C:","label":"Hệ thống","pct":63,"usedGb":300,"totalGb":476}],
 "netDown":51.2,"netUp":3.8}                     // mỗi giây
{"type":"media","available":true,"title":"...","artist":"...","app":"Spotify",
 "playing":true,"pos":84,"dur":214}              // mỗi giây, và ngay sau mỗi action
{"type":"error","reason":"bad_code"}             // hoặc "locked"
```

### 5.2 Layout JSON
```json
{
  "pages": [
    { "name": "Hệ thống", "cols": 12, "rows": 6,
      "widgets": [
        { "kind": "clock", "x": 0, "y": 0, "w": 3, "h": 2 },
        { "kind": "cpu",   "x": 3, "y": 0, "w": 5, "h": 3 }
      ] }
  ]
}
```
- Mỗi trang là lưới `cols × rows` (1..48). Widget chiếm ô `(x, y)` với kích thước `w × h` (tối thiểu 1).
- `kind` hiện có: `clock`, `cpu`, `ram`, `disks`, `net`, `media`. Kind lạ hiển thị thẻ "chưa được hỗ trợ".
- Agent đọc `%APPDATA%\DeckApp\layout.json`, kiểm tra hợp lệ, và **tự đẩy sang điện thoại khi file được lưu** (debounce 400ms). File sai cú pháp thì giữ bản đúng gần nhất.
- Đây là bước đệm cho trình chỉnh layout: trình chỉnh chỉ cần ghi file này.

### 5.3 Bảo mật
- Chỉ chạy trong LAN, bắt buộc mã ghép đôi (so sánh thời gian cố định). Mã lưu ở `%APPDATA%\DeckApp\config.json`.
- Sai 5 lần khóa IP 1 phút; lần sai cuối quá 10 phút thì tính lại từ đầu.
- App này về bản chất là điều khiển từ xa máy tính, nên **không bao giờ mở cổng ra Internet**. Chưa mã hóa (ws, không wss): chấp nhận ở LAN, cân nhắc lại nếu mở rộng.
- Android phải bật `usesCleartextTraffic` vì đang dùng `ws://`.

---

## 6. Code hiện có (v0.1)

Bản zip `DeckApp-v0.1.zip` giải nén thẳng vào `D:\DeckApp`.

```
D:\DeckApp
├── README.md             hướng dẫn cài đặt và chạy (ngắn)
├── PROJECT_CONTEXT.md    tài liệu này
├── design\               mockup tham chiếu
├── Agent\                C# (.NET 10, ASP.NET Core minimal, Windows-only)
│   ├── Agent.csproj      TFM net10.0-windows10.0.19041.0 (cho WinRT/SMTC); không dùng NuGet nào
│   ├── Program.cs        khởi động, in mã ghép đôi + IP, mở /ws
│   ├── DeckServer.cs     bắt tay (hello + mã), khóa chống dò, nhận action
│   ├── Hub.cs            Client (gửi có khóa + hạn chót 5s) và Hub (phát tin cho mọi điện thoại)
│   ├── Sampler.cs        mỗi giây đọc stats + media rồi phát
│   ├── SystemStats.cs    CPU (GetSystemTimes), RAM (GlobalMemoryStatusEx), ổ đĩa (DriveInfo), mạng (theo từng NIC, bỏ card ảo)
│   ├── MediaController.cs  SMTC: đọc bài đang phát, play/pause/next/prev
│   ├── LayoutStore.cs    đọc/kiểm tra layout.json, FileSystemWatcher đẩy cập nhật
│   ├── AppConfig.cs      mã ghép đôi + đường dẫn %APPDATA%\DeckApp
│   └── DefaultLayout.cs  layout mặc định (2 trang: Hệ thống, Media)
└── phone\                Flutter (chỉ thư mục lib/ và test/ được cung cấp; phần còn lại do `flutter create`)
    └── lib\
        ├── main.dart            khởi động, ép ngang + toàn màn hình, chọn màn hình theo trạng thái kết nối
        ├── connection.dart      WebSocket, ghép đôi, tự kết nối lại, dữ liệu nhận về, lưu IP/mã/theme (shared_preferences)
        ├── models.dart          LayoutSpec/PageSpec/WidgetSpec, Stats, MediaInfo
        ├── theme.dart           DeckTheme: Glass, Cozy; hàm heat(); nền gradient; font Space Grotesk
        ├── util.dart            clamp, định dạng thời gian
        ├── deck_widgets.dart    PageGrid (lưới) + widget: clock, cpu, ram, disks, net, media + thành phần chung (DeckCard, BarMeter, Sparkline...)
        └── screens\
            ├── connect_screen.dart   nhập IP + mã
            └── deck_screen.dart      PageView các trang + thanh tab dưới + lớp phủ "mất kết nối"
```

**Gói Flutter cần:** `web_socket_channel`, `shared_preferences`, `google_fonts` (`flutter pub add ...`).
**AndroidManifest:** thêm `<uses-permission android:name="android.permission.INTERNET"/>` và `android:usesCleartextTraffic="true"` vào thẻ `<application`. Thiếu `INTERNET` thì bản release không kết nối được.
**Windows:** mở firewall một lần: `netsh advfirewall firewall add rule name="DeckAgent" dir=in action=allow protocol=TCP localport=48765` (PowerShell Admin).

### Có / chưa có trong v0.1
- Có: ghép đôi, trang hệ thống (không có nhiệt độ, không có GPU), trang media (nút điều khiển, tiến độ), theme Glass/Cozy, layout từ JSON + cập nhật nóng, tự kết nối lại.
- **Chưa có:** nhiệt độ CPU/GPU và thẻ GPU, ảnh bìa, lyrics, danh sách bài, thích bài/ngẫu nhiên/lặp/âm lượng, Discord, OBS, QR, trình chỉnh layout bằng giao diện, nhiều cỡ widget (S/M/L/XL), chế độ màn hình rời, bản dọc.

### Cập nhật 03/12/2026 (Claude Code trên máy Duy, đã biên dịch và chạy thật)
- Agent v0.1 **biên dịch được ngay, 0 lỗi**; bắt tay WebSocket đã thử thật (sai mã → `bad_code`, đúng mã → welcome/layout/stats/media).
- **Đổi cổng 8765 → 48765:** phần mềm tai nghe Aula Hub (`HeadsetService.exe`) chiếm `127.0.0.1:8765`, và `adb reverse` (cáp USB) đi đúng vào địa chỉ đó. Agent giờ kiểm tra cổng lúc khởi động và báo rõ nếu bị chiếm. `phone/lib/connection.dart` đã đổi theo.
- **Studio (mốc 6) đã có bản đầu:** trang web do agent phục vụ, `Agent/wwwroot/studio.html|css|js`, không thư viện ngoài. Kéo thả, đổi cỡ, phím mũi tên, thêm/xóa/đổi tên trang, thư viện Phím/Widget, hoàn tác, tự lưu, xem trước Glass/Cozy, trang Kết nối thiết bị. Đã thử thật trong trình duyệt.
- **API Studio** (`/api/layout` GET/PUT, `/api/status`): chỉ nhận yêu cầu từ chính máy (loopback) **và** phải có header `X-Studio-Token` (khóa 32 ký tự trong `config.json`, agent in link `studio.html#k=...`). Cần khóa vì cáp USB cũng đi vào 127.0.0.1. PUT kiểm tra layout (cols/rows 1..48, ô nằm trong lưới) rồi ghi file tạm + đổi tên.
- Chưa làm trong Studio: màn hình rời (bố cục 16×4), tích hợp OBS/Discord/Spotify, cáp USB, chọn theme cho điện thoại.

### Mức độ kiểm chứng (quan trọng)
- **Chưa biên dịch, chưa chạy lần nào.** Môi trường viết code không có .NET hay Flutter và bị chặn tải SDK.
- Đã được **hai agent độc lập đọc soát** như trình biên dịch: không thấy lỗi biên dịch chắc chắn nào (độ tin cậy ~95% cho các API WinRT và Flutter). Các lỗi chạy thật họ tìm ra **đã được sửa**: gửi tin treo khi một điện thoại mất mạng, sampler chết thầm, vị trí bài hát vô lý với livestream, tốc độ mạng vọt khi cắm VPN, khóa dò mã không tự hết, debounce không an toàn luồng, trạng thái kẹt "đang kết nối" sau khi báo sai mã, lưới có kích thước âm.
- Còn lại, đã biết và chấp nhận: đóng socket không lấy khóa gửi (khả năng vô hại), thông báo "Layout đã cập nhật" vẫn in khi file sai cú pháp (chỉ gây hiểu nhầm), widget media cỡ nhỏ có thể báo tràn (chỉ hiện sọc vàng ở bản debug).
- Có thể gặp lỗi lặt vặt ở lần chạy đầu (đường dẫn, phiên bản gói, phiên bản .NET). Gỡ từng cái theo ảnh chụp lỗi của Duy.

---

## 7. Cách chạy lần đầu (checklist cho Duy)

1. Cài: `winget install Microsoft.DotNet.SDK.10` (không thấy thì `winget search Microsoft.DotNet.SDK`), VS Code + extension **C# Dev Kit**, Git.
2. Giải nén zip vào `D:\DeckApp`, ghi đè.
3. `cd D:\DeckApp\Agent` → `dotnet run`. Cửa sổ hiện **mã ghép đôi** và **IP**. Giữ mở.
4. Mở firewall cổng 48765 (lệnh `netsh` ở trên).
5. `cd D:\DeckApp\phone` → `flutter pub add web_socket_channel shared_preferences google_fonts` → `flutter pub get`. Sửa `AndroidManifest.xml`.
6. Mở `phone` bằng Android Studio, chạy lên **điện thoại thật** (bật Gỡ lỗi USB, cùng Wi-Fi). Emulator thì dùng IP `10.0.2.2`.
7. Nhập IP + mã, bấm Kết nối. Thành công khi thấy trang Hệ thống số liệu chạy và nút nhạc điều khiển được.
8. Thử sửa `%APPDATA%\DeckApp\layout.json` (đổi `w`/`h` của một widget), lưu, xem điện thoại đổi ngay.
9. `git init` và commit sau mỗi mốc chạy được.

Nếu không kết nối được, kiểm tra theo thứ tự: cùng Wi-Fi, firewall, đúng IP (`ipconfig`), `usesCleartextTraffic`, quyền INTERNET.

---

## 8. Lộ trình và ghi chú kỹ thuật cho từng mốc

| Mốc | Nội dung | Ghi chú |
|---|---|---|
| 1 | Ping hai chiều | Đã gộp vào v0.1. |
| 2 | Ghép đôi bằng token | Có. Thêm **QR** sau (QR chứa IP + cổng + mã). |
| 3 | Thông số máy thời gian thực | Có bản cơ bản; còn nhiệt độ/GPU (mốc 8.1). |
| 4 | Media qua SMTC | Có nút điều khiển; còn ảnh bìa, danh sách, lyrics (8.2, 8.3). |
| 5 | Layout JSON + lưới | Có. Còn cỡ widget đa dạng (8.5). |
| 6 | Trình chỉnh layout trên PC | Trang web agent phục vụ, kéo thả, ghi `layout.json`. |
| 7 | OBS | 8.4. |
| 8 | Discord mic | 8.4. |
| 9 | Màn hình rời | 8.6. |
| 10 | Kết nối qua cáp USB | ADB, 8.8. |

### 8.1 Nhiệt độ, GPU, công suất
- **Đã làm 03/12/2026:** `Agent/HardwareSensors.cs` (LibreHardwareMonitorLib 0.9.6). Tin `stats` thêm `cpuTemp` và `gpu{load,temp}`, giá trị `null` khi không đọc được. Điện thoại: widget `gpu`, `temps`, và nhiệt độ ở góc ô `cpu`. Máy Duy (i5-11400H + RTX 3050 Laptop): GPU đọc được bằng quyền thường; **nhiệt độ CPU cần cài driver PawnIO (`winget install namazso.PawnIO`) và chạy agent bằng quyền Admin**. Chưa làm: công suất, xung nhịp, VRAM, ngưỡng cảnh báo.
- Dùng **LibreHardwareMonitor** (thư viện C#, NuGet `LibreHardwareMonitorLib`). Đọc cảm biến sâu thường **cần chạy agent bằng quyền Admin**.
- NVIDIA có thể dùng NVML; AMD/Intel và nhiệt độ thì LibreHardwareMonitor.
- Thêm vào tin `stats`: `cpuTemp`, `gpu{load,temp,vramUsedGb,power}`, `cpu{clockGhz,power}`. Thêm widget `gpu`; sửa `cpu` hiển thị nhiệt độ như mockup (heat theo nhiệt độ, 55→85°C).
- Cho người dùng đặt ngưỡng cảnh báo (như Hardware Monitor XL).

### 8.2 Ảnh bìa
- SMTC có `props.Thumbnail` (stream). Đọc stream → byte → base64 (nén nhỏ, ~200px) và gửi **chỉ khi bài đổi** (không gửi mỗi giây). Phía Flutter dùng `Image.memory`.

### 8.3 Danh sách bài và lyrics
- **SMTC không có danh sách bài và không có lyrics.**
- **Lyrics có thời gian (LRC):** lấy từ nguồn riêng như LRCLIB (theo tên bài + nghệ sĩ + độ dài). Spotify **không có endpoint lyrics công khai** trong Web API. Agent nên tìm lyrics khi bài đổi, cache, rồi gửi mảng `[giây, dòng]`; phía điện thoại đồng bộ theo `pos` như mockup. Cần kiểm tra điều khoản/độ chính xác của nguồn lyrics trước khi dùng.
- **Danh sách phát/hàng chờ** cần **Spotify Web API** (OAuth PKCE) làm module tùy chọn trong agent. Chính sách hiện tại (tra cứu 28/11/2026):
  - Từ 2/2026, Development Mode yêu cầu tài khoản **Premium**, mỗi developer **một Client ID**, mỗi Client ID tối đa **5 người dùng**, danh sách endpoint được hỗ trợ bị thu hẹp (chưa kiểm tra endpoint nào còn: cần xem trang migration guide).
  - 23/7/2026: nới lại, tối đa **25 Client ID**/developer, quota tính theo tài khoản developer; không nêu số quota cụ thể.
  - Phát hành công khai cần xin Extended Access, tiêu chí khắt khe. **Đừng xây app phụ thuộc vào nó nếu định phát hành rộng.**
- **Cách thiết kế:** media cơ bản (SMTC) luôn chạy; module Spotify là tùy chọn. Nếu chưa kết nối Spotify thì **ẩn** các nút thích/chọn playlist chứ không để nút chết.

### 8.4 OBS và Discord
- **OBS:** từ OBS 28 có sẵn **obs-websocket v5** (cổng mặc định 4455, có mật khẩu). Agent kết nối vào OBS (không để điện thoại nối thẳng). Làm được: chuyển scene, stream/record, bật tắt source, mute và chỉnh âm lượng nguồn audio, Studio Mode, replay buffer; sự kiện thời gian thực nên nút luôn khớp trạng thái thật; thống kê FPS, dropped frames, bitrate.
- **Discord mic**, ba cách theo độ phức tạp:
  - **A. Giả lập phím tắt** (đặt keybind Toggle Mute trong Discord, agent gửi phím): dễ nhất nhưng không biết trạng thái thật.
  - **B. Discord local RPC** (named pipe, `SET_VOICE_SETTINGS`/`GET_VOICE_SETTINGS`, sự kiện `VOICE_SETTINGS_UPDATE`): đồng bộ hai chiều, làm được deafen, "ai đang nói". Scope `rpc` bị hạn chế (theo hiểu biết của Claude: chỉ chủ app và tester được thêm trong Developer Portal; **cần kiểm tra lại tài liệu Discord trước khi chốt**). Dùng cá nhân thì ổn.
  - **C. Mute thiết bị mic ở cấp Windows** (Core Audio, NAudio): ổn định nhưng mute cả hệ thống.
  - Gợi ý: làm A hoặc C trước, nâng lên B sau.
- Mỗi tích hợp tách thành **module (plugin)** trong agent, vì giao thức OBS/Discord có thể đổi theo phiên bản.

### 8.5 Hệ thống widget đầy đủ (kiểu Xeneon Edge)
- **Widget registry**: mỗi widget khai báo id, các cỡ hỗ trợ (1×1, 2×1, 2×2, 4×1...), nguồn dữ liệu cần, schema cài đặt, cách vẽ theo từng cỡ.
- **Data bus**: agent đẩy dữ liệu theo chủ đề (`system.cpu`, `media.now_playing`, `obs.scenes`...), điện thoại chỉ đăng ký chủ đề mà widget đang hiển thị.
- Lưới **thích ứng theo kích thước màn hình** (số cột/hàng đổi theo tỉ lệ), vì màn hình rời có thể từ 2:1 đến 3:1 hoặc hơn, và có thể dọc.
- Nhiều layout/profile, chuyển bằng tab, vuốt hoặc tự động theo ngữ cảnh.
- Chế độ chỉnh sửa: nhấn giữ, kéo thả, kéo góc đổi cỡ.
- Vuốt đổi trang có thể xung đột với slider: chỉ cho vuốt ở viền/thanh tab hoặc kết hợp tab.

### 8.6 Màn hình rời (cắm vào máy tính)
Khả thi, và Windows coi nó là màn hình bình thường nên **không cần driver riêng**:
1. Agent liệt kê các màn hình, cho chọn đích (**nhớ theo mã thiết bị**, không theo số thứ tự).
2. Mở cửa sổ không viền phủ kín màn hình đó (WebView2 trong ứng dụng C#, hoặc Edge/Chrome chế độ `--app`/kiosk) hiển thị giao diện web qua `localhost`. Điều này gợi ý **giao diện web dùng chung** cho điện thoại và màn hình rời về lâu dài.
3. Tự khởi động cùng Windows, ẩn con trỏ trên màn hình đó, chế độ mờ/chờ nếu là OLED.
- **Cảm ứng gán nhầm màn hình:** màn cảm ứng thường nối hai dây (HDMI/USB-C cho hình, USB cho cảm ứng). Windows hay gán cảm ứng sang màn chính. Sửa bằng *Tablet PC Settings → Setup* (có sẵn trong Windows); app nên có màn hướng dẫn bước này.
- **Chạm vào màn rời làm game mất focus:** cần đặt cờ **`WS_EX_NOACTIVATE`** cho cửa sổ (nhận chạm nhưng không giành focus). Các nút gửi lệnh qua agent chứ không giả lập phím nên không cần focus. **Làm sớm, vì không có cái này thì tính năng gần như vô dụng khi chơi game.**
- **Blur tốn GPU**: tùy chọn tắt blur cho Glass (Cozy không có vấn đề này).
- **Mỗi màn hình một profile layout riêng** (điện thoại và màn rời độc lập).
- Phần cứng: màn HDMI/USB-C cỡ nhỏ hoặc màn thanh siêu rộng cảm ứng (Windows thấy như màn thường); màn trong vỏ case tùy hãng (nhiều cái cắm header USB nội bộ và hiện như màn thường, một số cần phần mềm hãng); màn USB "smart screen" chỉ hiển thị thông số thì là thiết bị nối tiếp nhận ảnh do phần mềm đẩy, thường không cảm ứng, là hướng phụ.

### 8.7 Việc nhỏ cần làm
- Ghép đôi bằng QR; chọn card mạng; tùy chọn khởi động cùng Windows và icon khay hệ thống (system tray); đóng gói agent thành `.exe` (self-contained, `dotnet publish`).
- Giữ kết nối nền trên Android khi tắt màn hình là điểm yếu: nếu muốn widget/thông báo phải dùng foreground service. Dùng như màn hình phụ đang mở app thì không sao. Cho phép nhập IP thủ công vì Wi-Fi guest hoặc mạng bật client isolation sẽ chặn thiết bị thấy nhau; có thể thêm mDNS để tự tìm máy.
- Bản dọc (khoảng 390×844): layout khác hẳn, nên làm riêng nếu Duy cần.

### 8.8 Kết nối qua cáp USB (ADB), đã chốt 02/12/2026, **đã làm và chạy thật 03/12/2026**
- Agent: `Agent/UsbBridge.cs` hỏi `adb devices` mỗi 3 giây, thấy `device` thì `adb reverse`; rút cáp thì quên, cắm lại tự mở lại. Trạng thái trả qua `/api/status` → mục `usb`, Studio hiện ở "Kết nối thiết bị". Tìm adb theo ANDROID_HOME → ANDROID_SDK_ROOT → %LOCALAPPDATA%\Android\Sdk → PATH.
- App: tab "Cáp USB" trên màn kết nối, nối `127.0.0.1`; đã thử trên Galaxy A30 (Android 13): tự kết nối lại khi mở app.
- **Cách chạy:** agent định kỳ chạy `adb devices` (hoặc `adb track-devices`). Thấy máy ở trạng thái `device` thì chạy `adb -s <serial> reverse tcp:48765 tcp:48765`. App điện thoại thử nối `ws://127.0.0.1:48765/ws`: được là đang có cáp. Giao thức giữ nguyên.
- **Trạng thái `unauthorized`** trong `adb devices` nghĩa là điện thoại đang hiện hộp thoại "Cho phép gỡ lỗi USB?": Studio hiện "Chờ bấm Cho phép".
- **Vẫn giữ mã ghép đôi qua USB:** cổng 48765 trên điện thoại mở cho mọi app trên điện thoại (localhost), nên không bỏ mã. Ý tưởng chưa kiểm chứng: agent gửi mã sang app bằng `adb shell am start ... --es code <mã>` để người dùng khỏi gõ.
- **Ưu tiên cáp khi có cả Wi‑Fi;** rút cáp thì app tự quay về Wi‑Fi đã lưu.
- **adb.exe: chưa đóng gói kèm agent.** Giấy phép Android SDK cấm phân phối lại SDK, trừ phần có giấy phép mã nguồn mở riêng; adb gốc là Apache 2.0 nhưng chưa có xác nhận chính thức cho bản `adb.exe` dựng sẵn ([điều khoản SDK](https://developer.android.com/sdk/terms)). Bản đầu: agent tìm adb theo thứ tự đường dẫn trong `config.json` → PATH → `%LOCALAPPDATA%\Android\Sdk\platform-tools` → `D:\Android\Sdk\platform-tools` (máy Duy có sẵn); không thấy thì hướng dẫn tải [SDK Platform Tools](https://developer.android.com/tools/releases/platform-tools) của Google. Xem lại nếu phát hành công khai.
- **App không tự kiểm tra được Gỡ lỗi USB đã bật chưa:** tài liệu Android ghi `Settings.Global.ADB_ENABLED` luôn trả 0 với app bên thứ ba ([Settings.Global](https://developer.android.com/reference/android/provider/Settings.Global)). Vì vậy màn kết nối USB trên điện thoại chỉ hướng dẫn các bước, còn trạng thái thật lấy từ việc nối được 127.0.0.1 và từ Studio (đọc `adb devices`). Bản mẫu artifact (màn "Kết nối") đã theo đúng cách này: một dòng trạng thái thật + 3 bước hướng dẫn, mã ghép đôi nhập ở lần đầu.

---

## 9. Việc đầu tiên khi bắt đầu phiên mới

1. Hỏi Duy đã chạy được `dotnet run` và app điện thoại chưa. **Nếu chưa, gỡ lỗi từ ảnh chụp lỗi** (đây là lần chạy đầu tiên của toàn bộ code).
2. Khi kết nối chạy được: làm nhiệt độ/GPU (8.1) để trang hệ thống khớp với mockup, rồi ảnh bìa (8.2).
3. Sau đó chọn một trong: lyrics + danh sách bài (8.3), OBS (8.4), trình chỉnh layout (mốc 6).

**Câu hỏi còn để ngỏ (cần Duy quyết):**
- Có cần bản dọc không?
- Trình chỉnh layout làm bằng trang web trong trình duyệt trước, hay cửa sổ desktop riêng ngay?
- Lyrics: dùng nguồn nào (LRCLIB hay nguồn khác)?
- Discord: dừng ở cách A/C hay làm hẳn RPC?
- Có định phát hành công khai không (ảnh hưởng quyết định Spotify API)?

---

## 10. Quy ước làm việc với Duy

- Trả lời bằng **tiếng Việt**, chi tiết, giải thích lý do của từng lựa chọn kỹ thuật và thiết kế. Thuật ngữ lập trình giải thích ngắn gọn, đời thường.
- **Đưa file hoàn chỉnh** (hoặc zip) để Duy dán/giải nén; không đưa đoạn vá lẻ khó áp dụng. Ghi rõ đường dẫn file và lệnh chạy.
- Chia **mốc nhỏ**, mỗi mốc có tiêu chí "xong khi...". Nhắc `git commit`.
- **Không khẳng định "đã chạy được" khi chưa chạy.** Nói rõ cái gì đã kiểm chứng, cái gì chưa. Trước đây, môi trường của Claude không có .NET/Flutter nên không biên dịch được.
- Tránh phụ thuộc thư viện ngoài ở agent khi không cần (giảm lỗi lần chạy đầu).
- Lỗi thì Duy chụp màn hình gửi lại; đọc kỹ ảnh, xác định nguyên nhân rồi đưa file sửa hoàn chỉnh.
- Với thứ có thể đã thay đổi (chính sách Spotify/Discord API, phiên bản .NET/Flutter, tên gói): **tra cứu lại** trước khi khẳng định.
- Không đưa lời bài hát thật vào code/mockup (dữ liệu mẫu phải tự viết).
- Duy dùng giao diện kính mờ (liquid glass) ở các sản phẩm khác của mình, nhưng ở app này đã chọn rõ: **Glass nhẹ (không blur) + Cozy**, chỉ hai theme.

---

## 11. Nguồn tham khảo đã tra cứu

- Spotify: [Update on Developer Access and Platform Security (6/2/2026)](https://developer.spotify.com/blog/2026-02-06-update-on-developer-access-and-platform-security)
- Spotify: [Web API quota updates for Development Mode (23/7/2026)](https://developer.spotify.com/blog/2026-07-23-web-api-quota-updates)
- Spotify: [Quota modes](https://developer.spotify.com/documentation/web-api/concepts/quota-modes)
- Spotify: [Updating the Criteria for Web API Extended Access](https://developer.spotify.com/blog/2025-04-15-updating-the-criteria-for-web-api-extended-access)
- Spotify: [February 2026 Web API Dev Mode Changes – Migration Guide](https://developer.spotify.com/documentation/web-api/tutorials/february-2026-migration-guide) (chưa đọc nội dung; cần xem danh sách endpoint còn dùng được)
- Các mục về OBS websocket, Discord RPC, SMTC, LibreHardwareMonitor, LRCLIB, Tablet PC Setup, `WS_EX_NOACTIVATE` là kiến thức chung của Claude **chưa tra cứu lại**; cần kiểm chứng trước khi dựa vào.

---

## 12. Prompt gợi ý để mở phiên mới

> Mình là Duy. Đây là dự án DeckApp (xem `PROJECT_CONTEXT.md` trong thư mục `D:\DeckApp`). Bạn hãy đọc kỹ file đó rồi tiếp tục với mình.
> Hiện mình [đã chạy được agent và app điện thoại / đang bị lỗi này (kèm ảnh chụp)]. Hãy giúp mình làm bước tiếp theo,
> trả lời bằng tiếng Việt, đưa file hoàn chỉnh, và nói rõ phần nào chưa được kiểm chứng.
