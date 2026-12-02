import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../connection.dart';
import '../deck_widgets.dart';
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

  @override
  void dispose() {
    _ip.dispose();
    _code.dispose();
    super.dispose();
  }

  void _go() {
    final ip = _ip.text.trim();
    final code = _code.text.trim();
    if (ip.isEmpty || code.length != 6) {
      setState(() => _localError = 'Nhập IP máy tính và mã ghép đôi 6 số');
      return;
    }
    setState(() => _localError = null);
    FocusScope.of(context).unfocus();
    widget.conn.connect(ip, code);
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
                            'DeckApp',
                            style: t.ts(34, w: FontWeight.w700, color: t.accent),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '1. Chạy DeckAgent trên máy tính.\n'
                            '2. Nhập địa chỉ IP và mã ghép đôi hiện trong cửa sổ agent.\n'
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
                                  'Kết nối',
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
