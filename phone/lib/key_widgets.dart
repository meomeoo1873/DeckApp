import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'connection.dart';
import 'deck_grid.dart';
import 'models.dart';
import 'util.dart';
import 'theme.dart';

/// Hình và tên mặc định của từng loại phím (layout có thể đặt "label" riêng).
const _keys = <String, (IconData, String)>{
  'key.mic': (Icons.mic_rounded, 'Mic'),
  'key.deafen': (Icons.headset_rounded, 'Tai nghe'),
  'key.output': (Icons.speaker_group_rounded, 'Đầu ra âm thanh'),
  'key.speaker': (Icons.volume_up_rounded, 'Loa máy tính'),
  'key.media': (Icons.play_arrow_rounded, 'Phát / tạm dừng'),
  'key.app': (Icons.apps_rounded, 'Mở ứng dụng'),
  'key.web': (Icons.language_rounded, 'Trang web'),
  'key.folder': (Icons.folder_rounded, 'Thư mục'),
  'key.hotkey': (Icons.keyboard_rounded, 'Tổ hợp phím'),
  'key.text': (Icons.short_text_rounded, 'Gõ chữ'),
  'key.macro': (Icons.playlist_play_rounded, 'Macro'),
  'key.keyfolder': (Icons.grid_view_rounded, 'Thư mục phím'),
  'key.shot': (Icons.screenshot_monitor_rounded, 'Chụp màn hình'),
  'obs.rec': (Icons.radio_button_checked_rounded, 'Ghi hình'),
  'obs.pause': (Icons.pause_circle_outline_rounded, 'Tạm dừng ghi'),
  'obs.live': (Icons.sensors_rounded, 'Phát trực tiếp'),
  'obs.scene': (Icons.sports_esports_rounded, 'Chuyển cảnh'),
  'obs.audio': (Icons.volume_up_rounded, 'Âm thanh'),
  'obs.source': (Icons.visibility_rounded, 'Nguồn'),
  'obs.shot': (Icons.center_focus_strong_rounded, 'Chụp khung hình'),
  'obs.replay': (Icons.replay_rounded, 'Lưu replay'),
  'obs.vcam': (Icons.videocam_rounded, 'Camera ảo'),
};

/// 754000 ms -> "12:34"; từ 1 giờ: "1:02:03".
String _dur(int ms) {
  final s = ms ~/ 1000, h = s ~/ 3600, m = s % 3600 ~/ 60;
  return h > 0 ? '$h:${two(m)}:${two(s % 60)}' : '$m:${two(s % 60)}';
}

/// "Speakers (Realtek(R) Audio)" -> "Speakers": tên thiết bị gọn cho nắp phím.
String _shortDevice(String n) {
  final i = n.indexOf(' (');
  return i > 0 ? n.substring(0, i) : n;
}

/// Một phím kiểu Stream Deck: nắp phím vuông bo góc, tên bên dưới; đang bật thì nắp sáng màu nhấn.
/// Phím chạy lệnh trên máy tính (app, web, tổ hợp phím...) chỉ gửi vị trí "trang/ô"; agent tự đọc việc cần làm.
class KeyWidget extends StatelessWidget {
  const KeyWidget({
    super.key,
    required this.t,
    required this.conn,
    required this.kind,
    this.label = '',
    this.where = '',
    this.target = '',
    this.number,
  });

  final DeckTheme t;
  final Connection conn;
  final String kind, label, where, target;

  /// Số thứ tự hiện thay icon (phím chuyển cảnh OBS: cảnh thứ mấy trên trang), null = dùng icon.
  final int? number;

