import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'connection.dart';

/// Một máy tính chạy DeckAgent vừa tìm thấy.
class FoundPc {
  const FoundPc({required this.id, required this.name, required this.host});

  final String
  id; // mã máy (PcId bên agent), để nhớ khóa ghép đôi riêng cho từng máy
  final String name;
  final String host; // IP trong Wi-Fi, hoặc 127.0.0.1 khi qua cáp

  bool get usb => host == Connection.usbHost;
}

/// Tìm máy tính khi đang ở màn hình kết nối: mỗi 2 giây phát "DECKAPP?" (UDP) trong Wi-Fi,
/// và hỏi 127.0.0.1/hello xem có máy nào nối qua cáp USB (adb reverse chỉ chuyển TCP).
class Discovery extends ChangeNotifier {
  static const _ask = 'DECKAPP?';
  static const _forget = Duration(
    seconds: 7,
  ); // không trả lời mấy lần liền thì bỏ khỏi danh sách

  final Map<String, (FoundPc, DateTime)> _seen = {};
  RawDatagramSocket? _sock;
  Timer? _tick;
  final Set<String> _busy = {};
  List<String> _hosts = const [];
  bool _stopped = false;
  DateTime _started = DateTime.now();

  /// Máy qua cáp lên đầu, rồi theo tên.
  List<FoundPc> get found {
    final l = _seen.values.map((e) => e.$1).toList();
    l.sort(
      (a, b) => a.usb != b.usb ? (a.usb ? -1 : 1) : a.name.compareTo(b.name),
    );
    return l;
  }

  /// Đã tìm một lúc mà chưa thấy gì: hiện gợi ý kiểm tra.
  bool get searchedLong =>
      DateTime.now().difference(_started) > const Duration(seconds: 6);

  /// hosts: IP đã nhớ, hỏi thẳng qua TCP vì tin phát UDP không qua được router (hai mạng con khác nhau).
  Future<void> start({List<String> hosts = const []}) async {
    _started = DateTime.now();
    _hosts = hosts;
    try {
      final s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      if (_stopped) {
        s.close();
        return;
      }
      s.broadcastEnabled = true;
      s.listen((e) {
        if (e != RawSocketEvent.read) return;
        final d = s.receive();
        if (d == null) return;
        _add(
          utf8.decode(d.data, allowMalformed: true),
          d.address.address,
          usb: false,
        );
      });
      _sock = s;
    } catch (_) {
      // không mở được UDP (hiếm): vẫn tìm được qua cáp
    }
    _tick = Timer.periodic(const Duration(seconds: 2), (_) => _probe());
    _probe();
  }

  void stop() {
    _stopped = true;
    _tick?.cancel();
    _sock?.close();
    _sock = null;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }

  Future<void> _probe() async {
    if (_stopped) return;
    final now = DateTime.now();
    final before = _seen.length;
    _seen.removeWhere((_, v) => now.difference(v.$2) > _forget);
    if (_seen.length != before) notifyListeners();

    final s = _sock;
    if (s != null) {
      final msg = ascii.encode(_ask);
      // 255.255.255.255 thường đủ; thêm địa chỉ phát của từng mạng (đoán /24) cho router chặn kiểu trên.
      final targets = {'255.255.255.255'};
      try {
        for (final nic in await NetworkInterface.list(
          type: InternetAddressType.IPv4,
        )) {
          for (final a in nic.addresses) {
            final p = a.address.split('.');
            if (p.length == 4 && !a.isLoopback) {
              targets.add('${p[0]}.${p[1]}.${p[2]}.255');
            }
          }
        }
      } catch (_) {}
      for (final t in targets) {
        try {
          s.send(msg, InternetAddress(t), Connection.port);
        } catch (_) {}
      }
    }
    _probeHttp(Connection.usbHost);
    for (final h in _hosts) {
      _probeHttp(h);
    }
  }

  Future<void> _probeHttp(String host) async {
    if (!_busy.add(host)) return;
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 1);
    try {
      final req = await c.getUrl(
        Uri.parse('http://$host:${Connection.port}/hello'),
      );
      final res = await req.close().timeout(const Duration(seconds: 2));
      if (res.statusCode == 200) {
        _add(
          await res
              .transform(utf8.decoder)
              .join()
              .timeout(const Duration(seconds: 2)),
          host,
          usb: host == Connection.usbHost,
        );
      }
    } catch (_) {
      // chưa cắm cáp / chưa bật Gỡ lỗi USB / máy tắt
    } finally {
      c.close(force: true);
      _busy.remove(host);
    }
  }

  void _add(String body, String host, {required bool usb}) {
    if (_stopped) return;
    final Object? m;
    try {
      m = jsonDecode(body);
    } catch (_) {
      return;
    }
    if (m is! Map ||
        m['deckapp'] != 1 ||
        m['id'] is! String ||
        m['name'] is! String) {
      return;
    }
    final pc = FoundPc(
      id: m['id'] as String,
      name: m['name'] as String,
      host: host,
    );
    // Một máy có thể trả lời từ nhiều IP (dây mạng + Wi-Fi): giữ một dòng, IP mới nhất.
    final key = '${usb ? 'usb' : 'lan'}:${pc.id}';
    final isNew = _seen[key]?.$1.host != host;
    _seen[key] = (pc, DateTime.now());
    if (isNew) notifyListeners();
  }
}
