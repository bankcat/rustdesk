import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// วาดภาพจอรีโมตลงกรอบครึ่งบนแบบ "พอดีกรอบ" (contain) โดยไม่พึ่ง CanvasModel ของ RustDesk
/// เพราะ CanvasModel คำนวณตำแหน่งภาพจากขนาดทั้งหน้าจอ ทำให้ภาพหลุดออกนอกกรอบครึ่งบน
class KvmMirrorPainter extends CustomPainter {
  final ui.Image? image;

  /// ตำแหน่งเคอร์เซอร์เสมือน ในหน่วยพิกเซลของภาพ (null = ไม่วาด)
  final Offset? cursorInImage;

  KvmMirrorPainter(this.image, this.cursorInImage);

  @override
  void paint(Canvas canvas, Size size) {
    final img = image;
    if (img == null || size.isEmpty) return;
    final iw = img.width.toDouble(), ih = img.height.toDouble();
    final fs = math.min(size.width / iw, size.height / ih);
    final dw = iw * fs, dh = ih * fs;
    final ox = (size.width - dw) / 2, oy = (size.height - dh) / 2;
    canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, iw, ih),
        Rect.fromLTWH(ox, oy, dw, dh),
        Paint()..filterQuality = FilterQuality.medium);

    final c = cursorInImage;
    if (c != null) {
      final p = Offset(ox + c.dx * fs, oy + c.dy * fs);
      final arrow = Path()
        ..moveTo(p.dx, p.dy)
        ..lineTo(p.dx, p.dy + 18)
        ..lineTo(p.dx + 5, p.dy + 13)
        ..lineTo(p.dx + 12, p.dy + 13)
        ..close();
      canvas.drawPath(arrow, Paint()..color = const Color(0xFFF59E0B));
      canvas.drawPath(
          arrow,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = const Color(0xFF000000));
    }
  }

  @override
  bool shouldRepaint(covariant KvmMirrorPainter old) => true;
}
