import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;

import 'connection.dart';
import 'discord_widgets.dart';
import 'key_widgets.dart';
import 'models.dart';
import 'theme.dart';
import 'util.dart';

const _weekdays = [
  'Thứ Hai',
  'Thứ Ba',
  'Thứ Tư',
  'Thứ Năm',
  'Thứ Sáu',
  'Thứ Bảy',
  'Chủ Nhật',
];

/// Chọn widget theo "kind" trong layout.json. Thêm widget mới = thêm một case ở đây.
Widget buildDeckWidget(String kind, Connection c, DeckTheme t,
    {String label = '', String where = '', String target = ''}) {
  if (kind.startsWith('key.') || kind.startsWith('obs.')) {
    return KeyWidget(t: t, conn: c, kind: kind, label: label, where: where, target: target);
  }
  switch (kind) {
    case 'clock':
      return ClockWidget(t: t);
    case 'cpu':
      return CpuWidget(
          t: t, load: c.stats.cpu, history: c.cpuHistory, temp: c.stats.cpuTemp);
    case 'gpu':
      return CpuWidget(
        t: t,
        label: 'GPU',
        load: c.stats.gpuLoad,
        history: c.gpuHistory,
        temp: c.stats.gpuTemp,
      );
    case 'lyrics':
      return LyricsWidget(t: t, conn: c);
    case 'playlist':
      return QueueWidget(
        t: t,
        queue: c.queue,
        // Gửi tên bài, không gửi số thứ tự: agent tìm lại trong hàng chờ mới nhất nên không nhảy nhầm bài.
        onPick: (title) => c.sendAction('spotify.skip', title),
      );
    case 'temps':
      return TempsWidget(t: t, cpu: c.stats.cpuTemp, gpu: c.stats.gpuTemp);
    case 'ram':
      return RamWidget(t: t, stats: c.stats);
    case 'disks':
      return DisksWidget(t: t, disks: c.stats.disks);
    case 'net':
      return NetWidget(
        t: t,
        down: c.stats.netDown,
        up: c.stats.netUp,
        history: c.netHistory,
      );
    case 'media':
      return MediaWidget(
          t: t, media: c.media, art: c.currentArt, onAction: c.sendAction);
    case 'nowplaying':
      return NowPlayingWidget(t: t, conn: c);
    case 'discord.voice':
      return DiscordVoiceWidget(t: t, conn: c);
    case 'discord.servers':
      return DiscordServersWidget(t: t, conn: c);
    case 'discord.notes':
      return DiscordNotesWidget(t: t, conn: c);
    default:
      return DeckCard(
        t: t,
        child: Center(
          child: Text(
            'Widget "$kind" chưa được hỗ trợ',
            textAlign: TextAlign.center,
            style: t.ts(12, color: t.muted),
          ),
        ),
      );
  }
}

// ================================================================ Lưới

/// Vẽ một trang theo lưới cols x rows; mỗi widget nằm ở ô (x, y) cỡ w x h.
class PageGrid extends StatelessWidget {
  const PageGrid({
    super.key,
    required this.page,
    required this.conn,
    required this.t,
  });

  final PageSpec page;
  final Connection conn;
  final DeckTheme t;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        const gap = 8.0;
        final cw = math.max(0.0, (c.maxWidth - gap * (page.cols - 1)) / page.cols);
        final ch = math.max(0.0, (c.maxHeight - gap * (page.rows - 1)) / page.rows);
        return Stack(
          children: [
            for (final (i, w) in page.widgets)
              Positioned(
                left: w.x * (cw + gap),
                top: w.y * (ch + gap),
                width: w.w * cw + (w.w - 1) * gap,
                height: w.h * ch + (w.h - 1) * gap,
                child: buildDeckWidget(w.kind, conn, t, label: w.label, where: '${page.index}/$i', target: w.target),
              ),
          ],
        );
      },
    );
  }
}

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
          Text(unit, style: t.ts(22, color: color)),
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

// ================================================================ Widget: đồng hồ

class ClockWidget extends StatefulWidget {
  const ClockWidget({super.key, required this.t});

  final DeckTheme t;

  @override
  State<ClockWidget> createState() => _ClockWidgetState();
}

