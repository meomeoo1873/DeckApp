import 'package:flutter/material.dart';

import 'connection.dart';
import 'deck_parts.dart';
import 'models.dart';
import 'theme.dart';

/// Discord chưa sẵn sàng: câu giải thích (dòng đầu là trạng thái) thay cho nội dung trống.
String? _notReady(DiscordInfo d) => switch (d.status) {
  'ready' => null,
  'need_setup' => 'Kết nối Discord trong Studio\n(Kết nối thiết bị › Discord)',
  'no_discord' => 'Discord chưa mở trên máy tính',
  'authorizing' => 'Bấm Authorize trong hộp hỏi của Discord trên máy tính',
  'connecting' => 'Đang kết nối với Discord trên máy tính\nKết nối xong, kênh thoại và server hiện ở đây.',
  'error' => 'Chưa kết nối được Discord\n${d.error}',
  _ => 'Máy tính chưa gửi trạng thái Discord',
};

/// Thẻ chờ khi Discord chưa sẵn sàng (chỉ ô Discord to nhất trên trang hiện, xem PageGrid): dòng đầu là trạng thái,
/// dòng sau là hướng dẫn; đang kết nối thì có dải chạy theo kiểu thanh đã chọn.
Widget _waitCard(DeckTheme t, DiscordInfo d, String text) {
  final lines = text.split('\n');
  return DeckCard(
    t: t,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(lines.first,
              textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.ts(16, w: FontWeight.w700)),
          if (lines.length > 1) ...[
            const SizedBox(height: 6),
            Text(lines.skip(1).join('\n'),
                textAlign: TextAlign.center,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: t.ts(13, color: t.muted, height: 1.4)),
          ],
          if (d.status == 'connecting') ...[const SizedBox(height: 14), BusyBar(t: t)],
        ],
      ),
    ),
  );
}

Widget _message(DeckTheme t, String text) => Center(
  child: Text(
    text,
    textAlign: TextAlign.center,
    maxLines: 6,
    overflow: TextOverflow.ellipsis,
    style: t.ts(13, color: t.muted, height: 1.4),
  ),
);

String _initials(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '?';
  return words.take(2).map((w) => w.characters.first.toUpperCase()).join();
}

/// Ảnh từ CDN của Discord; chưa có ảnh, đang tải hay mất mạng thì hiện chữ cái đầu.
Widget _pic(DeckTheme t, String url, String name, double size) {
  final letters = Center(
    child: Text(_initials(name), style: t.ts(size * 0.36, w: FontWeight.w700)),
  );
  if (url.isEmpty) return letters;
  return Image.network(
    url,
    fit: BoxFit.cover, // lấp kín khung (khung đã cố định cỡ)
    cacheWidth: 128, // ảnh nhỏ, không giải mã to tốn RAM
    loadingBuilder: (_, child, progress) => progress == null ? child : letters,
    errorBuilder: (_, _, _) => letters,
  );
}

/// Avatar người: hình tròn, ảnh lấp kín khung; đang nói thì có viền xanh. (Icon server dùng ô vuông bo góc.)
Widget _face(DeckTheme t, String name, {String avatar = '', bool speaking = false, double size = 30}) => Container(
  width: size,
  height: size,
  clipBehavior: Clip.antiAlias,
  decoration: BoxDecoration(
    color: t.accent2.withValues(alpha: 0.25),
    shape: BoxShape.circle,
  ),
  // Viền vẽ đè lên ảnh, không chiếm chỗ bên trong, nên ảnh vẫn lấp kín khung.
  foregroundDecoration: speaking
      ? BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: t.ok, width: 2),
        )
      : null,
  child: _pic(t, avatar, name, size),
);

// ================================================================ Kênh thoại

class DiscordVoiceWidget extends StatelessWidget {
  const DiscordVoiceWidget({super.key, required this.t, required this.conn});

  final DeckTheme t;
  final Connection conn;

