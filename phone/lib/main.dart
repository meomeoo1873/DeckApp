import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'connection.dart';
import 'screens/connect_screen.dart';
import 'screens/deck_screen.dart';
import 'theme.dart';

const _screen = MethodChannel('deckapp/screen');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Font lấy từ assets/google_fonts, không tải qua mạng (lần đầu mở không có mạng vẫn đúng font).
  GoogleFonts.config.allowRuntimeFetching = false;

  // App này dùng như màn hình phụ nằm ngang, toàn màn hình.
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  final conn = Connection();
  await conn.loadPrefs();
  // "Màn hình điện thoại: Luôn sáng" trong Studio; bấm Ngắt kết nối thì màn hình lại tự tắt như thường.
  bool? awake;
  conn.addListener(() {
    final on = conn.inSession && conn.look['screen'] == 'on';
    if (on == awake) return;
    awake = on;
    _screen.invokeMethod('keepOn', on).catchError((_) => null);
  });
  runApp(DeckApp(conn: conn));

  // Lần trước đã kết nối thành công thì tự kết nối lại.
  if (conn.autoConnect && conn.ip.isNotEmpty && conn.code.isNotEmpty) {
    conn.connect(conn.ip, conn.code);
  }
}

// ThemeData của Material dựng một lần cho mỗi theme (ColorScheme.fromSeed khá nặng, app vẽ lại mỗi giây).
final _material = Expando<ThemeData>();

class DeckApp extends StatelessWidget {
  const DeckApp({super.key, required this.conn});

  final Connection conn;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: conn,
      builder: (context, _) {
        final t = DeckTheme.forLook(conn.look);
        final brightness = t.dark ? Brightness.dark : Brightness.light;
        return MaterialApp(
          title: 'DeckApp',
          debugShowCheckedModeBanner: false,
          theme: _material[t] ??= ThemeData(
            useMaterial3: true,
            brightness: brightness,
            colorScheme: ColorScheme.fromSeed(
              seedColor: t.accent,
              brightness: brightness,
            ),
          ),
          home: conn.inSession
              ? DeckScreen(conn: conn, t: t)
              : ConnectScreen(conn: conn, t: t),
        );
      },
    );
  }
}
