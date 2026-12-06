
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'util.dart';

/// Giao diện chọn trong Studio (Cài đặt › Giao diện), gửi sang trong layout.json ở mục "appearance":
/// theme (8 kiểu), font (A F G I), bg (nền cho glass/flat/hud), bar (kiểu thanh RAM, ổ đĩa).
/// Glass KHÔNG dùng BackdropFilter (làm giật máy); chỉ giả kính bằng nền trong suốt và viền sáng.
class DeckTheme {
  const DeckTheme({
    required this.key,
    required this.dark,
    required this.base,
    required this.card,
    required this.border,
    required this.track,
    required this.text,
    required this.muted,
    required this.accent,
    required this.accent2,
    required this.mid,
    required this.hot,
    required this.onAccent,
    required this.ok,
    required this.dot,
    required this.radius,
    this.cardGradient,
    this.shadow,
    this.glowA,
    this.glowB,
    this.glowACenter = const Alignment(-0.8, -0.88),
    this.bgGradient,
    this.grid = false,
    this.font = 'Be Vietnam Pro',
    this.numFont = 'JetBrains Mono',
    this.bar = 'smooth',
  });

  final String key;
  final bool dark;

  /// Màu nền chính; glowA/glowB là hai quầng màu loang trên nền, bgGradient thay cả nền.
  final Color base;
  final Color? glowA, glowB;
  final Alignment glowACenter;
  final Gradient? bgGradient;

  /// grid: nền kẻ ô mảnh (HUD).
  final bool grid;
  final Color card, border, track, text, muted, accent, accent2, mid, hot, onAccent;
  final Gradient? cardGradient;
  final List<BoxShadow>? shadow;

  /// ok: chấm "đã kết nối"; dot: chấm trang chưa chọn.
  final Color ok, dot;
  final double radius;

  /// font: chữ thường; numFont: chữ số (dùng khi ts(..., tabular: true)).
  final String font, numFont;

  /// smooth | battery | ring | arc | ticks
  final String bar;
  bool get roundBar => bar == 'ring' || bar == 'arc';

  static const _fonts = {
    'A': ('Be Vietnam Pro', 'JetBrains Mono'),
    'F': ('Lexend', 'Roboto Mono'),
    'G': ('Nunito', 'Nunito'),
    'I': ('Roboto', 'Roboto Mono'),
  };

  /// Nền cho 3 theme tối dùng chung: màu gốc, quầng trên trái, quầng dưới phải.
  static const _bgs = {
    'graphite': (Color(0xFF0E1014), Color(0x1AFFF4E6), Color(0x1A5EE0FF)),
    'ember': (Color(0xFF120C0B), Color(0x42FF8C3C), Color(0x33C83C5A)),
    'forest': (Color(0xFF06110F), Color(0x333CDCA0), Color(0x381E96AA)),
    'ocean': (Color(0xFF060C18), Color(0x47286EFF), Color(0x2E00C8DC)),
    'violet': (Color(0xFF090D1A), Color(0x617C5CFF), Color(0x521CA8DE)),
  };

  static const _barKeys = {'smooth', 'battery', 'ring', 'arc', 'ticks'};

  static Map<String, String>? _lastLook;
  static DeckTheme? _last;

  /// Như fromLook, nhưng dùng lại theme cũ khi vẫn là bảng look đó (Connection chỉ thay bảng khi giao diện đổi),
  /// thay vì dựng lại mỗi giây theo tin thông số.
  static DeckTheme forLook(Map<String, String> look) {
    if (!identical(look, _lastLook)) {
      _last = fromLook(look);
      _lastLook = look;
    }
    return _last!;
  }

