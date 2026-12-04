import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone/screens/deck_screen.dart';
import 'package:phone/stats_widgets.dart';

void main() {
  test('biểu tượng pin theo %', () {
    expect(batteryIcon(100, false), Icons.battery_full_rounded);
    expect(batteryIcon(90, false), Icons.battery_6_bar_rounded);
    expect(batteryIcon(50, false), Icons.battery_3_bar_rounded);
    expect(batteryIcon(10, false), Icons.battery_0_bar_rounded);
    expect(batteryIcon(0, false), Icons.battery_0_bar_rounded);
    expect(batteryIcon(10, true), Icons.battery_charging_full_rounded); // đang sạc: luôn tia sét
  });

  test('vòng ổ đĩa: xếp đủ mọi ổ, chọn lưới cho vòng to nhất', () {
    expect(gaugeColumns(4, 247, 158), 2); // ô cao: 2 hàng x 2 ổ, không mất ổ thứ 4
    expect(gaugeColumns(4, 600, 120), 4); // ô dài: 1 hàng 4 ổ
    expect(gaugeColumns(3, 247, 158), 3); // 3 ổ vừa 1 hàng
    expect(gaugeColumns(4, 120, 60), isNull); // quá chật: về kiểu thanh
    expect(gaugeColumns(0, 247, 158), isNull);
  });
}
