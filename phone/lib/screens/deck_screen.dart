import 'dart:async';

import 'package:flutter/material.dart';

import '../connection.dart';
import '../deck_widgets.dart';
import '../models.dart';
import '../theme.dart';
import '../util.dart';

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

  @override
  void initState() {
    super.initState();
    _clock; // khởi động đồng hồ
  }

  @override
  void dispose() {
    _clock.cancel();
    _pc.dispose();
    super.dispose();
  }

  // Đồng hồ trên thanh trạng thái: vẽ lại mỗi 10 giây là đủ (chỉ hiện giờ:phút).
  late final Timer _clock = Timer.periodic(
    const Duration(seconds: 10),
    (_) => setState(() {}),
  );

  static const _weekdays = [
    'Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ Nhật',
  ];

  /// Thanh trạng thái phía trên: giờ, ngày, máy tính đang nối, đổi theme, ngắt kết nối.
  Widget _header() {
    final t = widget.t;
    final conn = widget.conn;
    final now = DateTime.now();
    final date = '${_weekdays[now.weekday - 1]}, ${two(now.day)}/${two(now.month)}';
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
                if (conn.viaUsb) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.usb_rounded, size: 16, color: t.muted),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Đổi sang giao diện ${t.next.name}',
            onPressed: () => conn.setTheme(t.next.key),
            color: t.muted,
            iconSize: 20,
            icon: Icon(t.dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
          ),
          IconButton(
            tooltip: 'Ngắt kết nối',
            onPressed: conn.disconnect,
            color: t.muted,
            iconSize: 20,
            icon: const Icon(Icons.link_off_rounded),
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
        color: t.bgColors[1].withValues(alpha: 0.9),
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
