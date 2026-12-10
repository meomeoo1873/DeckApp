import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'discovery.dart';
import 'models.dart';

enum ConnStatus { disconnected, connecting, connected }

/// Giữ kết nối WebSocket tới agent trên máy tính, và toàn bộ dữ liệu nhận về.
class Connection extends ChangeNotifier {
  static const int port = 48765; // phải khớp DeckServer.Port bên agent
  static const int historyLength = 60;

  ConnStatus status = ConnStatus.disconnected;
  String? error;

  LayoutSpec? layout;
  Stats stats = const Stats();
  MediaInfo media = const MediaInfo();
  LyricsInfo lyrics = const LyricsInfo();
  QueueInfo queue = const QueueInfo();
  DiscordInfo discord = const DiscordInfo();
  bool pcMuted = false; // loa máy tính đang tắt tiếng
  List<(String id, String name, bool def)> outputs =
      const []; // loa/tai nghe của máy tính
  Map<String, Uint8List> keyIcons =
      const {}; // "trang/ô" -> icon app của phím mở app
  ObsInfo obs = const ObsInfo();
  DateTime obsAt = DateTime.now(); // lúc nhận tin obs, để đồng hồ ghi hình chạy tiếp giữa hai tin
  DateTime mediaAt = DateTime.now(); // lúc nhận tin media, để tính vị trí giữa hai lần cập nhật

  /// Vị trí bài hát lúc này: máy tính chỉ gửi mỗi giây, nên cộng thêm thời gian đã trôi khi đang phát.
  double get livePos {
    if (!media.playing) return media.pos;
    final p =
        media.pos + DateTime.now().difference(mediaAt).inMilliseconds / 1000;
    return media.dur > 0 && p > media.dur ? media.dur : p;
  }

  Uint8List? art; // ảnh bìa bài đang phát
  String artKey = '';

  /// Ảnh bìa khớp bài đang phát (bài mới chưa có ảnh thì trả null, không hiện ảnh bài cũ).
  Uint8List? get currentArt =>
      media.artKey.isNotEmpty && media.artKey == artKey ? art : null;
  final List<double> cpuHistory = [];
  final List<double> netHistory = [];
  final List<double> gpuHistory = [];

  /// Địa chỉ dùng khi cắm cáp: agent chạy `adb reverse` nên máy tính hiện ra ở localhost của điện thoại.
  static const String usbHost = '127.0.0.1';

  String ip = '';
  String code = ''; // mã 6 số, chỉ dùng khi nhập thủ công
  String machine = ''; // tên máy tính, nhận trong tin "welcome"

  /// Ghép đôi bằng cách chạm tên máy: mỗi máy tính (theo mã máy) cho điện thoại này một khóa riêng.
  String pcId = '';
  Map<String, String> tokens = {};
  String deviceId = ''; // mã ngẫu nhiên của điện thoại này, tạo một lần
  String deviceName = 'Điện thoại';

  /// Mã 4 số khi máy tính đang hỏi "Cho phép?"; null khi không chờ.
  String? pairCode;
  String pairPc = '';

  bool get canResume =>
      ip.isNotEmpty && (code.isNotEmpty || tokens.containsKey(pcId));

  bool get viaUsb => ip == usbHost;

  /// Mục "appearance" trong layout (theme, font, bg, bar, screen), chọn trong Studio. Nhớ lại để lần mở sau hiện đúng ngay.
  Map<String, String> look = const {};
  bool autoConnect = false;

  WebSocketChannel? _ch;
  StreamSubscription<dynamic>? _sub;
  Timer? _retry;
  Timer? _watchdog;
  bool _wantConnected = false;
  bool _everAuthed = false;

  /// Đang ở trong phiên làm việc: đã ghép đôi xong (kể cả lúc đang tự kết nối lại).
  bool get inSession =>
      status == ConnStatus.connected || (_everAuthed && _wantConnected);

