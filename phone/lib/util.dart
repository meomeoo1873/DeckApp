double clampD(double v, double lo, double hi) => v < lo ? lo : (v > hi ? hi : v);

int clampI(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

String two(int n) => n.toString().padLeft(2, '0');

/// Đổi số giây thành dạng m:ss.
String mmss(double seconds) {
  final int s = (seconds.isNaN || seconds < 0) ? 0 : seconds.round();
  return '${s ~/ 60}:${two(s % 60)}';
}

const _weekdays = ['Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ Nhật'];

/// "Thứ Hai, 07/12"
String dateLabel(DateTime d) => '${_weekdays[d.weekday - 1]}, ${two(d.day)}/${two(d.month)}';