  /// Dựng theme từ mục "appearance"; giá trị lạ thì về mặc định (glass, A, graphite, smooth).
  static DeckTheme fromLook(Map<String, String> look) {
    final f = _fonts[look['font']] ?? _fonts['A']!;
    final g = _bgs[look['bg']] ?? _bgs['graphite']!;
    final bar = _barKeys.contains(look['bar']) ? look['bar']! : 'smooth';

    DeckTheme dark(String key, {required Color card, Gradient? cardGradient, required Color border, required double radius, bool glow = true, bool grid = false}) =>
        DeckTheme(
          key: key, dark: true, base: g.$1, glowA: glow ? g.$2 : null, glowB: glow ? g.$3 : null, grid: grid,
          card: card, cardGradient: cardGradient, border: border, radius: radius,
          track: const Color(0x1AFFFFFF), text: const Color(0xFFF2F5FF), muted: const Color(0xFFA9B2CC),
          accent: const Color(0xFF5EE0FF), accent2: const Color(0xFFB794FF), mid: const Color(0xFFFFB020), hot: const Color(0xFFFF5A3C),
          onAccent: const Color(0xFF07101A), ok: const Color(0xFF3DDC97), dot: const Color(0x61FFFFFF),
          font: f.$1, numFont: f.$2, bar: bar,
        );

    switch (look['theme']) {
      case 'flat':
        return dark('flat', card: const Color(0xFF141A26), border: const Color(0xFF1E2636), radius: 14, glow: false);
      case 'hud':
        return dark('hud', card: const Color(0x065EE0FF), border: const Color(0x385EE0FF), radius: 4, glow: false, grid: true);
      case 'light':
        return DeckTheme(
          key: 'light', dark: false, base: const Color(0xFFEFE8DA),
          card: const Color(0xFFFBF7EF), border: const Color(0xFFE3D7C2), radius: 18,
          // Bóng nhỏ: trang vuốt ngang cắt mọi thứ ở mép lưới, bóng to sẽ thành một khung mờ.
          shadow: const [BoxShadow(color: Color(0x10503C1E), blurRadius: 6, offset: Offset(0, 2))],
          track: const Color(0xFFE6DCC8), text: const Color(0xFF2B2116), muted: const Color(0xFF6A5A46),
          accent: const Color(0xFF1F7A6D), accent2: const Color(0xFF7A4FC0), mid: const Color(0xFFB86E00), hot: const Color(0xFFC42E1A),
          onAccent: Colors.white, ok: const Color(0xFF1F7A4D), dot: const Color(0xFFB3A284),
          font: f.$1, numFont: f.$2, bar: bar,
        );
      case 'server':
        return DeckTheme(
          key: 'server', dark: true, base: const Color(0xFF0F1013),
          card: const Color(0xFF17181D), border: const Color(0xFF26272F), radius: 12,
          track: const Color(0xFF2A2B33), text: const Color(0xFFECECF1), muted: const Color(0xFF9A9BA8),
          accent: const Color(0xFFA78BFA), accent2: const Color(0xFF5EE0FF), mid: const Color(0xFFFFB020), hot: const Color(0xFFFF5A5F),
          onAccent: const Color(0xFF120A2A), ok: const Color(0xFF3DDC97), dot: const Color(0xFF4A4B57),
          font: f.$1, numFont: f.$2, bar: bar,
        );
      case 'home':
        return DeckTheme(
          key: 'home', dark: true, base: const Color(0xFF0A0A0A),
          glowA: const Color(0x1FF5C26B), glowACenter: const Alignment(0.76, -1.0),
          card: const Color(0xFF161616), border: const Color(0xFF222222), radius: 30,
          track: const Color(0xFF2A2A2A), text: const Color(0xFFF5F5F4), muted: const Color(0xFFA3A3A0),
          accent: const Color(0xFFF5C26B), accent2: const Color(0xFF7DD3FC), mid: const Color(0xFFFF8A3D), hot: const Color(0xFFFF4D3D),
          onAccent: const Color(0xFF1A1206), ok: const Color(0xFF4ADE80), dot: const Color(0xFF4A4A48),
          font: f.$1, numFont: f.$2, bar: bar,
        );
      case 'pastel':
        return DeckTheme(
          key: 'pastel', dark: false, base: const Color(0xFFECE8FB),
          bgGradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF2EFFD), Color(0xFFE6E1FA)]),
          card: Colors.white, border: const Color(0xFFEEEBFA), radius: 24,
          shadow: const [BoxShadow(color: Color(0x12503CA0), blurRadius: 6, offset: Offset(0, 2))],
          track: const Color(0xFFE6E2F6), text: const Color(0xFF1E1B3A), muted: const Color(0xFF5F5B84),
          accent: const Color(0xFF6B4EFF), accent2: const Color(0xFFD9459F), mid: const Color(0xFFC26A00), hot: const Color(0xFFD93A40),
          onAccent: Colors.white, ok: const Color(0xFF15803D), dot: const Color(0xFFBDB6E3),
          font: f.$1, numFont: f.$2, bar: bar,
        );
      case 'mini':
        return DeckTheme(
          key: 'mini', dark: false, base: const Color(0xFFF3F4F6),
          card: Colors.white, border: const Color(0xFFE5E7EB), radius: 10,
          track: const Color(0xFFE5E7EB), text: const Color(0xFF111318), muted: const Color(0xFF5F6673),
          accent: const Color(0xFF2F6BFF), accent2: const Color(0xFF111318), mid: const Color(0xFFB45309), hot: const Color(0xFFDC2626),
          onAccent: Colors.white, ok: const Color(0xFF16A34A), dot: const Color(0xFFC4C8CF),
          font: f.$1, numFont: f.$2, bar: bar,
        );
      default:
        return dark('glass',
            card: const Color(0x1CFFFFFF),
            // Sáng ở mép trên, nhạt dần xuống dưới: giả mặt kính; viền mờ để thẻ không thành khung sáng đồng phục.
            cardGradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x1FFFFFFF), Color(0x0AFFFFFF), Color(0x08FFFFFF)],
              stops: [0, 0.4, 1],
            ),
            border: const Color(0x17FFFFFF),
            radius: 16);
    }
  }

  BoxDecoration get cardDecoration => BoxDecoration(
        color: cardGradient == null ? card : null,
        gradient: cardGradient,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border),
        boxShadow: shadow,
      );

  TextStyle ts(
    double size, {
    FontWeight w = FontWeight.w500,
    Color? color,
    double? height,
    double? letter,
    bool tabular = false,
  }) {
    return GoogleFonts.getFont(
      tabular ? numFont : font,
      fontSize: size,
      fontWeight: w,
      color: color ?? text,
      height: height,
      letterSpacing: letter,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
    );
  }

  // Số liệu bình thường dùng màu chữ; chỉ khi có chuyện mới có màu (cam rồi đỏ). Màu nhấn để dành cho thứ đang bật.

  /// Mức dùng: dưới 75% màu chữ, từ 75% cam đổi dần sang đỏ ở 95%.
  Color heat(double pct) => pct < 75 ? text : Color.lerp(mid, hot, clampD((pct - 75) / 20, 0, 1))!;

  /// Màu theo nấc cho ổ đĩa: từ 75% cam, từ 90% đỏ.
  Color level(double pct) => pct >= 90 ? hot : pct >= 75 ? mid : text;

  /// Nhiệt độ: dưới 75°C màu chữ, từ 75°C cam đổi dần sang đỏ ở 90°C.
  Color heatTemp(double celsius) => celsius < 75 ? text : Color.lerp(mid, hot, clampD((celsius - 75) / 15, 0, 1))!;

  Widget background({required Widget child}) {
    return DecoratedBox(
      decoration: BoxDecoration(color: base, gradient: bgGradient),
      child: Stack(
        children: [
          if (glowA != null) Positioned.fill(child: _glow(glowA!, glowACenter, 1.1)),
          if (glowB != null) Positioned.fill(child: _glow(glowB!, const Alignment(0.96, 1.08), 1.3)),
          if (grid) const Positioned.fill(child: CustomPaint(painter: _GridPainter())),
          // Khóa cố định: số lớp nền khác nhau giữa các theme, không có khóa thì đổi theme sẽ dựng lại cả trang (mất trang đang xem).
          Positioned.fill(key: const ValueKey('deck-content'), child: child),
        ],
      ),
    );
  }

  static Widget _glow(Color c, Alignment at, double r) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(center: at, radius: r, colors: [c, c.withValues(alpha: 0)], stops: const [0, 0.7]),
        ),
      );
}

/// Lưới kẻ mảnh 32px của nền HUD.
class _GridPainter extends CustomPainter {
  const _GridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x0A5EE0FF)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 32) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (double y = 0; y < size.height; y += 32) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) => false;
}
