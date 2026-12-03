import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../connection.dart';
import '../deck_parts.dart';
import '../theme.dart';

/// Màn hình nhập IP máy tính và mã ghép đôi.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key, required this.conn, required this.t});

  final Connection conn;
  final DeckTheme t;

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  late final TextEditingController _ip =
      TextEditingController(text: widget.conn.ip);
  late final TextEditingController _code =
      TextEditingController(text: widget.conn.code);
  String? _localError;
  // Lần trước nối qua cáp thì mở sẵn tab Cáp USB.
  late bool _usb = widget.conn.viaUsb;

  @override
  void dispose() {
    _ip.dispose();
    _code.dispose();
    super.dispose();
  }

  void _go() {
    final ip = _usb ? Connection.usbHost : _ip.text.trim();
    final code = _code.text.trim();
    if (ip.isEmpty || code.length != 6) {
      setState(() => _localError =
          _usb ? 'Nhập mã ghép đôi 6 số' : 'Nhập IP máy tính và mã ghép đôi 6 số');
      return;
    }
    setState(() => _localError = null);
    FocusScope.of(context).unfocus();
    widget.conn.connect(ip, code);
  }

  /// Chọn cách kết nối: Wi-Fi hoặc cáp USB.
  Widget _modeSwitch() {
    final t = widget.t;
    Widget item(String label, IconData icon, bool usb) {
      final on = _usb == usb;
      return Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? t.accent : Colors.transparent,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => setState(() {
              _usb = usb;
              _localError = null;
            }),
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: on ? t.onAccent : t.text),
                  const SizedBox(width: 8),
                  Text(label,
                      style: t.ts(14,
                          w: FontWeight.w600, color: on ? t.onAccent : t.text)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: t.track,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          item('Wi-Fi', Icons.wifi_rounded, false),
          const SizedBox(width: 4),
          item('Cáp USB', Icons.usb_rounded, true),
        ],
      ),
    );
  }

  InputDecoration _dec(String label, {String? hint}) {
    final t = widget.t;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: t.border),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: t.ts(16, color: t.muted),
      labelStyle: t.ts(13, color: t.muted),
      counterText: '',
      filled: true,
      fillColor: t.track,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: t.accent, width: 1.5),
      ),
      border: border,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final conn = widget.conn;
    final busy = conn.status == ConnStatus.connecting;
    final err = _localError ?? conn.error;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: t.background(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Kết nối với máy tính',
                            style: t.ts(24, w: FontWeight.w700),
                          ),
                          const SizedBox(height: 12),
                          _modeSwitch(),
                          const SizedBox(height: 14),
                          Text(
                            _usb
                                ? 'Lần đầu dùng cáp:\n'
                                    '1. Bật Gỡ lỗi USB (Cài đặt › Tùy chọn nhà phát triển).\n'
                                    '2. Cắm cáp truyền dữ liệu vào máy tính đang chạy DeckAgent.\n'
                                    '3. Bấm "Cho phép" khi điện thoại hỏi, tích "Luôn cho phép".'
                                : '1. Chạy DeckAgent trên máy tính.\n'
                                    '2. Bấm icon DeckAgent ở góc phải thanh Taskbar để mở Studio, xem IP và mã ghép đôi ở mục Kết nối thiết bị.\n'
                                    '3. Điện thoại và máy tính phải dùng chung Wi-Fi.',
                            style: t.ts(14, color: t.muted, height: 1.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      child: DeckCard(
                        t: t,
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_usb)
                              Text(
                                'Qua cáp, điện thoại gặp máy tính ở địa chỉ nội bộ nên không cần IP. Chỉ cần mã ghép đôi, và chỉ nhập lần đầu.',
                                style: t.ts(13, color: t.muted, height: 1.45),
                              )
                            else
                              TextField(
                                controller: _ip,
                                enabled: !busy,
                                keyboardType: const TextInputType.numberWithOptions(
                                    decimal: true),
                                textInputAction: TextInputAction.next,
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                                ],
                                style: t.ts(16, tabular: true),
                                decoration:
                                    _dec('IP máy tính', hint: '192.168.1.10'),
                              ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _code,
                              enabled: !busy,
                              maxLength: 6,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              style: t.ts(16, tabular: true),
                              decoration: _dec('Mã ghép đôi (6 số)'),
                              onSubmitted: (_) => _go(),
                            ),
                            if (err != null) ...[
                              const SizedBox(height: 10),
                              Text(
                                err,
                                style: t.ts(12, color: t.hot, w: FontWeight.w600),
                              ),
                            ],
                            const SizedBox(height: 14),
                            if (busy) ...[
                              const Center(child: CircularProgressIndicator()),
                              const SizedBox(height: 8),
                              TextButton(
                                onPressed: conn.disconnect,
                                child: const Text('Hủy'),
                              ),
                            ] else
                              FilledButton(
                                onPressed: _go,
                                style: FilledButton.styleFrom(
                                  backgroundColor: t.accent,
                                  foregroundColor: t.onAccent,
                                  minimumSize: const Size.fromHeight(48),
                                ),
                                child: Text(
                                  _usb ? 'Kết nối qua cáp' : 'Kết nối',
                                  style: t.ts(15,
                                      w: FontWeight.w700, color: t.onAccent),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