  // ------------------------------------------------------------ Lưu trữ

  Future<void> loadPrefs() async {
    final p = await SharedPreferences.getInstance();
    ip = p.getString('ip') ?? '';
    code = p.getString('code') ?? '';
    pcId = p.getString('pc') ?? '';
    final tk = _tryDecode(p.getString('tokens'));
    tokens = {
      if (tk is Map)
        for (final e in tk.entries)
          if (e.key is String && e.value is String)
            e.key as String: e.value as String,
    };
    deviceId = p.getString('deviceId') ?? '';
    if (deviceId.isEmpty) {
      final r = Random.secure();
      deviceId = List.generate(
        16,
        (_) => r.nextInt(16).toRadixString(16),
      ).join();
      await p.setString('deviceId', deviceId);
    }
    try {
      deviceName =
          await const MethodChannel('deckapp/device')
              .invokeMethod<String>('name') ??
          deviceName;
    } catch (_) {}
    look = _lookFrom(_tryDecode(p.getString('look')));
    autoConnect = p.getBool('auto') ?? false;
  }

  Future<void> _savePrefs() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('ip', ip);
    await p.setString('code', code);
    await p.setString('pc', pcId);
    await p.setString('tokens', jsonEncode(tokens));
    await p.setString('look', jsonEncode(look));
    await p.setBool('auto', autoConnect);
  }

  static Object? _tryDecode(String? s) {
    try {
      return s == null ? null : jsonDecode(s);
    } catch (_) {
      return null;
    }
  }

  static Map<String, String> _lookFrom(Object? a) => {
    if (a is Map)
      for (final e in a.entries)
        if (e.key is String && e.value is String)
          e.key as String: e.value as String,
  };

  // ------------------------------------------------------------ Kết nối

  /// Nhập thủ công: IP (hoặc 127.0.0.1 khi qua cáp) và mã 6 số.
  void connect(String ip, String code) => _start(ip.trim(), code.trim(), pcId);

  /// Chạm vào máy tìm thấy: đã ghép thì vào luôn, chưa thì máy tính hỏi Cho phép.
  void connectTo(FoundPc pc) => _start(pc.host, '', pc.id);

  /// Mở app: nối lại máy lần trước theo cách lần trước.
  void resume() => _start(ip, code, pcId);

  void _start(String ip, String code, String pcId) {
    this.ip = ip;
    this.code = code;
    this.pcId = pcId;
    pairCode = null;
    _wantConnected = true;
    _everAuthed = false;
    error = null;
    _retry?.cancel();
    _clearData();
    _open();
  }

  void disconnect() {
    _wantConnected = false;
    pairCode = null;
    _everAuthed = false;
    autoConnect = false;
    _retry?.cancel();
    _watchdog?.cancel();
    _sub?.cancel();
    _sub = null;
    final ch = _ch;
    _ch = null;
    if (ch != null) {
      try {
        ch.sink.close();
      } catch (_) {}
    }
    status = ConnStatus.disconnected;
    _clearData();
    notifyListeners();
    _savePrefs();
  }

  void _open() {
    _sub?.cancel();
    _sub = null;
    final old = _ch;
    _ch = null;
    if (old != null) {
      try {
        old.sink.close();
      } catch (_) {}
    }

    status = ConnStatus.connecting;
    notifyListeners();

    final WebSocketChannel ch;
    try {
      ch = WebSocketChannel.connect(Uri.parse('ws://$ip:$port/ws'));
    } catch (_) {
      _wantConnected = false;
      status = ConnStatus.disconnected;
      error = 'Địa chỉ IP không hợp lệ';
      notifyListeners();
      return;
    }
    _ch = ch;

    final failMsg = viaUsb
        ? 'Chưa thấy máy tính qua cáp. Kiểm tra cáp, Gỡ lỗi USB và DeckAgent trên máy tính.'
        : 'Không kết nối được tới $ip. Kiểm tra cùng Wi-Fi, firewall và địa chỉ IP.';

    ch.ready
        .timeout(const Duration(seconds: 5))
        .then((_) {
          if (identical(ch, _ch)) {
            ch.sink.add(
              jsonEncode(
                code.isNotEmpty
                    ? {'type': 'hello', 'code': code}
                    : {
                        'type': 'hello',
                        'token': ?tokens[pcId],
                        'deviceId': deviceId,
                        'device': deviceName,
                      },
              ),
            );
          }
        })
        .catchError((Object e) {
          _closed(ch, failMsg);
        });

    _sub = ch.stream.listen(
      (raw) {
        _kick(ch);
        _onMessage(raw);
      },
      onError: (Object e) =>
          _closed(ch, _everAuthed ? 'Mất kết nối với máy tính' : failMsg),
      onDone: () => _closed(ch, null),
      cancelOnError: true,
    );
  }

  /// Agent gửi thông số mỗi giây. Im lặng quá 6 giây (Wi-Fi rớt mà điện thoại chưa biết) thì coi như mất kết nối.
  /// Lúc chờ bấm Cho phép thì agent im tới 60 giây.
  void _kick(WebSocketChannel ch) {
    _watchdog?.cancel();
    _watchdog = Timer(
      Duration(seconds: pairCode != null ? 75 : 6),
      () => _closed(ch, 'Mất kết nối với máy tính'),
    );
  }

  void _closed(WebSocketChannel ch, String? msg) {
    if (!identical(ch, _ch)) return; // kênh cũ, bỏ qua
    _watchdog?.cancel();
    _sub?.cancel();
    _sub = null;
    _ch = null;
    try {
      ch.sink.close();
    } catch (_) {}

    if (_everAuthed && _wantConnected) {
      // Đang dùng mà bị rớt: tự thử lại sau 2 giây.
      status = ConnStatus.connecting;
      _retry?.cancel();
      _retry = Timer(const Duration(seconds: 2), () {
        if (_wantConnected) _open();
      });
    } else {
      _wantConnected = false;
      pairCode = null;
      status = ConnStatus.disconnected;
      error ??= msg ?? 'Mất kết nối với máy tính';
    }
    notifyListeners();
  }

  // ------------------------------------------------------------ Nhận tin

  void _onMessage(dynamic raw) {
    if (raw is! String) return;

    final dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return;
    }
    if (decoded is! Map<String, dynamic>) return;
    final m = decoded;

    switch (m['type']) {
      case 'pairing':
        pairCode = m['code'] as String?;
        pairPc = (m['name'] as String?) ?? '';
        if (_ch != null) _kick(_ch!);
        break;

      case 'paired':
        final id = m['id'], token = m['token'];
        if (id is String && token is String) {
          pcId = id;
          tokens[id] = token;
        }
        pairCode = null;
        _savePrefs();
        break;

      case 'welcome':
        _everAuthed = true;
        status = ConnStatus.connected;
        pairCode = null;
        machine = (m['name'] as String?) ?? '';
        if (m['id'] is String) pcId = m['id'] as String;
        error = null;
        autoConnect = true;
        _savePrefs();
        break;

      case 'error':
        final reason = m['reason'];
        if (reason == 'bad_code') {
          error = 'Sai mã ghép đôi';
        } else if (reason == 'locked') {
          error = 'Bị từ chối nhiều lần, hãy thử lại sau 1 phút';
        } else if (reason == 'denied') {
          error = 'Máy tính đã bấm Từ chối';
        } else if (reason == 'timeout') {
          error =
              'Không ai bấm Cho phép trên máy tính. Chạm lại để thử lần nữa.';
        } else if (reason == 'busy') {
          error = 'Máy tính đang hỏi Cho phép cho một điện thoại khác. Thử lại sau ít giây.';
        } else if (reason == 'unpaired') {
          tokens.remove(pcId);
          _savePrefs();
          error = 'Máy tính đã gỡ điện thoại này. Chạm lại tên máy để ghép đôi lại.';
        } else {
          error = 'Lỗi từ máy tính: $reason';
        }
        // Dừng hẳn, không chờ agent đóng kết nối, để màn hình nhập mã hiện lại ngay.
        pairCode = null;
        _wantConnected = false;
        _everAuthed = false;
        _retry?.cancel();
        _watchdog?.cancel();
        _sub?.cancel();
        _sub = null;
        final bad = _ch;
        _ch = null;
        try {
          bad?.sink.close();
        } catch (_) {}
        status = ConnStatus.disconnected;
        _clearData();
        break;

      case 'layout':
        final l = m['layout'];
        if (l is Map<String, dynamic>) {
          layout = LayoutSpec.fromJson(l);
          final a = _lookFrom(l['appearance']);
          if (!mapEquals(a, look)) {
            look = a;
            _savePrefs();
          }
        }
        break;

      case 'stats':
        stats = Stats.fromJson(m);
        _push(cpuHistory, stats.cpu);
        _push(netHistory, stats.netDown);
        if (stats.gpuLoad != null) _push(gpuHistory, stats.gpuLoad!);
        break;

      case 'media':
        media = MediaInfo.fromJson(m);
        mediaAt = DateTime.now();
        break;

      case 'lyrics':
        lyrics = LyricsInfo.fromJson(m);
        break;

      case 'discord':
        discord = DiscordInfo.fromJson(m);
        break;

      case 'queue':
        queue = QueueInfo.fromJson(m);
        break;

      case 'audio':
        pcMuted = m['muted'] == true;
        outputs = [
          for (final o
              in (m['outputs'] is List ? m['outputs'] as List : const []))
            if (o is Map)
              ('${o['id'] ?? ''}', '${o['name'] ?? ''}', o['def'] == true),
        ];
        break;

      case 'obs':
        obs = ObsInfo.fromJson(m);
        obsAt = DateTime.now();
        break;

      case 'keyicons':
        final icons = m['icons'];
        keyIcons = {
          if (icons is Map)
            for (final e in icons.entries)
              if (e.value is String)
                '${e.key}': base64Decode(e.value as String),
        };
        break;

      case 'art':
        // Ảnh bìa chỉ được gửi khi đổi bài; giải mã một lần rồi giữ lại.
        try {
          art = base64Decode(m['data'] as String);
          artKey = m['key'] as String;
        } catch (_) {
          art = null;
        }
        break;

      default:
        return; // loại tin lạ (agent mới hơn app): không vẽ lại
    }
    notifyListeners();
  }

  /// Ngắt hẳn hoặc nối máy khác: bỏ dữ liệu cũ để không hiện thông số, bài hát, icon của phiên trước.
  void _clearData() {
    layout = null;
    stats = const Stats();
    media = const MediaInfo();
    lyrics = const LyricsInfo();
    queue = const QueueInfo();
    discord = const DiscordInfo();
    obs = const ObsInfo();
    pcMuted = false;
    outputs = const [];
    keyIcons = const {};
    art = null;
    artKey = '';
    cpuHistory.clear();
    netHistory.clear();
    gpuHistory.clear();
  }

  void _push(List<double> list, double v) {
    list.add(v);
    if (list.length > historyLength) {
      list.removeAt(0);
    }
  }

  // ------------------------------------------------------------ Gửi lệnh

  /// value: số giây khi tua (media.seek), 0..100 khi đặt âm lượng (media.volume), tên bài (spotify.skip).
  void sendAction(String id, [Object? value]) {
    if (status != ConnStatus.connected) return;
    _ch?.sink.add(jsonEncode({'type': 'action', 'id': id, 'value': ?value}));
  }

  @override
  void dispose() {
    _retry?.cancel();
    _watchdog?.cancel();
    _sub?.cancel();
    _ch?.sink.close();
    super.dispose();
  }
}
