double clampD(double v, double lo, double hi) => v < lo ? lo : (v > hi ? hi : v);

int clampI(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

String two(int n) => n.toString().padLeft(2, '0');

/// Đổi số giây thành dạng m:ss.
String mmss(double seconds) {
  final int s = (seconds.isNaN || seconds < 0) ? 0 : seconds.round();
  return '${s ~/ 60}:${two(s % 60)}';
}
