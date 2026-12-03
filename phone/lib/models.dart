import 'util.dart';

int _i(dynamic v, int d) => v is num ? v.toInt() : d;
double _d(dynamic v) => v is num ? v.toDouble() : 0.0;
String _s(dynamic v) => v is String ? v : '';

// ---------------------------------------------------------------- Layout

class WidgetSpec {
  const WidgetSpec({
    required this.kind,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
  });

  final String kind;
  final int x, y, w, h;

  factory WidgetSpec.fromJson(Map<String, dynamic> j) => WidgetSpec(
        kind: _s(j['kind']),
        x: clampI(_i(j['x'], 0), 0, 48),
        y: clampI(_i(j['y'], 0), 0, 48),
        w: clampI(_i(j['w'], 1), 1, 48),
        h: clampI(_i(j['h'], 1), 1, 48),
      );
}

class PageSpec {
  const PageSpec({
    required this.name,
    required this.cols,
    required this.rows,
    required this.widgets,
  });

  final String name;
  final int cols, rows;
  final List<WidgetSpec> widgets;

  factory PageSpec.fromJson(Map<String, dynamic> j) {
    final list = <WidgetSpec>[];
    final raw = j['widgets'];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map<String, dynamic>) {
          list.add(WidgetSpec.fromJson(e));
        }
      }
    }
    final name = _s(j['name']);
    return PageSpec(
      name: name.isEmpty ? 'Trang' : name,
      cols: clampI(_i(j['cols'], 12), 1, 48),
      rows: clampI(_i(j['rows'], 6), 1, 48),
      widgets: list,
    );
  }
}

class LayoutSpec {
  const LayoutSpec(this.pages);

  final List<PageSpec> pages;

  factory LayoutSpec.fromJson(Map<String, dynamic> j) {
    final list = <PageSpec>[];
    final raw = j['pages'];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map<String, dynamic>) {
          list.add(PageSpec.fromJson(e));
        }
      }
    }
    return LayoutSpec(list);
  }
}

// ---------------------------------------------------------------- Dữ liệu

class DiskInfo {
  const DiskInfo({
    required this.name,
    required this.label,
    required this.pct,
    required this.usedGb,
    required this.totalGb,
  });

  final String name, label;
  final double pct, usedGb, totalGb;

  factory DiskInfo.fromJson(Map<String, dynamic> j) => DiskInfo(
        name: _s(j['name']),
        label: _s(j['label']),
        pct: _d(j['pct']),
        usedGb: _d(j['usedGb']),
        totalGb: _d(j['totalGb']),
      );
}

class Stats {
  const Stats({
    this.cpu = 0,
    this.ramUsedGb = 0,
    this.ramTotalGb = 0,
    this.disks = const [],
    this.netDown = 0,
    this.netUp = 0,
    this.cpuTemp,
    this.gpuLoad,
    this.gpuTemp,
  });

  final double cpu, ramUsedGb, ramTotalGb, netDown, netUp;
  final List<DiskInfo> disks;

  /// null = máy tính không đọc được cảm biến này (nhiệt độ CPU cần chạy agent bằng quyền Admin).
  final double? cpuTemp, gpuLoad, gpuTemp;

  double get ramPct => ramTotalGb <= 0 ? 0 : ramUsedGb * 100 / ramTotalGb;

  factory Stats.fromJson(Map<String, dynamic> j) {
    final disks = <DiskInfo>[];
    final raw = j['disks'];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map<String, dynamic>) {
          disks.add(DiskInfo.fromJson(e));
        }
      }
    }
    final gpu = j['gpu'];
    double? opt(dynamic v) => v is num ? v.toDouble() : null;
    return Stats(
      cpuTemp: opt(j['cpuTemp']),
      gpuLoad: gpu is Map ? opt(gpu['load']) : null,
      gpuTemp: gpu is Map ? opt(gpu['temp']) : null,
      cpu: _d(j['cpu']),
      ramUsedGb: _d(j['ramUsedGb']),
      ramTotalGb: _d(j['ramTotalGb']),
      disks: disks,
      netDown: _d(j['netDown']),
      netUp: _d(j['netUp']),
    );
  }
}

class QueueItem {
  const QueueItem(this.title, this.artist, this.dur);

  final String title, artist;
  final double dur;

  static QueueItem? fromJson(dynamic j) =>
      j is Map<String, dynamic> ? QueueItem(_s(j['title']), _s(j['artist']), _d(j['dur'])) : null;
}

/// Hàng chờ của Spotify (chỉ có khi đã liên kết Spotify trong Studio).
class QueueInfo {
  const QueueInfo({this.linked = false, this.current, this.next = const []});

  final bool linked;
  final QueueItem? current;
  final List<QueueItem> next;

  factory QueueInfo.fromJson(Map<String, dynamic> j) => QueueInfo(
        linked: true,
        current: QueueItem.fromJson(j['current']),
        next: [
          for (final e in (j['next'] is List ? j['next'] as List : const [])) ?QueueItem.fromJson(e),
        ],
      );
}

/// Lời bài hát. status: loading | synced | plain | instrumental | none | error.
class LyricsInfo {
  const LyricsInfo({this.status = 'none', this.times = const [], this.lines = const [], this.plain = ''});

  final String status, plain;
  final List<double> times; // giây bắt đầu của từng dòng, đã xếp tăng dần
  final List<String> lines;

  factory LyricsInfo.fromJson(Map<String, dynamic> j) {
    final times = <double>[], lines = <String>[];
    final raw = j['lines'];
    if (raw is List) {
      for (final e in raw) {
        if (e is List && e.length == 2 && e[0] is num) {
          times.add((e[0] as num).toDouble());
          lines.add(_s(e[1]));
        }
      }
    }
    return LyricsInfo(status: _s(j['status']), times: times, lines: lines, plain: _s(j['plain']));
  }

  /// Dòng đang hát tại giây [pos] (-1 khi chưa tới dòng đầu).
  int indexAt(double pos) {
    var i = -1;
    for (var k = 0; k < times.length && times[k] <= pos; k++) {
      i = k;
    }
    return i;
  }
}

class MediaInfo {
  const MediaInfo({
    this.available = false,
    this.title = '',
    this.artist = '',
    this.app = '',
    this.playing = false,
    this.pos = 0,
    this.dur = 0,
    this.shuffle,
    this.repeat,
    this.artKey = '',
    this.volume,
  });

  final bool available, playing;
  final String title, artist, app, artKey;
  final double pos, dur;

  /// null = app nhạc không cho đổi, nên ẩn nút (không để nút chết).
  final bool? shuffle;
  final String? repeat; // "none" | "track" | "list"
  final int? volume; // âm lượng Spotify 0..100; null = chưa liên kết Spotify -> ẩn thanh âm lượng

  factory MediaInfo.fromJson(Map<String, dynamic> j) => MediaInfo(
        available: j['available'] == true,
        title: _s(j['title']),
        artist: _s(j['artist']),
        app: _s(j['app']),
        playing: j['playing'] == true,
        pos: _d(j['pos']),
        dur: _d(j['dur']),
        shuffle: j['shuffle'] is bool ? j['shuffle'] as bool : null,
        repeat: j['repeat'] is String ? j['repeat'] as String : null,
        artKey: _s(j['artKey']),
        volume: j['volume'] is num ? (j['volume'] as num).toInt() : null,
      );
}