  Widget _button(String label, IconData icon, bool active, Color activeColor, VoidCallback onTap) {
    return Expanded(
      child: Semantics(
        button: true,
        toggled: active,
        label: label,
        excludeSemantics: true,
        child: Material(
          color: active ? activeColor.withValues(alpha: 0.22) : t.track,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: SizedBox(
              height: 52,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 20, color: active ? activeColor : t.text),
                  Text(label, style: t.ts(11, color: active ? activeColor : t.muted)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = conn.discord;
    final wait = _notReady(d);
    if (wait != null) return _waitCard(t, d, wait);

    final secs = d.voiceId == null ? 0 : DateTime.now().millisecondsSinceEpoch ~/ 1000 - d.since;
    final time = '${(secs ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}';
    return DeckCard(
      t: t,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (d.voiceId == null) ...[
            SectionLabel('Kênh thoại', t: t),
            Expanded(child: _message(t, 'Chưa vào kênh thoại nào.\nBấm một kênh ở ô server để vào.')),
          ] else ...[
            Text(
              d.voiceGuild,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.ts(12, color: t.muted),
            ),
            Row(
              children: [
                Icon(Icons.volume_up_rounded, size: 18, color: t.ok),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    d.voiceName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.ts(16, w: FontWeight.w700),
                  ),
                ),
                Text(time, style: t.ts(12, color: t.muted, tabular: true)),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  for (final m in d.members)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          _face(t, m.name, avatar: m.avatar, speaking: m.speaking),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              m.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.ts(13, color: m.speaking ? t.ok : t.text),
                            ),
                          ),
                          if (m.deaf)
                            Icon(Icons.headset_off_rounded, size: 16, color: t.hot, semanticLabel: 'Tắt tai nghe')
                          else if (m.mute)
                            Icon(Icons.mic_off_rounded, size: 16, color: t.hot, semanticLabel: 'Tắt mic'),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              _button(
                d.mute ? 'Mic tắt' : 'Mic',
                d.mute ? Icons.mic_off_rounded : Icons.mic_rounded,
                d.mute,
                t.hot,
                () => conn.sendAction('discord.mute'),
              ),
              const SizedBox(width: 6),
              _button(
                'Tai nghe',
                d.deaf ? Icons.headset_off_rounded : Icons.headset_rounded,
                d.deaf,
                t.hot,
                () => conn.sendAction('discord.deaf'),
              ),
              if (d.voiceId != null) ...[
                const SizedBox(width: 6),
                _button('Rời', Icons.call_end_rounded, true, t.hot, () => conn.sendAction('discord.leave')),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// ================================================================ Server và kênh thoại

class DiscordServersWidget extends StatelessWidget {
  const DiscordServersWidget({super.key, required this.t, required this.conn});

  final DeckTheme t;
  final Connection conn;

  Future<void> _join(BuildContext context, DiscordInfo d, DcChannel ch) async {
    if (ch.id == d.voiceId) return;
    // Đang ở kênh khác thì hỏi lại, kẻo bấm nhầm rời cuộc nói chuyện.
    if (d.voiceId != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            'Chuyển sang ${ch.name}?',
            style: t.ts(18, w: FontWeight.w700),
          ),
          content: Text('Bạn sẽ rời ${d.voiceName}.', style: t.ts(14)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Thôi')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Chuyển')),
          ],
        ),
      );
      if (ok != true) return;
    }
    conn.sendAction('discord.join', ch.id);
  }

  @override
  Widget build(BuildContext context) {
    final d = conn.discord;
    final wait = _notReady(d);
    if (wait != null) return _waitCard(t, d, wait);

    // Số thông báo gần đây của mỗi server, hiện thành chấm số trên biểu tượng.
    final counts = <String, int>{};
    for (final n in d.notes) {
      counts[n.guildId] = (counts[n.guildId] ?? 0) + 1;
    }

    return DeckCard(
      t: t,
      padding: const EdgeInsets.all(10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 52,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                for (final g in d.guilds)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Semantics(
                      button: true,
                      selected: g.$1 == d.guildId,
                      label: g.$2,
                      excludeSemantics: true,
                      child: GestureDetector(
                        onTap: () => conn.sendAction('discord.guild', g.$1),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              width: 46,
                              height: 46,
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(
                                color: g.$1 == d.guildId ? t.accent : t.track,
                                borderRadius: BorderRadius.circular(13),
                              ),
                              // Server đang chọn: viền sáng vẽ đè lên icon (ảnh che mất màu nền).
                              foregroundDecoration: g.$1 == d.guildId
                                  ? BoxDecoration(
                                      borderRadius: BorderRadius.circular(13),
                                      border: Border.all(color: t.accent, width: 2.5),
                                    )
                                  : null,
                              child: _pic(t, g.$3, g.$2, 46),
                            ),
                            if ((counts[g.$1] ?? 0) > 0)
                              Positioned(
                                right: -2,
                                bottom: -2,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(color: t.hot, borderRadius: BorderRadius.circular(9)),
                                  child: Text(
                                    '${counts[g.$1]}',
                                    style: t.ts(11, w: FontWeight.w700, color: Colors.white),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.guildName(d.guildId ?? ''),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.ts(15, w: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: d.channels.isEmpty
                      ? _message(t, 'Server này không có kênh thoại\n(hoặc đang tải)')
                      : ListView(
                          padding: EdgeInsets.zero,
                          children: [for (final ch in d.channels) _channelRow(context, d, ch)],
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _channelRow(BuildContext context, DiscordInfo d, DcChannel ch) {
    final here = ch.id == d.voiceId;
    return Semantics(
      button: !here,
      label: here ? 'Đang ở ${ch.name}' : 'Vào ${ch.name}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: here ? null : () => _join(context, d, ch),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: here ? t.ok.withValues(alpha: 0.14) : null,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(Icons.volume_up_rounded, size: 18, color: here ? t.ok : t.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  ch.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.ts(14, w: FontWeight.w600, color: here ? t.ok : t.text),
                ),
              ),
              // Tối đa 3 mặt, còn lại ghi +N.
              for (final p in ch.people.take(3))
                Padding(
                  padding: const EdgeInsets.only(left: 2),
                  child: _face(t, p.$1, avatar: p.$2, size: 24),
                ),
              if (ch.people.length > 3)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Text('+${ch.people.length - 3}', style: t.ts(12, color: t.muted)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ================================================================ Thông báo

class DiscordNotesWidget extends StatefulWidget {
  const DiscordNotesWidget({super.key, required this.t, required this.conn});

  final DeckTheme t;
  final Connection conn;

  @override
  State<DiscordNotesWidget> createState() => _DiscordNotesWidgetState();
}

class _DiscordNotesWidgetState extends State<DiscordNotesWidget> {
  bool _all = false; // false: chỉ server đang chọn ở ô server

  String _ago(int ts) {
    final s = DateTime.now().millisecondsSinceEpoch ~/ 1000 - ts;
    if (s < 60) return 'vừa xong';
    if (s < 3600) return '${s ~/ 60} phút';
    return '${s ~/ 3600} giờ';
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t, d = widget.conn.discord;
    final wait = _notReady(d);
    if (wait != null) return _waitCard(t, d, wait);

    final notes = _all ? d.notes : d.notes.where((n) => n.guildId == d.guildId).toList();
    Widget tab(String label, bool all) => Semantics(
      button: true,
      selected: _all == all,
      child: GestureDetector(
        onTap: () => setState(() => _all = all),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: _all == all ? t.accent.withValues(alpha: 0.18) : null,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            label,
            style: t.ts(12, w: FontWeight.w600, color: _all == all ? t.accent : t.muted),
          ),
        ),
      ),
    );

    return DeckCard(
      t: t,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: SectionLabel('Thông báo', t: t)),
              tab('Server này', false),
              tab('Tất cả', true),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: notes.isEmpty
                ? _message(t, _all ? 'Chưa có thông báo nào' : 'Server này chưa có thông báo')
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: notes.length,
                    separatorBuilder: (_, _) => Divider(height: 12, color: t.border),
                    itemBuilder: (_, i) {
                      final n = notes[i];
                      final where = n.guildId.isEmpty
                          ? 'Tin nhắn riêng'
                          : _all
                          ? '${d.guildName(n.guildId)} · #${n.channel}'
                          : '#${n.channel}';
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _face(t, n.author, avatar: n.icon, size: 28),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${n.author}  ·  $where',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: t.ts(12, w: FontWeight.w600, color: t.accent),
                                      ),
                                    ),
                                    Text(_ago(n.ts), style: t.ts(11, color: t.muted)),
                                  ],
                                ),
                                Text(
                                  n.text,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.ts(13, height: 1.35),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
