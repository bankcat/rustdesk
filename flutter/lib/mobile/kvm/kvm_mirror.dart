import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// ตำแหน่ง/ขนาดภาพจอรีโมตในกรอบ (พอดีกรอบ + ซูม + เลื่อน)
/// ใช้ร่วมกันทั้งตอนวาด (KvmMirrorPainter) และตอนแปลงพิกัดนิ้ว -> พิกัดจอรีโมต (KvmBridge)
/// เพื่อให้ภาพกับตำแหน่งเมาส์ตรงกันเสมอ
class KvmViewGeom {
  final double fs0; // ตัวคูณที่ทำให้ภาพพอดีกรอบ (ซูม 1x)
  final double fs; // ตัวคูณจริง = fs0 * zoom
  final double ox, oy; // มุมซ้ายบนของภาพในกรอบ
  final double iw, ih; // ขนาดภาพ (พิกเซล)
  const KvmViewGeom(this.fs0, this.fs, this.ox, this.oy, this.iw, this.ih);

  /// pan = ระยะเลื่อนจากตำแหน่งกึ่งกลาง (จะถูกจำกัดไม่ให้ภาพหลุดขอบ)
  static KvmViewGeom? compute(
      Size box, ui.Image? img, double zoom, Offset pan) {
    if (img == null || box.isEmpty) return null;
    final iw = img.width.toDouble(), ih = img.height.toDouble();
    final fs0 = math.min(box.width / iw, box.height / ih);
    final fs = fs0 * zoom;
    double axis(double boxLen, double drawLen, double p) {
      final centered = (boxLen - drawLen) / 2;
      if (drawLen <= boxLen) return centered;
      final m = (drawLen - boxLen) / 2;
      return centered + p.clamp(-m, m).toDouble();
    }

    return KvmViewGeom(fs0, fs, axis(box.width, iw * fs, pan.dx),
        axis(box.height, ih * fs, pan.dy), iw, ih);
  }
}

/// วาดภาพจอรีโมตลงกรอบครึ่งบน โดยไม่พึ่ง CanvasModel ของ RustDesk
/// (CanvasModel คำนวณจากขนาดทั้งหน้าจอ ทำให้ภาพหลุดออกนอกกรอบครึ่งบน)
class KvmMirrorPainter extends CustomPainter {
  final ui.Image? image;

  /// ตำแหน่งเคอร์เซอร์เสมือน ในหน่วยพิกเซลของภาพ (null = ไม่วาด)
  final Offset? cursorInImage;
  final double zoom;
  final Offset pan;

  KvmMirrorPainter(this.image, this.cursorInImage,
      {this.zoom = 1.0, this.pan = Offset.zero});

  @override
  void paint(Canvas canvas, Size size) {
    final g = KvmViewGeom.compute(size, image, zoom, pan);
    if (g == null) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawImageRect(
        image!,
        Rect.fromLTWH(0, 0, g.iw, g.ih),
        Rect.fromLTWH(g.ox, g.oy, g.iw * g.fs, g.ih * g.fs),
        Paint()..filterQuality = FilterQuality.medium);

    final c = cursorInImage;
    if (c != null) {
      final p = Offset(g.ox + c.dx * g.fs, g.oy + c.dy * g.fs);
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
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant KvmMirrorPainter old) => true;
}
