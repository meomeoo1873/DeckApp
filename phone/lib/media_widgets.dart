// Widget nhạc: media đầy đủ, thanh đang phát, danh sách bài, lời bài hát.
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;

import 'connection.dart';
import 'models.dart';
import 'theme.dart';
import 'util.dart';
import 'deck_parts.dart';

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
      body = Center(
        child: Text(queue.error.isNotEmpty ? queue.error : 'Spotify chưa phát bài nào',
            textAlign: TextAlign.center, style: t.ts(14, color: t.muted, height: 1.4)),
      );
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
    final c = widget.conn;
    // Chỉ vẽ lại khi tới dòng mới (4 lần/giây chỉ để bắt đúng lúc đổi dòng).
    if (c.media.playing && c.lyrics.status == 'synced' && c.lyrics.indexAt(c.livePos) != _shown) setState(() {});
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


/// Thanh đang phát gọn: ảnh bìa, tên bài, tiến độ, ba nút.
class NowPlayingWidget extends StatelessWidget {
  const NowPlayingWidget({super.key, required this.t, required this.conn});

  final DeckTheme t;
  final Connection conn;

  @override
  Widget build(BuildContext context) {
    final m = conn.media, art = conn.currentArt, on = m.available;
    final progress = m.dur > 0 ? (conn.livePos / m.dur).clamp(0.0, 1.0) : 0.0;
    return DeckCard(
      t: t,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: art != null
                  ? Image.memory(art, fit: BoxFit.cover, gaplessPlayback: true)
                  : ColoredBox(color: t.track, child: Icon(Icons.music_note_rounded, color: t.muted)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(on ? m.title : 'Không có nhạc đang phát',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: t.ts(15, w: FontWeight.w700)),
                if (on)
                  Text([m.artist, m.app].where((s) => s.isNotEmpty).join(' · '),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: t.ts(12, color: t.muted)),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                      value: progress, minHeight: 3, color: t.accent, backgroundColor: t.track),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Bài trước',
            onPressed: on ? () => conn.sendAction('media.prev') : null,
            color: t.text,
            icon: const Icon(Icons.skip_previous_rounded),
          ),
          IconButton.filled(
            tooltip: m.playing ? 'Tạm dừng' : 'Phát',
            onPressed: on ? () => conn.sendAction('media.playpause') : null,
            style: IconButton.styleFrom(backgroundColor: t.accent, foregroundColor: t.onAccent),
            icon: Icon(m.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
          ),
          IconButton(
            tooltip: 'Bài sau',
            onPressed: on ? () => conn.sendAction('media.next') : null,
            color: t.text,
            icon: const Icon(Icons.skip_next_rounded),
          ),
        ],
      ),
    );
  }
}