class _ClockWidgetState extends State<ClockWidget> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return DeckCard(
      t: t,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                '${two(_now.hour)}:${two(_now.minute)}',
                style: t.ts(54, w: FontWeight.w700, tabular: true, height: 1.1),
              ),
            ),
          ),
          Text(
            '${_weekdays[_now.weekday - 1]}, ${two(_now.day)}/${two(_now.month)}',
            style: t.ts(13, color: t.muted),
          ),
        ],
      ),
    );
  }
}

// ================================================================ Widget: CPU

/// Ô tải CPU hoặc GPU: số % lớn, nhiệt độ ở góc trên, đồ thị bên dưới.
class CpuWidget extends StatelessWidget {
  const CpuWidget({
    super.key,
    required this.t,
    required this.load,
    required this.history,
    this.temp,
    this.label = 'CPU',
  });

  final DeckTheme t;
  final double? load; // null: máy tính không đọc được (vd. không có GPU)
  final List<double> history;
  final double? temp;
  final String label;

  @override
  Widget build(BuildContext context) {
    final l = load ?? 0;
    final color = load == null ? t.muted : t.heat(l);
    final tempText = temp == null ? '' : ', ${temp!.round()} độ C';
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: load == null
          ? '$label: không đọc được'
          : '$label ${l.round()} phần trăm$tempText',
      child: DeckCard(
        t: t,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: SectionLabel(label, t: t)),
                if (temp != null)
                  Text(
                    '${temp!.round()}°C',
                    style: t.ts(13,
                        w: FontWeight.w700,
                        color: t.heatTemp(temp!),
                        tabular: true),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Expanded(
              flex: 3,
              child: Align(
                alignment: Alignment.centerLeft,
                child: BigValue(
                    t: t,
                    value: load == null ? '--' : l.round().toString(),
                    unit: '%',
                    color: color),
              ),
            ),
            LevelBar(t: t, value: l, color: color, height: 6),
            const SizedBox(height: 6),
            Expanded(
              flex: 2,
              child: Sparkline(data: history, color: color, maxY: 100),
            ),
          ],
        ),
      ),
    );
  }
}

// ================================================================ Widget: Danh sách bài

/// Bài đang phát và các bài sắp phát trong hàng chờ Spotify.
class QueueWidget extends StatelessWidget {
  const QueueWidget({
    super.key,
    required this.t,
    required this.queue,
    required this.onPick,
  });

  final DeckTheme t;
  final QueueInfo queue;
  final void Function(String title) onPick; // phát bài này trong hàng chờ

  Widget _row(QueueItem q, {required bool now, required int n}) {
    final row = Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: now ? t.accent.withValues(alpha: 0.12) : null,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 26,
            child: now
                ? Icon(Icons.graphic_eq_rounded, size: 18, color: t.accent, semanticLabel: 'Đang phát')
                : Text('$n', style: t.ts(13, color: t.muted, tabular: true)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(q.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.ts(14, w: FontWeight.w600, color: now ? t.accent : t.text)),
                Text(q.artist,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: t.ts(12, color: t.muted)),
              ],
            ),
          ),
          if (q.dur > 0) Text(mmss(q.dur), style: t.ts(12, color: t.muted, tabular: true)),
        ],
      ),
    );
    if (now) return row;
    return Semantics(
      button: true,
      label: 'Phát ${q.title}',
      excludeSemantics: true,
      child: InkWell(borderRadius: BorderRadius.circular(10), onTap: () => onPick(q.title), child: row),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (!queue.linked) {
      body = Center(
        child: Text('Liên kết Spotify trong Studio\n(Kết nối thiết bị › Spotify) để xem danh sách bài',
            textAlign: TextAlign.center, style: t.ts(14, color: t.muted, height: 1.4)),
      );
    } else if (queue.current == null && queue.next.isEmpty) {
      body = Center(child: Text('Spotify chưa phát bài nào', style: t.ts(14, color: t.muted)));
    } else {
      body = ListView(
        padding: EdgeInsets.zero,
        children: [
          if (queue.current case final c?) _row(c, now: true, n: 0),
          for (var i = 0; i < queue.next.length; i++) _row(queue.next[i], now: false, n: i + 1),
        ],
      );
    }
    return DeckCard(
      t: t,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel('Danh sách phát · Spotify', t: t),
          const SizedBox(height: 6),
          Expanded(child: body),
        ],
      ),
    );
  }
}

