import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../connection.dart';
import '../deck_grid.dart';
import '../models.dart';
import '../theme.dart';
import '../util.dart';

const _batteryChannel = MethodChannel('deckapp/battery'); // MainActivity.kt trả về % pin

/// Pin dưới mức này (và không cắm sạc) thì thanh trên cùng đổi màu cảnh báo.
const lowBattery = 20;

const _batteryBars = [
  Icons.battery_0_bar_rounded, Icons.battery_1_bar_rounded, Icons.battery_2_bar_rounded,
  Icons.battery_3_bar_rounded, Icons.battery_4_bar_rounded, Icons.battery_5_bar_rounded,
  Icons.battery_6_bar_rounded, Icons.battery_full_rounded,
];

/// Biểu tượng pin theo %: đang sạc thì hình tia sét, còn lại số vạch tăng dần tới đầy.
IconData batteryIcon(int level, bool charging) =>
    charging ? Icons.battery_charging_full_rounded : _batteryBars[clampI(level * 7 ~/ 100, 0, 7)];

/// Màn hình chính: thanh trạng thái ở trên, các trang vuốt ngang, chấm trang ở dưới.
class DeckScreen extends StatefulWidget {
  const DeckScreen({super.key, required this.conn, required this.t});

  final Connection conn;
  final DeckTheme t;

  @override
  State<DeckScreen> createState() => _DeckScreenState();
}

class _DeckScreenState extends State<DeckScreen> {
  final PageController _pc = PageController();
  int _page = 0;

  ({int level, bool charging})? _battery; // null: máy không báo pin

  @override
  void initState() {
    super.initState();
    _clock; // khởi động đồng hồ
    _readBattery();
  }

  Future<void> _readBattery() async {
    try {
      final m = await _batteryChannel.invokeMapMethod<String, Object>('get');
      if (!mounted) return;
      setState(() => _battery = m == null ? null : (level: m['level'] as int, charging: m['charging'] as bool));
    } on PlatformException {
      // Không đọc được pin thì thôi không hiện, app vẫn chạy bình thường.
    }
  }

  @override
  void dispose() {
    _clock.cancel();
    _pc.dispose();
    super.dispose();
  }

  // Đồng hồ trên thanh trạng thái: vẽ lại mỗi 10 giây là đủ (chỉ hiện giờ:phút); đọc lại pin cùng lúc.
  late final Timer _clock = Timer.periodic(
    const Duration(seconds: 10),
    (_) {
      setState(() {});
      _readBattery();
    },
  );

  /// Pin điện thoại: app toàn màn hình che thanh trạng thái của Android nên tự hiện ở đây.
  Widget _batteryInfo(({int level, bool charging}) b) {
    final t = widget.t;
    final low = !b.charging && b.level <= lowBattery;
    final color = low ? t.hot : (b.charging ? t.ok : t.muted);
    return Semantics(
      label: 'Pin điện thoại ${b.level}%${b.charging ? ', đang sạc' : low ? ', pin yếu' : ''}',
      excludeSemantics: true,
      child: Row(
        children: [
          Icon(batteryIcon(b.level, b.charging), size: 18, color: color),
          const SizedBox(width: 2),
          Text(
            '${b.level}%',
            style: t.ts(13, w: low ? FontWeight.w700 : FontWeight.w600, color: low ? t.hot : null, tabular: true),
          ),
        ],
      ),
    );
  }

