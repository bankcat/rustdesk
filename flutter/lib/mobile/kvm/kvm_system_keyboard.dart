import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/models/model.dart';

/// ช่องรับข้อความขนาด 0x0 ที่เรียกแป้นพิมพ์ของระบบมือถือขึ้นมา
/// ใช้กลไกเดียวกับ RemotePage เดิมของ RustDesk (ใส่ข้อความ '1' * 1024 ไว้ก่อน
/// เพื่อให้ปุ่มลบทำงานเสมอ แล้วเทียบความต่างของข้อความทุกครั้งที่เปลี่ยน)
/// สร้างตอนเข้าโหมดแป้นพิมพ์ และปิดแป้นพิมพ์ตอนถูกทำลาย
class KvmSystemKeyboardSink extends StatefulWidget {
  final void Function(String text) onText; // ตัวอักษรที่เพิ่มเข้ามา
  final VoidCallback onBackspace;
  final VoidCallback? onClosed;
  const KvmSystemKeyboardSink(
      {super.key,
      required this.onText,
      required this.onBackspace,
      this.onClosed});

  @override
  State<KvmSystemKeyboardSink> createState() => _KvmSystemKeyboardSinkState();
}

class _KvmSystemKeyboardSinkState extends State<KvmSystemKeyboardSink> {
  static final String _initText = '1' * 1024;
  final TextEditingController _ctrl = TextEditingController(text: _initText);
  final FocusNode _focus = FocusNode();
  String _value = _initText;
  bool _show = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    gFFI.invokeMethod("enable_soft_keyboard", true);
    // รอให้ช่องพร้อมก่อนค่อยขอโฟกัส ไม่งั้นแป้นพิมพ์จะโผล่แล้วหายสลับไปมา
    _timer = Timer(const Duration(milliseconds: 30), () {
      if (!mounted) return;
      setState(() => _show = true);
      _timer = Timer(const Duration(milliseconds: 100), () {
        if (mounted) _focus.requestFocus();
      });
    });
  }

  void _onChanged(String newValue) {
    if (!gFFI.inputModel.keyboardInputAllowed) return;
    var oldValue = _value;
    _value = newValue;
    // ถ้ามีการวางข้อความ (ตัวแรกไม่ใช่ '1' แล้ว) ให้ถือว่าเริ่มใหม่
    if (oldValue.isNotEmpty &&
        newValue.isNotEmpty &&
        oldValue[0] == '1' &&
        newValue[0] != '1') {
      oldValue = '';
    }
    if (newValue.length < oldValue.length) {
      widget.onBackspace();
    } else if (newValue.length > oldValue.length) {
      widget.onText(newValue.substring(oldValue.length));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _focus.dispose();
    _ctrl.dispose();
    gFFI.invokeMethod("enable_soft_keyboard", false);
    widget.onClosed?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 0,
      height: 0,
      child: !_show
          ? const SizedBox.shrink()
          : TextFormField(
              textInputAction: TextInputAction.newline,
              autocorrect: false,
              autofocus: true,
              focusNode: _focus,
              maxLines: null,
              controller: _ctrl,
              // เหมือนต้นฉบับ: ทำให้ปุ่มลบทำงานเสมอ
              keyboardType: TextInputType.multiline,
              onChanged: _onChanged,
            ),
    );
  }
}