// ================================================================ Widget: Lời bài hát

/// Lời chạy theo nhạc: dòng đang hát to và màu nhấn, dòng đã qua mờ đi.
/// Tự vẽ lại 4 lần mỗi giây và tính vị trí giữa hai lần máy tính gửi tiến độ, nên đổi dòng đúng lúc.
/// Bấm một dòng để tua tới đó.
class LyricsWidget extends StatefulWidget {
  const LyricsWidget({super.key, required this.t, required this.conn});

  final DeckTheme t;
  final Connection conn;

  @override
  State<LyricsWidget> createState() => _LyricsWidgetState();
}

class _LyricsWidgetState extends State<LyricsWidget> {
  late final Timer _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
    if (widget.conn.media.playing && widget.conn.lyrics.status == 'synced') setState(() {});
  });

  @override
  void initState() {
    super.initState();
    _tick; // khởi động
  }

  @override
  void dispose() {
    _tick.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Widget _message(String text) => Center(
        child: Text(text,
            textAlign: TextAlign.center, style: widget.t.ts(14, color: widget.t.muted, height: 1.4)),
      );

  // Mỗi dòng một khóa để cuộn tới đúng dòng đang hát (dòng dài cao hơn dòng ngắn).
  final ScrollController _scroll = ScrollController();
  List<GlobalKey> _keys = const [];
  List<String>? _keysFor;
  int _shown = -2;

  Widget _synced(LyricsInfo l) {
    final t = widget.t;
    final cur = l.indexAt(widget.conn.livePos);
    if (!identical(l.lines, _keysFor)) {
      _keysFor = l.lines;
      _keys = List.generate(l.lines.length, (_) => GlobalKey());
      _shown = -2;
    }
    if (cur != _shown) {
      _shown = cur;
      // Cuộn sau khi vẽ xong: dòng đang hát nằm khoảng 1/4 từ trên xuống, vẫn thấy dòng vừa qua.
      // Chỉ cuộn khung lời của chính ô này. Không dùng Scrollable.ensureVisible: hàm đó cuộn cả
      // khung vuốt đổi trang bọc ngoài, làm cả trang trượt ngang.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ro = _keys.isEmpty ? null : _keys[math.max(0, cur)].currentContext?.findRenderObject();
        if (ro == null || !ro.attached || !_scroll.hasClients) return;
        final p = _scroll.position;
        final target = RenderAbstractViewport.of(ro).getOffsetToReveal(ro, 0.25).offset;
        _scroll.animateTo(target.clamp(p.minScrollExtent, p.maxScrollExtent),
            duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
      });
    }
    return SingleChildScrollView(
      controller: _scroll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < l.lines.length; i++)
            InkWell(
              key: _keys[i],
              borderRadius: BorderRadius.circular(8),
              onTap: () => widget.conn.sendAction('media.seek', l.times[i]),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44, minWidth: double.infinity),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 200),
                    style: t.ts(
                      i == cur ? 19 : 15,
                      w: i == cur ? FontWeight.w700 : FontWeight.w500,
                      color: i == cur ? t.accent : (i < cur ? t.muted : t.text),
                      height: 1.2,
                    ),
                    child: Text(l.lines[i].isEmpty ? '♪' : l.lines[i]),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final l = widget.conn.lyrics;
    final Widget body = switch (l.status) {
      'synced' when l.lines.isNotEmpty => _synced(l),
      'plain' => SingleChildScrollView(
          child: Text(l.plain, style: t.ts(14, height: 1.6)),
        ),
      'loading' => _message('Đang tìm lời bài hát…'),
      'instrumental' => _message('Bài này không có lời'),
      'error' => _message('Không tải được lời bài hát (máy tính mất mạng?)'),
      _ => _message(widget.conn.media.available ? 'Không tìm thấy lời cho bài này' : 'Chưa có nhạc đang phát'),
    };
    return DeckCard(
      t: t,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel(
              l.status == 'plain' ? 'Lời bài hát · không chạy theo nhạc' : 'Lời bài hát · bấm dòng để tua',
              t: t),
          const SizedBox(height: 6),
          Expanded(child: body),
        ],
      ),
    );
  }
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

