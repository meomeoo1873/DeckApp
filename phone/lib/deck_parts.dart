// Thành phần dùng chung: thẻ, số lớn, thanh, vòng đo, đồ thị, thanh kéo.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';
import 'util.dart';

// ================================================================ Thành phần chung

class DeckCard extends StatelessWidget {
  const DeckCard({
    super.key,
    required this.t,
    required this.child,
    this.padding = const EdgeInsets.all(12),
  });

  final DeckTheme t;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final box = Container(padding: padding, decoration: t.cardDecoration, child: child);
    if (t.key != 'hud') return box;
    return CustomPaint(foregroundPainter: HudCorners(t.accent), child: box);
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, required this.t});

  final String text;
  final DeckTheme t;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: t.ts(12, w: FontWeight.w600, color: t.muted),
    );
  }
}

/// Số lớn kèm đơn vị, tự co lại cho vừa khung.
class BigValue extends StatelessWidget {
  const BigValue({
    super.key,
    required this.t,
    required this.value,
    required this.unit,
    required this.color,
  });

  final DeckTheme t;
  final String value, unit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            value,
            style: t.ts(56,
                w: FontWeight.w700, color: color, tabular: true, height: 1),
          ),
          const SizedBox(width: 2),
          Text(unit, style: t.ts(22, color: t.muted)),
        ],
      ),
    );
  }
}

/// Thanh tiến độ 0..100.
class BarMeter extends StatelessWidget {
  const BarMeter({
    super.key,
    required this.t,
    required this.value,
    required this.color,
    this.height = 8,
  });

  final DeckTheme t;
  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: Stack(
        children: [
          Container(height: height, color: t.track),
          FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: clampD(value / 100, 0, 1),
            child: Container(height: height, color: color),
          ),
        ],
      ),
    );
  }
}

/// Thanh mức dùng theo kiểu chọn trong Studio: thanh trơn, khối pin hoặc vạch chia.
/// Kiểu vòng/cung chỉ dùng ở RAM và ổ đĩa (qua Gauge); ở đây chúng hiện thành thanh trơn.
class LevelBar extends StatelessWidget {
  const LevelBar({super.key, required this.t, required this.value, required this.color, this.height = 8});

  final DeckTheme t;
  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (t.bar != 'battery' && t.bar != 'ticks') return BarMeter(t: t, value: value, color: color, height: height);
    final battery = t.bar == 'battery';
    final n = battery ? 10 : 24;
    final on = (clampD(value, 0, 100) / 100 * n).round();
    return SizedBox(
      height: battery ? height + 3 : height + 5,
      child: Row(
        // Khối không có nội dung: không kéo giãn theo chiều cao thì Flutter co chúng còn cao 0 (vô hình)
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < n; i++) ...[
            if (i > 0) SizedBox(width: battery ? 3 : 2),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: i < on ? color : t.track,
                  borderRadius: BorderRadius.circular(battery ? 2 : 1),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Dải chạy "đang thử kết nối", cùng kiểu với thanh chọn trong Studio: vạch/pin thì một nhóm vạch sáng chạy qua,
/// còn lại một đoạn sáng trượt trên thanh trơn. Máy tắt hiệu ứng chuyển động thì đứng yên.
class BusyBar extends StatefulWidget {
  const BusyBar({super.key, required this.t, this.width = 200});

  final DeckTheme t;
  final double width;

  @override
  State<BusyBar> createState() => _BusyBarState();
}

class _BusyBarState extends State<BusyBar> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final still = MediaQuery.disableAnimationsOf(context);
    if (still) {
      _a.stop();
    } else if (!_a.isAnimating) {
      _a.repeat();
    }
    final segmented = t.bar == 'battery' || t.bar == 'ticks';
    return SizedBox(
      width: widget.width,
      height: segmented ? 10 : 6,
      child: AnimatedBuilder(
        animation: _a,
        builder: (context, _) {
          final p = still ? 0.3 : _a.value;
          if (segmented) {
            final n = t.bar == 'battery' ? 10 : 24, lit = t.bar == 'battery' ? 3 : 5;
            final head = (p * n).floor();
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < n; i++) ...[
                  if (i > 0) SizedBox(width: t.bar == 'battery' ? 3 : 2),
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: (head - i) % n < lit ? t.text : t.track, // nhóm vạch sáng kết thúc ở head, quay vòng
                        borderRadius: BorderRadius.circular(t.bar == 'battery' ? 2 : 1),
                      ),
                    ),
                  ),
                ],
              ],
            );
          }
          return ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: CustomPaint(painter: _SlidePainter(p, t.text, t.track)),
          );
        },
      ),
    );
  }
}

class _SlidePainter extends CustomPainter {
  const _SlidePainter(this.p, this.color, this.track);

  final double p;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = track);
    final seg = size.width * 0.3;
    final x = -seg + p * (size.width + seg);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, 0, seg, size.height), Radius.circular(size.height / 2)),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _SlidePainter o) => o.p != p || o.color != color;
}

