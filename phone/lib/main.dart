import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'connection.dart';
import 'screens/connect_screen.dart';
import 'screens/deck_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // App này dùng như màn hình phụ nằm ngang, toàn màn hình.
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  final conn = Connection();
  await conn.loadPrefs();
  runApp(DeckApp(conn: conn));

  // Lần trước đã kết nối thành công thì tự kết nối lại.
  if (conn.autoConnect && conn.ip.isNotEmpty && conn.code.isNotEmpty) {
    conn.connect(conn.ip, conn.code);
  }
}

class DeckApp extends StatelessWidget {
  const DeckApp({super.key, required this.conn});

  final Connection conn;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: conn,
      builder: (context, _) {
        final t = DeckTheme.byKey(conn.themeKey);
        final brightness = t.dark ? Brightness.dark : Brightness.light;
        return MaterialApp(
          title: 'DeckApp',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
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
