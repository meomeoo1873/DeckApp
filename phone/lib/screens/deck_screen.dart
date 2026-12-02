import 'package:flutter/material.dart';

import '../connection.dart';
import '../deck_widgets.dart';
import '../models.dart';
import '../theme.dart';
import '../util.dart';

/// Màn hình chính: các trang vuốt ngang + thanh tab ở dưới.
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
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  Widget _tab(String name, bool on, VoidCallback onTap) {
    final t = widget.t;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? t.accent : Colors.transparent,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              child: Text(
                name,
                style: t.ts(
                  14,
                  w: on ? FontWeight.w700 : FontWeight.w600,
                  color: on ? t.onAccent : t.muted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomBar(List<PageSpec> pages, int cur) {
    final t = widget.t;
    // Không bọc thanh tab trong thẻ nữa: tab đang chọn tự nổi bằng màu nhấn.
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < pages.length; i++)
                    _tab(pages[i].name, i == cur, () {
                      _pc.animateToPage(
                        i,
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                      );
                    }),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Đổi sang giao diện ${t.next.name}',
            onPressed: () => widget.conn.setTheme(t.next.key),
            color: t.muted,
            icon: Icon(
              t.dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Ngắt kết nối',
            onPressed: widget.conn.disconnect,
            color: t.muted,
            icon: const Icon(Icons.link_off_rounded),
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
    final pages = conn.layout?.pages ?? const <PageSpec>[];
    final cur = pages.isEmpty ? 0 : clampI(_page, 0, pages.length - 1);

    return Scaffold(
      body: t.background(
        child: Stack(
          children: [
            SafeArea(
              minimum: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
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
                  const SizedBox(height: 8),
                  _bottomBar(pages, cur),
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