/// Vòng tròn hoặc cung 3/4 với chữ ở giữa, tự vừa ô vuông lớn nhất có thể.
class Gauge extends StatelessWidget {
  const Gauge({super.key, required this.t, required this.value, required this.color, required this.child});

  final DeckTheme t;
  final double value;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(
        painter: GaugePainter(value: value, color: color, track: t.track, arc: t.bar == 'arc'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: child)),
        ),
      ),
    );
  }
}

/// Đồ thị đường nhỏ. maxY = null thì tự co theo giá trị lớn nhất.
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.data,
    required this.color,
    this.maxY,
  });

  final List<double> data;
  final Color color;
  final double? maxY;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SparkPainter(List<double>.of(data), color, maxY),
      size: Size.infinite,
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.data, this.color, this.maxY);

  final List<double> data;
  final Color color;
  final double? maxY;

  @override
  void paint(Canvas canvas, Size size) {
    if (data.length < 2 || size.width <= 0 || size.height <= 0) return;

    var top = maxY ?? 1.0;
    if (maxY == null) {
      for (final v in data) {
        top = math.max(top, v);
      }
    }
    if (top <= 0) top = 1;

    final n = data.length;
    final line = Path();
    for (var i = 0; i < n; i++) {
      final x = i / (n - 1) * size.width;
      final y = size.height - clampD(data[i] / top, 0, 1) * (size.height - 4) - 2;
      if (i == 0) {
        line.moveTo(x, y);
      } else {
        line.lineTo(x, y);
      }
    }

    final fill = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      fill,
      Paint()
        ..style = PaintingStyle.fill
        ..color = color.withValues(alpha: 0.16),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _SparkPainter oldDelegate) => true;
}

// ================================================================ Thanh kéo

/// Thanh kéo mảnh (tua bài, âm lượng). Trong lúc kéo giữ vị trí ngón tay,
/// không nhảy theo số liệu máy tính gửi về mỗi giây; thả tay mới gửi lệnh.
class DragBar extends StatefulWidget {
  const DragBar({
    super.key,
    required this.t,
    required this.value,
    required this.max,
    required this.color,
    required this.label,
    this.onCommit,
  });

  final DeckTheme t;
  final double value, max;
  final Color color;
  final String label;
  final void Function(double value)? onCommit; // null: chỉ hiển thị, không kéo được

  @override
  State<DragBar> createState() => _DragBarState();
}

class _DragBarState extends State<DragBar> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final max = widget.max > 0 ? widget.max : 1.0;
    final v = (_drag ?? widget.value).clamp(0.0, max);
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: 5,
        activeTrackColor: widget.color,
        inactiveTrackColor: t.track,
        thumbColor: widget.color,
        overlayColor: widget.color.withValues(alpha: 0.15),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
        disabledActiveTrackColor: widget.color,
        disabledInactiveTrackColor: t.track,
        disabledThumbColor: Colors.transparent,
      ),
      child: Slider(
        value: v,
        max: max,
        semanticFormatterCallback: (x) => '${widget.label} ${(x / max * 100).round()}%',
        onChanged: widget.onCommit == null ? null : (x) => setState(() => _drag = x),
        onChangeEnd: widget.onCommit == null
            ? null
            : (x) {
                widget.onCommit!(x);
                setState(() => _drag = null);
              },
      ),
    );
  }
}

/// Hai góc nhấn của thẻ HUD (trên trái, dưới phải).
class HudCorners extends CustomPainter {
  const HudCorners(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    const l = 12.0;
    canvas.drawPath(Path()..moveTo(0, l)..lineTo(0, 0)..lineTo(l, 0), p);
    canvas.drawPath(
        Path()
          ..moveTo(size.width - l, size.height)
          ..lineTo(size.width, size.height)
          ..lineTo(size.width, size.height - l),
        p);
  }

  @override
  bool shouldRepaint(covariant HudCorners oldDelegate) => oldDelegate.color != color;
}

/// Vòng tròn (ring) hoặc cung 3/4 (arc) cho mức dùng 0..100.
class GaugePainter extends CustomPainter {
  const GaugePainter({required this.value, required this.color, required this.track, required this.arc});

  final double value;
  final Color color, track;
  final bool arc;

  @override
  void paint(Canvas canvas, Size size) {
    final d = math.min(size.width, size.height);
    final stroke = d * 0.1;
    final rect = Rect.fromCenter(center: size.center(Offset.zero), width: d - stroke, height: d - stroke);
    final start = arc ? math.pi * 0.75 : -math.pi / 2;
    final sweep = arc ? math.pi * 1.5 : math.pi * 2;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, start, sweep, false, p..color = track);
    final v = clampD(value / 100, 0, 1);
    if (v > 0) canvas.drawArc(rect, start, sweep * v, false, p..color = color);
  }

  @override
  bool shouldRepaint(covariant GaugePainter o) => o.value != value || o.color != color || o.track != track || o.arc != arc;
}
