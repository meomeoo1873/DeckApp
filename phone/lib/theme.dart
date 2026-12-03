import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'util.dart';

/// Hai theme: Glass (tối, kính mờ) và Cozy (sáng, ấm).
/// Glass KHÔNG dùng BackdropFilter (làm giật máy); chỉ giả kính bằng nền trong suốt và viền sáng.
class DeckTheme {
  const DeckTheme({
    required this.key,
    required this.name,
    required this.dark,
    required this.bgColors,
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
  });

  final String key, name;
  final bool dark;
  final List<Color> bgColors;
  final Color card, border, track, text, muted, accent, accent2, mid, hot, onAccent;

  /// ok: chấm "đã kết nối"; dot: chấm trang chưa chọn.
  final Color ok, dot;
  final double radius;

  static const glass = DeckTheme(
    key: 'glass',
    name: 'Glass',
    dark: true,
    bgColors: [Color(0xFF241C5E), Color(0xFF0C1228), Color(0xFF0B4A66)],
    card: Color(0x14FFFFFF),
    border: Color(0x29FFFFFF),
    track: Color(0x24FFFFFF),
    text: Color(0xFFF2F5FF),
    muted: Color(0xFFAAB5D3),
    accent: Color(0xFF5EE0FF),
    accent2: Color(0xFFB08CFF),
    mid: Color(0xFFFFB020),
    hot: Color(0xFFFF5A3C),
    onAccent: Color(0xFF07101A),
    ok: Color(0xFF3DDC97),
    dot: Color(0x61FFFFFF),
    radius: 16,
  );

  static const cozy = DeckTheme(
    key: 'cozy',
    name: 'Cozy',
    dark: false,
    bgColors: [Color(0xFFF1EADC), Color(0xFFEBE1CC)],
    card: Color(0xFFFBF7EF),
    border: Color(0xFFDCCDB3),
    track: Color(0xFFE6DCC8),
    text: Color(0xFF2B2116),
    muted: Color(0xFF6A5A46),
    accent: Color(0xFF1F7A6D),
    accent2: Color(0xFFC0662A),
    mid: Color(0xFFB86E00),
    hot: Color(0xFFC42E1A),
    onAccent: Color(0xFFFFFFFF),
    ok: Color(0xFF1F7A4D),
    dot: Color(0xFFB3A284),
    radius: 14,
  );

  static const all = <DeckTheme>[glass, cozy];

  static DeckTheme byKey(String k) {
    for (final t in all) {
      if (t.key == k) return t;
    }
    return glass;
  }

  DeckTheme get next {
    final i = all.indexWhere((t) => t.key == key);
    return all[(i + 1) % all.length];
  }

  TextStyle ts(
    double size, {
    FontWeight w = FontWeight.w500,
    Color? color,
    double? height,
    double? letter,
    bool tabular = false,
  }) {
    return GoogleFonts.spaceGrotesk(
      fontSize: size,
      fontWeight: w,
      color: color ?? text,
      height: height,
      letterSpacing: letter,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
    );
  }

  /// Màu đổi dần từ accent sang cam rồi đỏ khi mức dùng tăng (60% trở lên).
  Color heat(double pct) {
    final f = clampD((pct - 60) / 35, 0, 1);
    if (f < 0.5) return Color.lerp(accent, mid, f * 2)!;
    return Color.lerp(mid, hot, (f - 0.5) * 2)!;
  }

  /// Màu theo nhiệt độ: từ 55°C bắt đầu ngả cam, 85°C là đỏ hẳn (giống mockup).
  Color heatTemp(double celsius) => heat(60 + (celsius - 55) * 35 / 30);

  Widget background({required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: bgColors,
        ),
      ),
      child: child,
    );
  }
}