  Future<void> _pickOutput(BuildContext context) async {
    final id = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Phát âm thanh ra', style: t.ts(18, w: FontWeight.w700)),
        children: [
          if (conn.outputs.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text('Không thấy loa / tai nghe nào.', style: t.ts(14)),
            ),
          for (final (id, name, def) in conn.outputs)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, id),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(children: [
                Icon(def ? Icons.check_circle_rounded : Icons.circle_outlined,
                    color: def ? t.ok : t.muted),
                const SizedBox(width: 14),
                Expanded(child: Text(name, style: t.ts(15, w: def ? FontWeight.w700 : FontWeight.w400))),
              ]),
            ),
        ],
      ),
    );
    if (id != null) conn.sendAction('audio.output', id);
  }

  void _openFolder(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => KeyFolderScreen(conn: conn, name: target),
    ));
  }

  @override
  Widget build(BuildContext context) {
    var (icon, name) = _keys[kind] ?? (Icons.touch_app_rounded, kind);
    final d = conn.discord;
    Uint8List? image;
    bool active = false;
    // Việc khi bấm; mặc định: nhờ agent chạy phím ở vị trí này.
    VoidCallback? tap = where.isEmpty ? null : () => conn.sendAction('key.press', where);
    switch (kind) {
      case 'key.mic':
        tap = () => conn.sendAction('discord.mute');
        if (d.mute) (icon, name) = (Icons.mic_off_rounded, 'Mic tắt');
        active = d.status == 'ready' && !d.mute;
      case 'key.deafen':
        tap = () => conn.sendAction('discord.deaf');
        if (d.deaf) icon = Icons.headset_off_rounded;
        active = d.status == 'ready' && !d.deaf;
      case 'key.media':
        tap = () => conn.sendAction('media.playpause');
        active = conn.media.playing;
        icon = conn.media.playing ? Icons.pause_rounded : Icons.play_arrow_rounded;
      case 'key.speaker':
        tap = () => conn.sendAction('audio.mute');
        if (conn.pcMuted) (icon, name) = (Icons.volume_off_rounded, 'Đã tắt tiếng');
        active = !conn.pcMuted;
      case 'key.output':
        tap = () => _pickOutput(context);
        for (final (_, n, def) in conn.outputs) {
          if (def) name = _shortDevice(n);
        }
        if (name.toLowerCase().contains('head')) icon = Icons.headphones_rounded;
      case 'key.app':
        image = conn.keyIcons[where];
        // Tên app lấy từ tên file lối tắt: "...\Spotify.lnk" -> "Spotify".
        final file = target.split(RegExp(r'[\\/]')).last;
        if (file.isNotEmpty) name = file.contains('.') ? file.substring(0, file.lastIndexOf('.')) : file;
      case 'key.keyfolder':
        tap = target.isEmpty ? null : () => _openFolder(context);
        if (target.isNotEmpty) name = target;
      case 'key.hotkey':
        if (target.isNotEmpty) name = target;
    }
    // Phím OBS: trạng thái lấy từ tin "obs"; ghi hình / phát trực tiếp thì nắp đỏ và hiện thời gian thay tên.
    final o = conn.obs;
    String? sub; // dòng thay tên dưới phím (thời gian ghi...)
    bool hot = false;
    if (kind.startsWith('obs.')) {
      if (o.status != 'ready') {
        tap = () => ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
              content: Text(o.status == 'off'
                  ? 'OBS chưa mở trên máy tính.'
                  : 'Chưa nối được OBS. Xem cách bật trong Studio › Kết nối thiết bị › OBS.')));
      }
      final since = DateTime.now().difference(conn.obsAt).inMilliseconds;
      switch (kind) {
        case 'obs.rec':
          hot = o.rec;
          if (o.rec) sub = o.recPaused ? 'Đã dừng ${_dur(o.recMs)}' : _dur(o.recMs + since);
        case 'obs.pause':
          active = o.recPaused;
          icon = o.recPaused ? Icons.play_circle_outline_rounded : Icons.pause_circle_outline_rounded;
          if (o.recPaused) name = 'Ghi tiếp';
        case 'obs.live':
          hot = o.live;
          if (o.live) sub = _dur(o.liveMs + since);
        case 'obs.scene':
          active = target.isNotEmpty && o.scene == target;
          if (target.isNotEmpty) name = target;
        case 'obs.audio':
          final muted = o.muted[target] ?? false;
          active = o.muted.containsKey(target) && !muted;
          if (target.toLowerCase().contains('mic')) {
            icon = muted ? Icons.mic_off_rounded : Icons.mic_rounded;
          } else if (muted) {
            icon = Icons.volume_off_rounded;
          }
          if (target.isNotEmpty) name = target;
        case 'obs.source':
          final on = o.sources[target];
          active = on == true;
          if (on == false) icon = Icons.visibility_off_rounded;
          if (target.isNotEmpty) name = target;
        case 'obs.replay':
          active = o.replay == true;
          if (o.replay != true) name = 'Bật replay';
        case 'obs.vcam':
          active = o.vcam;
      }
    }
    if (label.isNotEmpty) name = label;
    // Đang bật: nền phớt màu nhấn + vạch nhấn ở cạnh trên (không đổ đặc cả phím). Đang ghi/phát: đỏ đặc.
    final bg = hot ? t.hot : active ? Color.alphaBlend(t.accent.withValues(alpha: 0.16), t.card) : t.card;
    final fg = hot ? Colors.white : active ? t.accent : t.text;
    final radius = BorderRadius.circular(clampD(t.radius * 0.85, 4, 20));

    return Semantics(
      button: true,
      toggled: const {'key.mic', 'key.deafen', 'key.media', 'key.speaker', 'obs.rec', 'obs.pause', 'obs.live', 'obs.scene', 'obs.audio', 'obs.source', 'obs.vcam'}
              .contains(kind)
          ? active || hot
          : null,
      value: sub,
      label: name,
      excludeSemantics: true,
      // Cả ô là một phím, tên nằm trong phím; hình co theo cỡ phím.
      child: LayoutBuilder(builder: (context, c) {
        final glyph = [c.maxHeight * 0.36, c.maxWidth * 0.36, 48.0].reduce(math.min);
        return Material(
          color: bg,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: hot ? bg : t.border)),
          elevation: t.shadow != null && !hot && !active ? 1 : 0,
          child: InkWell(
            onTap: tap == null
                ? null
                : () {
                    HapticFeedback.lightImpact();
                    tap!();
                  },
            child: Stack(
              fit: StackFit.expand, // nội dung chiếm cả phím thì icon + tên mới nằm giữa
              children: [
                if (active && !hot) Positioned(left: 0, right: 0, top: 0, height: 2.5, child: ColoredBox(color: t.accent)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (image != null)
                        Image.memory(image, width: glyph * 1.15, height: glyph * 1.15, gaplessPlayback: true)
                      else if (number != null)
                        Text('$number', style: t.ts(glyph * 0.9, w: FontWeight.w700, color: fg, tabular: true, height: 1))
                      else
                        Icon(icon, size: glyph, color: fg),
                      SizedBox(height: glyph * 0.22),
                      Text(sub ?? name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.ts(13,
                              w: hot || active ? FontWeight.w700 : FontWeight.w500,
                              color: hot ? Colors.white : active ? t.text : t.muted,
                              tabular: sub != null)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}

/// Trang con mở từ phím "thư mục phím": lưới phím của trang đó, nút quay lại ở trên.
class KeyFolderScreen extends StatelessWidget {
  const KeyFolderScreen({super.key, required this.conn, required this.name});

  final Connection conn;
  final String name;

  @override
  Widget build(BuildContext context) {
    // Route mới không được màn hình chính vẽ lại, nên tự nghe kết nối.
    return ListenableBuilder(
      listenable: conn,
      builder: (context, _) {
        // Hết phiên (sai mã khi nối lại, bấm ngắt): đóng trang con để màn hình nhập mã hiện ra.
        if (!conn.inSession) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
          });
        }
        final t = DeckTheme.forLook(conn.look); // đổi giao diện trong Studio thì trang con đổi theo
        final pages = conn.layout?.pages ?? const <PageSpec>[];
        final page = pages.where((p) => p.name == name && p.hidden).firstOrNull ??
            pages.where((p) => p.name == name).firstOrNull;
        return Scaffold(
          body: t.background(
            child: SafeArea(
              minimum: const EdgeInsets.fromLTRB(8, 4, 16, 8),
              child: Column(
                children: [
                  SizedBox(
                    height: 44,
                    child: Row(children: [
                      IconButton(
                        tooltip: 'Quay lại',
                        onPressed: () => Navigator.of(context).pop(),
                        color: t.text,
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      const SizedBox(width: 4),
                      Text(name, style: t.ts(20, w: FontWeight.w700)),
                    ]),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: page == null
                        ? Center(child: Text('Không còn trang "$name".', style: t.ts(14, color: t.muted)))
                        : Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: PageGrid(page: page, conn: conn, t: t),
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