// ================================================================ Widget: Nhiệt độ

/// Nhiệt độ CPU và GPU cạnh nhau, màu đổi dần sang cam/đỏ khi nóng.
class TempsWidget extends StatelessWidget {
  const TempsWidget({super.key, required this.t, this.cpu, this.gpu});

  final DeckTheme t;
  final double? cpu, gpu;

  Widget _one(String name, double? v) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(name, style: t.ts(13, color: t.muted)),
          // Ô thấp thì số tự thu nhỏ theo cả chiều cao.
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                v == null ? '--' : '${v.round()}°',
                style: t.ts(40,
                    w: FontWeight.w700,
                    color: v == null ? t.muted : t.heatTemp(v),
                    tabular: true),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    String say(String n, double? v) => v == null ? '$n không đọc được' : '$n ${v.round()} độ C';
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: 'Nhiệt độ: ${say('CPU', cpu)}, ${say('GPU', gpu)}',
      child: DeckCard(
        t: t,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionLabel('Nhiệt độ', t: t),
            Expanded(
              child: Row(children: [_one('CPU', cpu), _one('GPU', gpu)]),
            ),
            if (cpu == null)
              Text(
                'CPU: xem cách bật trong Studio',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.ts(11, color: t.muted),
              ),
          ],
        ),
      ),
    );
  }
}

// ================================================================ Widget: RAM

class RamWidget extends StatelessWidget {
  const RamWidget({super.key, required this.t, required this.stats});

  final DeckTheme t;
  final Stats stats;

  @override
  Widget build(BuildContext context) {
    final pct = stats.ramPct;
    final color = t.heat(pct);
    final used = stats.ramUsedGb.toStringAsFixed(1);
    final total = stats.ramTotalGb.toStringAsFixed(0);
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: 'RAM ${pct.round()} phần trăm, $used trên $total gigabyte',
      child: DeckCard(
        t: t,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SectionLabel('RAM', t: t),
                Text(
                  '$used / $total GB',
                  style: t.ts(12, w: FontWeight.w600, tabular: true),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (t.roundBar)
              Expanded(
                child: Center(
                  child: Gauge(
                    t: t,
                    value: pct,
                    color: color,
                    child: Text('${pct.round()}%', style: t.ts(40, w: FontWeight.w700, color: color, tabular: true)),
                  ),
                ),
              )
            else ...[
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: BigValue(
                      t: t, value: pct.round().toString(), unit: '%', color: color),
                ),
              ),
              LevelBar(t: t, value: pct, color: color),
            ],
          ],
        ),
      ),
    );
  }
}

// ================================================================ Widget: ổ đĩa

class DisksWidget extends StatelessWidget {
  const DisksWidget({super.key, required this.t, required this.disks});

  final DeckTheme t;
  final List<DiskInfo> disks;

