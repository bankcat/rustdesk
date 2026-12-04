// จุดเชื่อม UI แบบ KVM เข้ากับ core ของ RustDesk
// import ชุดเดียวกับ mobile/pages/remote_page.dart เพื่อให้ clientClose ฯลฯ มองเห็นครบ
// อ้างอิง API จาก remote_page.dart และ input_model.dart ของ fork ที่อัปโหลดมา:
//   gFFI.inputModel.{handleMouse, tap, scroll, inputKey, ctrl/alt/command}
//   bind.sessionInputString, openMonitorInTheSameTab, clientClose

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

  /// เคอร์เซอร์เสมือนของทัชแพด (พิกัดเดียวกับกรอบจอ)
  Offset _cursor = Offset.zero;
  bool _cursorInit = false;

  double _scrollAcc = 0;
  static const double _scrollStep = 14; // พิกเซลนิ้ว ต่อ 1 notch ของล้อเมาส์
  static const double gain = 1.6; // ความไวทัชแพด

  // ---------- เมาส์ ----------

  void _sendMove(Offset p) {
    input.handleMouse(InputModel.getMouseEventMove(), p);
  }

  /// แตะจอครึ่งบน: ย้ายเคอร์เซอร์ไปจุดนั้น แล้วคลิกซ้าย
  void tapAbsolute(Offset local) {
    _cursor = local;
    _cursorInit = true;
    _sendMove(_cursor);
    input.tap(MouseButtons.left);
  }

  /// ทัชแพด: เลื่อนแบบสัมพัทธ์
  void moveDelta(double dx, double dy) {
    if (!_cursorInit) {
      _cursor = Offset(mirrorSize.width / 2, mirrorSize.height / 2);
      _cursorInit = true;
    }
    var next = _cursor + Offset(dx * gain, dy * gain);
    if (mirrorSize != Size.zero) {
      next = Offset(next.dx.clamp(0.0, mirrorSize.width),
          next.dy.clamp(0.0, mirrorSize.height));
    }
    _cursor = next;
    _sendMove(_cursor);
  }

  void click(bool right) {
    input.tap(right ? MouseButtons.right : MouseButtons.left);
  }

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

  void typeText(String s) {
    if (!input.keyboardInputAllowed) return;
    final hasMod = input.ctrl || input.alt || input.command;
    // ถ้ากด Ctrl/Alt/Win ค้างไว้และพิมพ์ตัวอักษร/ตัวเลข ให้ส่งเป็นปุ่ม (เช่น Ctrl+C)
    if (hasMod && RegExp(r'^[a-zA-Z0-9]$').hasMatch(s)) {
      input.inputKey('VK_${s.toUpperCase()}');
      return;
    }
    // ข้อความทั่วไป (รวมภาษาไทย) ส่งเป็นสตริง เหมือนที่ RemotePage ทำกับซอฟต์คีย์บอร์ด
    bind.sessionInputString(sessionId: sessionId, value: s);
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
    openMonitorInTheSameTab(i, gFFI, pi);
  }

  void disconnect() => clientClose(sessionId, gFFI);
}
