import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../connection.dart';
import '../deck_parts.dart';
import '../discovery.dart';
import '../theme.dart';

/// Màn hình kết nối: danh sách máy tính tìm thấy (Wi-Fi và cáp USB), chạm để kết nối.
/// Nhập thủ công IP và mã 6 số vẫn giữ làm dự phòng.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key, required this.conn, required this.t});

  final Connection conn;
  final DeckTheme t;

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  late final TextEditingController _ip = TextEditingController(
    text: widget.conn.ip,
  );
  late final TextEditingController _code = TextEditingController(
    text: widget.conn.code,
  );
  String? _localError;
  // Lần trước nối qua cáp thì mở sẵn tab Cáp USB.
  late bool _usb = widget.conn.viaUsb;
  bool _manual = false;
  final Discovery _found = Discovery();
  bool _autoTried = false;

  @override
  void initState() {
    super.initState();
    _found.addListener(_onFound);
    final c = widget.conn;
    _found.start(hosts: [if (c.ip.isNotEmpty && !c.viaUsb) c.ip]);
  }

  @override
  void dispose() {
    _found.dispose();
    _ip.dispose();
    _code.dispose();
    super.dispose();
  }

  void _onFound() {
    if (!mounted) return;
    setState(() {});
    // Đã ghép và chưa bấm Ngắt kết nối: thấy máy là tự vào (cắm cáp, hoặc máy tính đổi IP). Một lần mỗi lần mở màn hình.
    final conn = widget.conn;
    if (_autoTried ||
        !conn.autoConnect ||
        conn.status != ConnStatus.disconnected) {
      return;
    }
    final known = _found.found
        .where((p) => conn.tokens.containsKey(p.id))
        .toList();
    if (known.isEmpty) return;
    _autoTried = true;
    conn.connectTo(
      known.firstWhere((p) => p.id == conn.pcId, orElse: () => known.first),
    );
  }

  void _go() {
    final ip = _usb ? Connection.usbHost : _ip.text.trim();
    final code = _code.text.trim();
    if (ip.isEmpty || (code.isNotEmpty && code.length != 6)) {
      setState(
        () => _localError = ip.isEmpty
            ? 'Nhập IP máy tính'
            : 'Mã ghép đôi gồm 6 số, hoặc để trống',
      );
      return;
    }
    setState(() => _localError = null);
    FocusScope.of(context).unfocus();
    final conn = widget.conn;
    // Để trống mã: máy tính hỏi Cho phép như khi chạm tên máy (dùng khi hai máy ở hai mạng con, không tự tìm thấy nhau).
    if (code.isEmpty) {
      conn.connectTo(
        FoundPc(id: ip == conn.ip ? conn.pcId : '', name: ip, host: ip),
      );
    } else {
      conn.connect(ip, code);
    }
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
                  Text(
                    label,
                    style: t.ts(
                      14,
                      w: FontWeight.w600,
                      color: on ? t.onAccent : t.text,
                    ),
                  ),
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

  /// Máy tính đang hỏi "Cho phép?": hiện mã 4 số để so với hộp trên máy tính.
  Widget _pairing(Connection conn) {
    final t = widget.t;
    final c = conn.pairCode!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Xác nhận trên máy tính', style: t.ts(18, w: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(
          'Bấm Cho phép trong hộp vừa hiện trên ${conn.pairPc.isEmpty ? 'máy tính' : conn.pairPc}. Mã ở đó phải giống mã này:',
          style: t.ts(13, color: t.muted, height: 1.45),
        ),
        const SizedBox(height: 10),
        Center(
          child: Text(
            c.length == 4 ? '${c.substring(0, 2)} ${c.substring(2)}' : c,
            style: t.ts(40, w: FontWeight.w700, tabular: true),
          ),
        ),
        const SizedBox(height: 10),
        TextButton(onPressed: conn.disconnect, child: const Text('Hủy')),
      ],
    );
  }

  /// Máy tính tìm thấy; chạm để kết nối.
  Widget _list(Connection conn, String? err) {
    final t = widget.t;
    final pcs = _found.found;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (err != null) ...[
          Text(
            err,
            style: t.ts(12, color: t.hot, w: FontWeight.w600),
          ),
          const SizedBox(height: 10),
        ],
        for (final pc in pcs) _pcRow(conn, pc),
        if (pcs.isNotEmpty) const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                pcs.isEmpty
                    ? 'Đang tìm máy tính chạy DeckAgent…'
                    : 'Vẫn đang tìm thêm…',
                style: t.ts(13, color: t.muted),
              ),
            ),
            BusyBar(t: t, width: 60),
          ],
        ),
        if (pcs.isEmpty && _found.searchedLong) ...[
          const SizedBox(height: 10),
          Text(
            'Chưa thấy máy nào? Kiểm tra DeckAgent đang chạy và hai máy dùng chung Wi-Fi. '
            'Wi-Fi khách hay mạng công ty có thể chặn tìm thiết bị: dùng Nhập thủ công.',
            style: t.ts(12, color: t.muted, height: 1.45),
          ),
        ],
      ],
    );
  }

  Widget _pcRow(Connection conn, FoundPc pc) {
    final t = widget.t;
    final paired = conn.tokens.containsKey(pc.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: t.track,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            setState(() => _localError = null);
            conn.connectTo(pc);
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(
                  pc.usb ? Icons.usb_rounded : Icons.computer_rounded,
                  color: t.text,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pc.name,
                        style: t.ts(15, w: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        pc.usb
                            ? 'Đã tìm thấy qua cáp USB'
                            : 'Wi-Fi · ${pc.host}',
                        style: t.ts(12, color: t.muted),
                      ),
                    ],
                  ),
                ),
                Text(
                  paired ? 'Đã ghép' : 'Kết nối',
                  style: t.ts(
                    13,
                    w: FontWeight.w600,
                    color: paired ? t.muted : t.accent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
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
                          if (_manual) ...[
                            _modeSwitch(),
                            const SizedBox(height: 14),
                            Text(
                              _usb
                                  ? 'Lần đầu dùng cáp:\n'
                                        '1. Bật Gỡ lỗi USB (Cài đặt › Tùy chọn nhà phát triển).\n'
                                        '2. Cắm cáp truyền dữ liệu vào máy tính đang chạy DeckAgent.\n'
                                        '3. Bấm "Cho phép" khi điện thoại hỏi, tích "Luôn cho phép".'
                                  : '1. Chạy DeckAgent trên máy tính.\n'
                                        '2. Bấm icon DeckAgent ở góc phải thanh Taskbar để mở Studio, xem IP ở mục Kết nối thiết bị. Mã ghép đôi để trống thì máy tính hỏi Cho phép.\n'
                                        '3. Điện thoại và máy tính phải dùng chung Wi-Fi.',
                              style: t.ts(14, color: t.muted, height: 1.5),
                            ),
                          ] else
                            Text(
                              '1. Mở DeckAgent trên máy tính.\n'
                              '2. Chạm vào tên máy tính (cùng Wi-Fi, hoặc cắm cáp USB).\n'
                              '3. Bấm Cho phép trên máy tính. Chỉ làm lần đầu.\n'
                              'Dùng cáp lần đầu: bật Gỡ lỗi USB trong Tùy chọn nhà phát triển.',
                              style: t.ts(14, color: t.muted, height: 1.5),
                            ),
                          const SizedBox(height: 8),
                          if (!busy)
                            TextButton(
                              onPressed: () => setState(() {
                                _manual = !_manual;
                                _localError = null;
                              }),
                              child: Text(
                                _manual
                                    ? 'Quay lại tìm máy tính'
                                    : 'Nhập thủ công',
                                style: t.ts(
                                  14,
                                  w: FontWeight.w600,
                                  color: t.accent,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      child: DeckCard(
                        t: t,
                        padding: const EdgeInsets.all(16),
                        child: conn.pairCode != null
                            ? _pairing(conn)
                            : !_manual && !busy
                            ? _list(conn, err)
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (busy && !_manual) ...[
                                    Text(
                                      'Đang kết nối tới ${conn.viaUsb ? 'máy tính qua cáp USB' : conn.ip}…',
                                      style: t.ts(14, color: t.muted),
                                    ),
                                    const SizedBox(height: 14),
                                  ] else ...[
                                    if (_usb)
                                      Text(
                                        'Qua cáp, điện thoại gặp máy tính ở địa chỉ nội bộ nên không cần IP. Chỉ cần mã ghép đôi, và chỉ nhập lần đầu.',
                                        style: t.ts(
                                          13,
                                          color: t.muted,
                                          height: 1.45,
                                        ),
                                      )
                                    else
                                      TextField(
                                        controller: _ip,
                                        enabled: !busy,
                                        keyboardType:
                                            const TextInputType.numberWithOptions(
                                              decimal: true,
                                            ),
                                        textInputAction: TextInputAction.next,
                                        inputFormatters: [
                                          FilteringTextInputFormatter.allow(
                                            RegExp(r'[0-9.]'),
                                          ),
                                        ],
                                        style: t.ts(16, tabular: true),
                                        decoration: _dec(
                                          'IP máy tính',
                                          hint: '192.168.1.10',
                                        ),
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
                                      decoration: _dec(
                                        'Mã ghép đôi (không bắt buộc)',
                                      ),
                                      onSubmitted: (_) => _go(),
                                    ),
                                  ],
                                  if (err != null) ...[
                                    const SizedBox(height: 10),
                                    Text(
                                      err,
                                      style: t.ts(
                                        12,
                                        color: t.hot,
                                        w: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 14),
                                  if (busy) ...[
                                    const Center(
                                      child: CircularProgressIndicator(),
                                    ),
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
                                        style: t.ts(
                                          15,
                                          w: FontWeight.w700,
                                          color: t.onAccent,
                                        ),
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
