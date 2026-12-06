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
    this.label = '',
    this.target = '',
  });

  final String kind;
  final String label; // tên riêng cho phím (rỗng: tên mặc định)
  final String target; // phím "thư mục phím": tên trang con cần mở
  final int x, y, w, h;

  factory WidgetSpec.fromJson(Map<String, dynamic> j) => WidgetSpec(
        kind: _s(j['kind']),
        x: clampI(_i(j['x'], 0), 0, 48),
        y: clampI(_i(j['y'], 0), 0, 48),
        w: clampI(_i(j['w'], 1), 1, 48),
        h: clampI(_i(j['h'], 1), 1, 48),
        label: _s(j['label']),
        target: _s(j['target']),
      );
}

class PageSpec {
  const PageSpec({
    required this.name,
    required this.cols,
    required this.rows,
    required this.widgets,
    this.index = 0,
    this.hidden = false,
  });

  final String name;
  final int cols, rows;
  final int index; // số thứ tự trong layout.json: phím gửi "trang/ô" theo số này
  final bool hidden; // trang con: không vuốt tới, chỉ mở bằng phím "thư mục phím"
  final List<(int, WidgetSpec)> widgets; // (số thứ tự trong layout.json, widget)

  factory PageSpec.fromJson(Map<String, dynamic> j, [int index = 0]) {
    final list = <(int, WidgetSpec)>[];
    final raw = j['widgets'];
    if (raw is List) {
      for (var i = 0; i < raw.length; i++) {
        if (raw[i] case Map<String, dynamic> e) list.add((i, WidgetSpec.fromJson(e)));
      }
    }
    final name = _s(j['name']);
    return PageSpec(
      name: name.isEmpty ? 'Trang' : name,
      cols: clampI(_i(j['cols'], 12), 1, 48),
      rows: clampI(_i(j['rows'], 6), 1, 48),
      widgets: list,
      index: index,
      hidden: j['hidden'] == true,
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
      for (var i = 0; i < raw.length; i++) {
        if (raw[i] case Map<String, dynamic> e) list.add(PageSpec.fromJson(e, i));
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
  const QueueInfo({this.linked = false, this.current, this.next = const [], this.error = ''});

  final bool linked;
  final QueueItem? current;
  final List<QueueItem> next;
  /// Agent chưa lấy được danh sách (ví dụ Spotify tạm chặn vì hỏi quá nhiều); rỗng là bình thường.
  final String error;

  factory QueueInfo.fromJson(Map<String, dynamic> j) => QueueInfo(
        linked: true,
        error: j['error'] is String ? j['error'] as String : '',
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

// ---------------------------------------------------------------- Discord

class DcMember {
  const DcMember(this.id, this.name, this.mute, this.deaf, this.speaking, this.avatar);
  final String id, name, avatar; // avatar: link ảnh, rỗng = không có
  final bool mute, deaf, speaking;
}

class DcChannel {
  const DcChannel(this.id, this.name, this.people);
  final String id, name;
  final List<(String name, String avatar)> people;
}

class DcNote {
  const DcNote(this.guildId, this.channel, this.author, this.text, this.ts, this.icon);
  final String guildId, channel, author, text, icon; // guildId rỗng: tin nhắn riêng
  final int ts; // giây Unix
}

/// Trạng thái Discord trên máy tính. status: off | need_setup | no_discord | connecting | authorizing | ready | error.
class DiscordInfo {
  const DiscordInfo({
    this.status = 'off',
    this.error = '',
    this.mute = false,
    this.deaf = false,
    this.voiceId,
    this.voiceName = '',
    this.voiceGuild = '',
    this.since = 0,
    this.members = const [],
    this.guilds = const [],
    this.guildId,
    this.channels = const [],
    this.notes = const [],
  });

  final String status, error, voiceName, voiceGuild;
  final bool mute, deaf;
  final String? voiceId, guildId; // voiceId null: không ở kênh thoại nào
  final int since;
  final List<DcMember> members;
  final List<(String id, String name, String icon)> guilds;
  final List<DcChannel> channels;
  final List<DcNote> notes;

  String guildName(String id) => guilds.firstWhere((g) => g.$1 == id, orElse: () => (id, '', '')).$2;

  factory DiscordInfo.fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> maps(dynamic v) => [if (v is List) for (final e in v) if (e is Map<String, dynamic>) e];
    final mic = j['mic'] is Map ? j['mic'] as Map : const {};
    final voice = j['voice'] is Map<String, dynamic> ? j['voice'] as Map<String, dynamic> : null;
    return DiscordInfo(
      status: _s(j['status']),
      error: _s(j['error']),
      mute: mic['mute'] == true,
      deaf: mic['deaf'] == true,
      voiceId: voice == null ? null : _s(voice['id']),
      voiceName: _s(voice?['name']),
      voiceGuild: _s(voice?['guild']),
      since: _i(voice?['since'], 0),
      members: [
        for (final m in maps(voice?['members']))
          DcMember(_s(m['id']), _s(m['name']), m['mute'] == true, m['deaf'] == true, m['speaking'] == true,
              _s(m['avatar'])),
      ],
      guilds: [for (final g in maps(j['guilds'])) (_s(g['id']), _s(g['name']), _s(g['icon']))],
      guildId: j['guildId'] is String ? j['guildId'] as String : null,
      channels: [
        for (final c in maps(j['channels']))
          DcChannel(_s(c['id']), _s(c['name']), [for (final p in maps(c['people'])) (_s(p['name']), _s(p['avatar']))]),
      ],
      notes: [
        for (final n in maps(j['notes'])) DcNote(_s(n['guildId']), _s(n['channel']), _s(n['author']), _s(n['text']), _i(n['ts'], 0),
            _s(n['icon'])),
      ],
    );
  }
}
// ---------------------------------------------------------------- OBS

class ObsInfo {
  const ObsInfo({
    this.status = 'off',
    this.scene = '',
    this.rec = false,
    this.recPaused = false,
    this.recMs = 0,
    this.live = false,
    this.liveMs = 0,
    this.vcam = false,
    this.replay,
    this.muted = const {},
    this.sources = const {},
  });

  final String status; // off | disabled | auth | ready
  final String scene; // cảnh đang phát
  final bool rec, recPaused, live, vcam;
  final int recMs, liveMs; // đã ghi / đã phát bao lâu, lúc agent gửi tin
  final bool? replay; // null: chưa bật Replay Buffer trong cài đặt OBS
  final Map<String, bool> muted; // nguồn âm thanh -> đang tắt tiếng
  final Map<String, bool> sources; // nguồn trong cảnh đang phát -> đang hiện

  factory ObsInfo.fromJson(Map<String, dynamic> j) {
    Map<String, bool> pairs(dynamic v, String key) => {
          if (v is List)
            for (final e in v)
              if (e is Map) _s(e['name']): e[key] == true,
        };
    return ObsInfo(
      status: _s(j['status']),
      scene: _s(j['scene']),
      rec: j['rec'] == true,
      recPaused: j['recPaused'] == true,
      recMs: _i(j['recMs'], 0),
      live: j['live'] == true,
      liveMs: _i(j['liveMs'], 0),
      vcam: j['vcam'] == true,
      replay: j['replay'] is bool ? j['replay'] as bool : null,
      muted: pairs(j['audio'], 'muted'),
      sources: pairs(j['sources'], 'on'),
    );
  }
}
