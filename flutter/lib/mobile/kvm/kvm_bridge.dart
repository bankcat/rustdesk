// จุดเชื่อม UI แบบ KVM เข้ากับ core ของ RustDesk
// import ชุดเดียวกับ mobile/pages/remote_page.dart เพื่อให้ clientClose ฯลฯ มองเห็นครบ
// อ้างอิง API จาก remote_page.dart และ input_model.dart ของ fork ที่อัปโหลดมา:
//   gFFI.inputModel.{handleMouse, tap, scroll, inputKey, ctrl/alt/command}
//   bind.sessionInputString, openMonitorInTheSameTab, clientClose

import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common/shared_state.dart';
import 'package:flutter_hbb/common/widgets/toolbar.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/mobile/widgets/floating_mouse.dart';
import 'package:flutter_hbb/mobile/widgets/floating_mouse_widgets.dart';
import 'package:flutter_hbb/mobile/widgets/gesture_help.dart';
import 'package:flutter_hbb/models/chat_model.dart';
import 'package:flutter_keyboard_visibility/flutter_keyboard_visibility.dart';
import 'package:flutter_svg/svg.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import '../../common.dart';
import '../../common/widgets/overlay.dart';
import '../../common/widgets/dialog.dart';
import '../../common/widgets/remote_input.dart';
import '../../models/input_model.dart';
import '../../models/model.dart';
import '../../models/platform_model.dart';
import '../../models/shortcut_model.dart';
import '../../utils/image.dart';
import '../widgets/dialog.dart';
import '../widgets/custom_scale_widget.dart';

class KvmBridge {
  InputModel get input => gFFI.inputModel;
  SessionID get sessionId => gFFI.sessionId;

  /// ขนาดกรอบจอครึ่งบน (อัปเดตจาก KvmControllerPage.onMirrorSize)
  Size mirrorSize = Size.zero;

  /// ตำแหน่งเคอร์เซอร์เสมือน ในพิกัดภาพ (ใช้วาดลูกศรบนจอ)
  final ValueNotifier<Offset?> cursorImg = ValueNotifier<Offset?>(null);

  /// ตำแหน่งเคอร์เซอร์ในพิกัดจอรีโมต (0..กว้าง, 0..สูง ของจอที่เลือก)
  Offset? _cur;

  static const double gain = 1.3; // ความไวทัชแพด

  Rect? get _rect => gFFI.ffiModel.rect;
  ui.Image? get _image => gFFI.imageModel.image;

  /// ตัวคูณย่อภาพให้พอดีกรอบ และ offset ที่ภาพถูกจัดกึ่งกลาง
  _Geom? _geom() {
    final img = _image;
    if (img == null || mirrorSize.isEmpty) return null;
    final iw = img.width.toDouble(), ih = img.height.toDouble();
    final fs = math.min(mirrorSize.width / iw, mirrorSize.height / ih);
    return _Geom(fs, (mirrorSize.width - iw * fs) / 2,
        (mirrorSize.height - ih * fs) / 2, iw, ih);
  }

  Future<void> _sendCur(Rect r, double iw, double ih) async {
    final c = _cur!;
    cursorImg.value = Offset(c.dx * iw / r.width, c.dy * ih / r.height);
    // moveMouse รับพิกัดสัมบูรณ์ในพื้นที่จอรีโมต (บวก left/top ของจอที่เลือก)
    await input.moveMouse(r.left + c.dx, r.top + c.dy);
  }

  /// แตะจอครึ่งบน: ย้ายเคอร์เซอร์ไปจุดนั้น แล้วคลิกซ้าย
  Future<void> tapAbsolute(Offset local) async {
    final r = _rect, g = _geom();
    if (r == null || g == null || r.width <= 0 || r.height <= 0) return;
    final ix = ((local.dx - g.ox) / g.fs).clamp(0.0, g.iw).toDouble();
    final iy = ((local.dy - g.oy) / g.fs).clamp(0.0, g.ih).toDouble();
    _cur = Offset(ix * r.width / g.iw, iy * r.height / g.ih);
    await _sendCur(r, g.iw, g.ih);
    await input.tap(MouseButtons.left);
  }

