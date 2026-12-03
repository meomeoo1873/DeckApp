// Widget thông số máy: đồng hồ, CPU/GPU, nhiệt độ, RAM, ổ đĩa, mạng.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';
import 'util.dart';
import 'deck_parts.dart';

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
      final n = DateTime.now();
      // Chỉ hiện giờ:phút: đổi phút mới vẽ lại.
      if (mounted && n.minute != _now.minute) setState(() => _now = n);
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
            dateLabel(_now),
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

/// Số cột để xếp đủ n vòng vào khung rộng w, cao h (đã trừ tiêu đề), chọn cách xếp cho vòng to nhất.
/// Mỗi vòng chừa 10px hai bên và 20px cho tên ổ. Vòng nhỏ hơn 44px thì trả null: dùng kiểu thanh.
int? gaugeColumns(int n, double w, double h) {
  var best = 0.0;
  int? cols;
  for (var rows = 1; rows <= n; rows++) {
    final c = (n / rows).ceil();
    final size = math.min(w / c - 10, h / rows - 20);
    if (size > best) {
      best = size;
      cols = c;
    }
  }
  return best >= 44 ? cols : null;
}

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
          // Kiểu vòng/cung: xếp đủ mọi ổ thành lưới (1 hàng, 2 hàng...), chọn cách xếp cho vòng to nhất.
          // Vòng nhỏ hơn 56px thì về kiểu thanh cho dễ đọc.
          final cols = t.roundBar ? gaugeColumns(disks.length, c.maxWidth, c.maxHeight - 30) : null;
          if (cols != null) {
            Widget gauge(DiskInfo d) => Semantics(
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
                          );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionLabel('Ổ đĩa', t: t),
                const SizedBox(height: 8),
                for (var r = 0; r < disks.length; r += cols)
                  Expanded(
                    child: Row(
                      children: [
                        // Hàng cuối thiếu ổ thì chừa chỗ trống để các vòng giữ cùng cỡ
                        for (var i = r; i < r + cols; i++)
                          i < disks.length ? Expanded(child: gauge(disks[i])) : const Spacer(),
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