  /// Thanh trạng thái phía trên: giờ, ngày, máy tính đang nối, đổi theme, ngắt kết nối.
  Widget _header() {
    final t = widget.t;
    final conn = widget.conn;
    final now = DateTime.now();
    final date = dateLabel(now);
    final pc = conn.machine.isEmpty ? 'Máy tính' : conn.machine;
    return SizedBox(
      height: 44,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            '${two(now.hour)}:${two(now.minute)}',
            style: t.ts(26, w: FontWeight.w700, tabular: true, letter: -0.5),
          ),
          const SizedBox(width: 10),
          Text(date, style: t.ts(13, color: t.muted)),
          const Spacer(),
          if (_battery case final b?) ...[_batteryInfo(b), const SizedBox(width: 16)],
          Semantics(
            label: 'Đã kết nối với $pc${conn.viaUsb ? ' qua cáp USB' : ' qua Wi-Fi'}',
            excludeSemantics: true,
            child: Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(color: t.ok, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Text(pc, style: t.ts(13, w: FontWeight.w600)),
                Text(conn.viaUsb ? ' · USB' : ' · Wi‑Fi', style: t.ts(12, color: t.muted)),
              ],
            ),
          ),
          // Giao diện đổi trong Studio trên máy tính (Cài đặt › Giao diện), không đổi ở đây.
          // Ngắt kết nối nằm trong menu ···: icon "xích gạch" đứng cạnh chấm xanh dễ bị đọc là đang mất kết nối.
          const SizedBox(width: 4),
          PopupMenuButton<void>(
            tooltip: 'Thêm',
            color: t.dark ? const Color(0xFF1B1F27) : Colors.white,
            icon: Icon(Icons.more_horiz_rounded, color: t.muted, size: 22),
            itemBuilder: (_) => [
              PopupMenuItem(
                onTap: conn.disconnect,
                child: Row(children: [
                  Icon(Icons.link_off_rounded, size: 20, color: t.text),
                  const SizedBox(width: 12),
                  Text('Ngắt kết nối', style: t.ts(14)),
                ]),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Chấm trang phía dưới. Đổi trang bằng cách vuốt ngang; bấm vào chấm cũng được.
  Widget _dots(List<PageSpec> pages, int cur) {
    final t = widget.t;
    return SizedBox(
      height: 20,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < pages.length; i++)
            Semantics(
              button: true,
              selected: i == cur,
              label: 'Trang ${pages[i].name}',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _pc.animateToPage(
                  i,
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOut,
                ),
                child: SizedBox(
                  width: 26,
                  height: 20,
                  child: Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: i == cur ? 18 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == cur ? t.accent : t.dot,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _reconnecting() {
    final t = widget.t;
    // Phủ bằng màu nền của chính theme (không dùng đen cứng), màu quay theo màu nhấn.
    return Semantics(
      liveRegion: true,
      child: Container(
        color: t.base.withValues(alpha: 0.9),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: t.accent),
            const SizedBox(height: 14),
            Text(
              'Mất kết nối với máy tính, đang thử lại…',
              style: t.ts(15, w: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: widget.conn.disconnect,
              style: TextButton.styleFrom(
                foregroundColor: t.accent,
                minimumSize: const Size(48, 48),
              ),
              child: Text('Ngắt kết nối', style: t.ts(14, w: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final conn = widget.conn;
    final pages = [...?conn.layout?.pages.where((p) => !p.hidden)]; // trang con chỉ mở từ phím
    final cur = pages.isEmpty ? 0 : clampI(_page, 0, pages.length - 1);

    return Scaffold(
      body: t.background(
        child: Stack(
          children: [
            SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 4, 16, 2),
              child: Column(
                children: [
                  _header(),
                  const SizedBox(height: 6),
                  Expanded(
                    child: pages.isEmpty
                        ? Center(
                            child: Text(
                              'Đang tải layout…',
                              style: t.ts(14, color: t.muted),
                            ),
                          )
                        : PageView(
                            controller: _pc,
                            onPageChanged: (i) => setState(() => _page = i),
                            children: [
                              for (final p in pages)
                                PageGrid(page: p, conn: conn, t: t),
                            ],
                          ),
                  ),
                  const SizedBox(height: 4),
                  _dots(pages, cur),
                ],
              ),
            ),
            if (conn.status != ConnStatus.connected)
              Positioned.fill(child: _reconnecting()),
          ],
        ),
      ),
    );
  }
}
