// Lưới trang và bảng chọn widget theo "kind".
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'connection.dart';
import 'models.dart';
import 'theme.dart';
import 'deck_parts.dart';
import 'discord_widgets.dart';
import 'key_widgets.dart';
import 'media_widgets.dart';
import 'stats_widgets.dart';

/// Chọn widget theo "kind" trong layout.json. Thêm widget mới = thêm một case ở đây.
Widget buildDeckWidget(String kind, Connection c, DeckTheme t,
    {String label = '', String where = '', String target = '', int? number}) {
  if (kind.startsWith('key.') || kind.startsWith('obs.')) {
    return KeyWidget(t: t, conn: c, kind: kind, label: label, where: where, target: target, number: number);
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
        // Đọc theo hàng (trên xuống, trái sang): phím chuyển cảnh OBS được đánh số 1, 2, 3...
        final order = [...page.widgets]..sort((a, b) => a.$2.y != b.$2.y ? a.$2.y - b.$2.y : a.$2.x - b.$2.x);
        final sceneNo = <int, int>{};
        for (final (i, w) in order) {
          if (w.kind == 'obs.scene') sceneNo[i] = sceneNo.length + 1;
        }
        // Discord chưa sẵn sàng: chỉ ô Discord to nhất nói lý do, các ô còn lại để trống mờ, khỏi lặp một câu.
        final discordWait = conn.discord.status != 'ready';
        final discords = order.where((e) => e.$2.kind.startsWith('discord.')).toList();
        final mainDiscord = discords.isEmpty
            ? null
            : discords.reduce((a, b) => b.$2.w * b.$2.h > a.$2.w * a.$2.h ? b : a).$1;
        return Stack(
          children: [
            for (final (i, w) in page.widgets)
              Positioned(
                left: w.x * (cw + gap),
                top: w.y * (ch + gap),
                width: w.w * cw + (w.w - 1) * gap,
                height: w.h * ch + (w.h - 1) * gap,
                child: discordWait && w.kind.startsWith('discord.') && i != mainDiscord
                    ? Opacity(opacity: 0.45, child: DeckCard(t: t, child: const SizedBox.expand()))
                    : buildDeckWidget(w.kind, conn, t,
                        label: w.label, where: '${page.index}/$i', target: w.target, number: sceneNo[i]),
              ),
          ],
        );
      },
    );
  }
}