  @override
  Widget build(BuildContext context) {
    return DeckCard(
      t: t,
      padding: const EdgeInsets.all(14),
      child: LayoutBuilder(
        builder: (context, c) {
          // Kiểu vòng/cung: các ổ đứng cạnh nhau, mỗi ổ rộng ít nhất 64px. Ô quá thấp thì về kiểu thanh.
          if (t.roundBar && c.maxHeight >= 100) {
            final shown = disks.take(math.max(1, (c.maxWidth / 64).floor())).toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionLabel('Ổ đĩa', t: t),
                const SizedBox(height: 8),
                if (shown.isEmpty) Text('Chưa có dữ liệu', style: t.ts(12, color: t.muted)),
                Expanded(
                  child: Row(
                    children: [
                      for (final d in shown)
                        Expanded(
                          child: Semantics(
                            container: true,
                            excludeSemantics: true,
                            label: 'Ổ ${d.name} ${d.pct.round()} phần trăm',
                            child: Column(
                              children: [
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 5),
                                    child: Center(child: Gauge(
                                      t: t,
                                      value: d.pct,
                                      color: t.level(d.pct),
                                      child: Text('${d.pct.round()}%', style: t.ts(22, w: FontWeight.w700, tabular: true)),
                                    )),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.ts(12, color: t.muted)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          }
          // Mỗi ổ cao khoảng 38px, phần tiêu đề khoảng 24px; cả hai nở ra theo cỡ chữ người dùng.
          final s = math.max(1.0, MediaQuery.textScalerOf(context).scale(12) / 12);
          final n = math.max(1, ((c.maxHeight - 24 * s) / (38 * s)).floor());
          final shown = disks.take(n).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionLabel('Ổ đĩa', t: t),
              const SizedBox(height: 10),
              if (shown.isEmpty)
                Text('Chưa có dữ liệu', style: t.ts(12, color: t.muted)),
              for (final d in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              d.label.isEmpty ? d.name : '${d.name} ${d.label}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.ts(12, color: t.muted),
                            ),
                          ),
                          Text(
                            '${d.pct.round()}%',
                            style: t.ts(12, w: FontWeight.w600, tabular: true),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      LevelBar(t: t, value: d.pct, color: t.level(d.pct), height: 6),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ================================================================ Widget: mạng

class NetWidget extends StatelessWidget {
  const NetWidget({
    super.key,
    required this.t,
    required this.down,
    required this.up,
    required this.history,
  });

  final DeckTheme t;
  final double down, up;
  final List<double> history;

  Widget _row(String k, double v) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Ô hẹp thì cắt bớt nhãn, giữ nguyên con số.
        Flexible(
          child: Text(k,
              style: t.ts(13, color: t.muted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(width: 6),
        Text(
          '${v.toStringAsFixed(1)} Mbps',
          style: t.ts(13, w: FontWeight.w600, tabular: true),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DeckCard(
      t: t,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel('Mạng', t: t),
          const SizedBox(height: 8),
          _row('Tải xuống', down),
          const SizedBox(height: 4),
          _row('Tải lên', up),
          const SizedBox(height: 6),
          Expanded(child: Sparkline(data: history, color: t.accent2)),
        ],
      ),
    );
  }
}

// ================================================================ Widget: media

class MediaWidget extends StatelessWidget {
  const MediaWidget({
    super.key,
    required this.t,
    required this.media,
    required this.onAction,
    this.art,
  });

  final DeckTheme t;
  final MediaInfo media;
  final Uint8List? art;
  final void Function(String id, [num? value]) onAction;

  Widget _art(double? size) {
    final radius = BorderRadius.circular(t.radius - 4);
    if (art != null) {
      return ClipRRect(
        borderRadius: radius,
        child: SizedBox(
          width: size,
          height: size,
          child: Image.memory(art!, fit: BoxFit.cover, gaplessPlayback: true),
        ),
      );
    }
    // Chưa có ảnh bìa: ô phẳng trung tính, không tranh màu với số liệu.
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(borderRadius: radius, color: t.track),
      child: LayoutBuilder(
        builder: (context, c) => Icon(
          Icons.music_note_rounded,
          size: math.min(c.maxWidth, c.maxHeight) * 0.4,
          color: t.muted,
        ),
      ),
    );
  }

  Widget _controls() {
    final enabled = media.available;
    final repeat = media.repeat;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (media.shuffle != null)
          IconButton(
            tooltip: media.shuffle! ? 'Tắt phát ngẫu nhiên' : 'Phát ngẫu nhiên',
            isSelected: media.shuffle,
            onPressed: enabled ? () => onAction('media.shuffle') : null,
            iconSize: 24,
            color: media.shuffle! ? t.accent : t.muted,
            icon: const Icon(Icons.shuffle_rounded),
          ),
        IconButton(
          tooltip: 'Bài trước',
          onPressed: enabled ? () => onAction('media.prev') : null,
          iconSize: 34,
          color: t.text,
          icon: const Icon(Icons.skip_previous_rounded),
        ),
        const SizedBox(width: 8),
        IconButton.filled(
          tooltip: media.playing ? 'Tạm dừng' : 'Phát',
          onPressed: enabled ? () => onAction('media.playpause') : null,
          iconSize: 36,
          style: IconButton.styleFrom(
            backgroundColor: t.accent,
            foregroundColor: t.onAccent,
            fixedSize: const Size(64, 64),
          ),
          icon: Icon(
            media.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Bài sau',
          onPressed: enabled ? () => onAction('media.next') : null,
          iconSize: 34,
          color: t.text,
          icon: const Icon(Icons.skip_next_rounded),
        ),
        if (repeat != null)
          IconButton(
            tooltip: switch (repeat) {
              'list' => 'Đang lặp danh sách, bấm để lặp một bài',
              'track' => 'Đang lặp một bài, bấm để tắt lặp',
              _ => 'Lặp danh sách',
            },
            isSelected: repeat != 'none',
            onPressed: enabled ? () => onAction('media.repeat') : null,
            iconSize: 24,
            color: repeat == 'none' ? t.muted : t.accent,
            icon: Icon(repeat == 'track'
                ? Icons.repeat_one_rounded
                : Icons.repeat_rounded),
          ),
      ],
    );
  }

  /// Âm lượng của Spotify (chỉ hiện khi đã liên kết Spotify trong Studio).
  Widget _volume() {
    final v = media.volume!;
    return Row(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Icon(
            v == 0
                ? Icons.volume_off_rounded
                : v < 40
                    ? Icons.volume_down_rounded
                    : Icons.volume_up_rounded,
            color: t.muted,
            semanticLabel: 'Âm lượng Spotify',
          ),
        ),
        Expanded(
          child: DragBar(
            t: t,
            value: v.toDouble(),
            max: 100,
            color: t.accent2,
            label: 'Âm lượng Spotify',
            onCommit: (x) => onAction('media.volume', x.round()),
          ),
        ),
        SizedBox(
          width: 32,
          child: Text('$v',
              textAlign: TextAlign.right,
              style: t.ts(12, color: t.muted, tabular: true)),
        ),
      ],
    );
  }

  Widget _progress() {
    return Row(
      children: [
        SizedBox(
          width: 40,
          child: Text(
            mmss(media.pos),
            style: t.ts(12, color: t.muted, tabular: true),
          ),
        ),
        Expanded(
          // Livestream không có độ dài thì không tua được.
          child: DragBar(
            t: t,
            value: media.pos,
            max: media.dur,
            color: t.accent,
            label: 'Tiến độ bài hát',
            onCommit: media.available && media.dur > 0
                ? (x) => onAction('media.seek', x.round())
                : null,
          ),
        ),
        SizedBox(
          width: 40,
          child: Text(
            mmss(media.dur),
            textAlign: TextAlign.right,
            style: t.ts(12, color: t.muted, tabular: true),
          ),
        ),
      ],
    );
  }

  Widget _titleBlock({required double titleSize}) {
    final has = media.available;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionLabel(
          has && media.app.isNotEmpty
              ? 'Đang phát · ${media.app}'
              : 'Đang phát',
          t: t,
        ),
        const SizedBox(height: 6),
        Text(
          has
              ? (media.title.isEmpty ? 'Không rõ tên bài' : media.title)
              : 'Không có nhạc đang phát',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: t.ts(titleSize, w: FontWeight.w700, height: 1.15),
        ),
        const SizedBox(height: 4),
        Text(
          has
              ? (media.artist.isEmpty ? '—' : media.artist)
              : 'Mở Spotify hoặc YouTube trên máy tính',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: t.ts(15, color: t.muted),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DeckCard(
      t: t,
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth > c.maxHeight * 1.3;
          if (wide) {
            final artSize = math.min(c.maxHeight, 240.0);
            return Row(
              children: [
                _art(artSize),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _titleBlock(titleSize: 26),
                      const SizedBox(height: 12),
                      _progress(),
                      Center(child: _controls()),
                      if (media.volume != null) _volume(),
                    ],
                  ),
                ),
              ],
            );
          }
          // Ô cao: ảnh bìa và tên bài cùng một hàng, chiếm hết phần trên; nút điều khiển ở dưới.
          return Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, top) {
                    final artSize = math.min(top.maxHeight, top.maxWidth * 0.45);
                    return Row(
                      children: [
                        _art(artSize),
                        const SizedBox(width: 14),
                        Expanded(child: _titleBlock(titleSize: 20)),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              _progress(),
              FittedBox(child: _controls()),
              if (media.volume != null) _volume(),
            ],
          );
        },
      ),
    );
  }
}