  /// ทัชแพด: เลื่อนแบบสัมพัทธ์ (หน่วยพิกเซลนิ้ว)
  void moveDelta(double dx, double dy) {
    final r = _rect, g = _geom();
    if (r == null || g == null || r.width <= 0 || r.height <= 0) return;
    _cur ??= Offset(r.width / 2, r.height / 2);
    // พิกเซลนิ้ว -> พิกเซลภาพ -> พิกเซลจอรีโมต
    final rx = dx * gain / g.fs * r.width / g.iw;
    final ry = dy * gain / g.fs * r.height / g.ih;
    _cur = Offset((_cur!.dx + rx).clamp(0.0, r.width - 1).toDouble(),
        (_cur!.dy + ry).clamp(0.0, r.height - 1).toDouble());
    _sendCur(r, g.iw, g.ih);
  }

  void click(bool right) {
    input.tap(right ? MouseButtons.right : MouseButtons.left);
  }

  // ---------- เลื่อนหน้า (แถบ SCROLL) ----------
  double _scrollAcc = 0;
  static const double _scrollStep = 14; // พิกเซลนิ้ว ต่อ 1 notch ของล้อเมาส์

  /// ลากแถบเลื่อน: ลากนิ้วลง = เลื่อนหน้าขึ้น (wheel y เป็นบวก)
  /// สอดคล้องกับ onPointerSignalImage ที่ส่ง y ติดลบเมื่อเลื่อนลง
  void scroll(double dy) {
    _scrollAcc += dy;
    while (_scrollAcc.abs() >= _scrollStep) {
      final dir = _scrollAcc > 0 ? 1 : -1;
      input.scroll(dir);
      _scrollAcc -= dir * _scrollStep;
    }
  }

  // ---------- คีย์บอร์ด ----------

  /// ข้อความจากแป้นพิมพ์ (ทำเหมือน RemotePage เดิม):
  /// 1 ตัวอักษร -> inputKey (รองรับ Ctrl/Alt/Win ที่กดค้างไว้), หลายตัว -> sessionInputString
  void typeText(String s) {
    if (!input.keyboardInputAllowed || s.isEmpty) return;
    if (s.length == 1) {
      final k = s == '\n' ? 'VK_RETURN' : (s == ' ' ? 'VK_SPACE' : s);
      input.inputKey(k);
    } else {
      bind.sessionInputString(sessionId: sessionId, value: s);
    }
  }

  void key(String vk) {
    if (!input.keyboardInputAllowed) return;
    input.inputKey(vk);
  }

  void backspace() => key('VK_BACK');
  void space() => key('VK_SPACE');
  void enter() => key('VK_RETURN');

  /// ปุ่มลัดแบบกดครั้งเดียว: 'Tab', 'Esc'
  void shortcut(String name) {
    switch (name) {
      case 'Tab':
        key('VK_TAB');
        break;
      case 'Esc':
        key('VK_ESCAPE');
        break;
      case 'Left':
        key('VK_LEFT');
        break;
      case 'Right':
        key('VK_RIGHT');
        break;
      case 'Up':
        key('VK_UP');
        break;
      case 'Down':
        key('VK_DOWN');
        break;
      case 'Home':
        key('VK_HOME');
        break;
      case 'End':
        key('VK_END');
        break;
      case 'Del':
        key('VK_DELETE');
        break;
    }
  }

  /// Ctrl / Alt / Win (= command ของ RustDesk) แบบค้างจนกดซ้ำ
  void setModifier(String name, bool on) {
    switch (name) {
      case 'Ctrl':
        input.ctrl = on;
        break;
      case 'Alt':
        input.alt = on;
        break;
      case 'Win':
        input.command = on;
        break;
    }
  }

  // ---------- จอ / ตัดการเชื่อมต่อ ----------

  void switchMonitor(int i) {
    final pi = gFFI.ffiModel.pi;
    if (i == pi.currentDisplay) return;
    _cur = null;
    cursorImg.value = null;
    openMonitorInTheSameTab(i, gFFI, pi);
  }

  void disconnect() => clientClose(sessionId, gFFI);
}

class _Geom {
  final double fs, ox, oy, iw, ih;
  _Geom(this.fs, this.ox, this.oy, this.iw, this.ih);
}
