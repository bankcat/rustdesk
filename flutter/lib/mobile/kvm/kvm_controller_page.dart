import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'kvm_theme.dart';

/// หน้าที่ 2: แบ่งจอ 50/50
///  - ครึ่งบน  = จอคอมที่ส่งมา (แตะเพื่อย้ายเคอร์เซอร์/คลิก)
///  - ครึ่งล่าง = ทัชแพด หรือ แป้นพิมพ์เต็ม (สลับด้วยแท็บ)
/// UI ล้วน ๆ: ทุกการกระทำส่งออกผ่าน callback (ดู kvm_bridge.dart)
class KvmControllerPage extends StatefulWidget {
  final String pcName;
  final String route; // WAN / LAN
  final Widget mirror; // วิดีโอรีโมต (เช่น ImagePaint ของ RustDesk)
  final int monitorCount;
  final int activeMonitor; // 0-based
  final ValueChanged<int> onSwitchMonitor;
  final VoidCallback onDisconnect;

  final void Function(double dx, double dy) onMoveDelta; // ทัชแพด (พิกเซล)
  final void Function(Offset local, Size size) onTapAbsolute; // แตะจอครึ่งบน (พิกเซลในกรอบจอ)
  final void Function(Size size)? onMirrorSize; // ขนาดกรอบจอ (ใช้กับทัชแพด)
  final void Function(ScaleStartDetails)? onMirrorScaleStart; // ถ่างนิ้วซูม
  final void Function(ScaleUpdateDetails)? onMirrorScaleUpdate;
  final ValueListenable<double>? zoomListenable; // ค่าซูมปัจจุบัน (แสดงบนแถบ)
  final VoidCallback? onResetZoom;
  final void Function(bool right) onClick;
  final void Function(double dy) onScroll;
  final void Function(String text) onType;
  final VoidCallback onBackspace, onSpace, onEnter;
  final void Function(String shortcut) onShortcut; // Tab / Esc / ลูกศร ...
  /// สร้างช่องรับข้อความที่เรียกแป้นพิมพ์ระบบ (สร้างตอนเข้าโหมดแป้นพิมพ์ระบบ)
  final Widget Function(BuildContext context)? systemKeyboardBuilder;
  final void Function(String name, bool on) onModifier; // Ctrl / Alt / Win

  const KvmControllerPage({
    super.key,
    required this.pcName,
    required this.mirror,
    required this.onSwitchMonitor,
    required this.onDisconnect,
    required this.onMoveDelta,
    required this.onTapAbsolute,
    required this.onClick,
    required this.onScroll,
    required this.onType,
    required this.onBackspace,
    required this.onSpace,
    required this.onEnter,
    required this.onShortcut,
    required this.onModifier,
    this.onMirrorSize,
    this.onMirrorScaleStart,
    this.onMirrorScaleUpdate,
    this.zoomListenable,
    this.onResetZoom,
    this.systemKeyboardBuilder,
    this.route = 'WAN',
    this.monitorCount = 1,
    this.activeMonitor = 0,
  });

  @override
  State<KvmControllerPage> createState() => _KvmControllerPageState();
}

class _KvmControllerPageState extends State<KvmControllerPage> {
  bool keyboardMode = false;
  bool customKb = false; // false = แป้นพิมพ์ของระบบมือถือ, true = แป้นพิมพ์ในแอป
  int _sinkGen = 0; // เปลี่ยนค่าเพื่อเรียกแป้นพิมพ์ระบบขึ้นมาใหม่

  bool get _systemKb =>
      keyboardMode && !customKb && widget.systemKeyboardBuilder != null;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Kvm.theme(),
      child: Scaffold(
        backgroundColor: Kvm.chassis,
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          child: Stack(children: [
            Column(children: [
              _header(),
              Expanded(child: _mirrorHalf()), // 50%
              Expanded(child: _bottomHalf()), // 50%
            ]),
            // แถบปุ่มพิเศษ ติดอยู่เหนือแป้นพิมพ์ของระบบ
            if (_systemKb)
              Positioned(
                left: 0,
                right: 0,
                bottom: MediaQuery.of(context).viewInsets.bottom,
                child: _KvmAccessoryBar(
                  key: ValueKey('acc$_sinkGen'),
                  onShortcut: widget.onShortcut,
                  onModifier: widget.onModifier,
                  onBackspace: widget.onBackspace,
                  onEnter: widget.onEnter,
                  onReopen: () => setState(() => _sinkGen++),
                  onFullKeyboard: () => setState(() => customKb = true),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _header() => Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: const BoxDecoration(
            color: Kvm.surface,
            border: Border(bottom: BorderSide(color: Kvm.hairline))),
        child: Row(children: [
          Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                  color: Kvm.online,
                  shape: BoxShape.circle,
                  boxShadow: Kvm.onlineGlow)),
          const SizedBox(width: 8),
          Flexible(
              child: Text(widget.pcName,
                  overflow: TextOverflow.ellipsis,
                  style: Kvm.t(12, w: FontWeight.w600))),
          const SizedBox(width: 6),
          Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: Kvm.box(bg: Kvm.pad),
              child: Text(widget.route, style: Kvm.t(9, color: Kvm.online))),
          const Spacer(),
          for (var i = 0; i < widget.monitorCount; i++) ...[
            _chipBtn(i == 0 ? 'จอ 1 (หลัก)' : 'จอ ${i + 1}',
                i == widget.activeMonitor, () => widget.onSwitchMonitor(i)),
            const SizedBox(width: 4),
          ],
          _chipBtn('ตัดการเชื่อมต่อ', false, widget.onDisconnect),
        ]),
      );

  Widget _chipBtn(String s, bool on, VoidCallback f) => GestureDetector(
        onTap: f,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
              color: on ? Kvm.amber.withOpacity(.15) : Kvm.pad,
              border: Border.all(color: on ? Kvm.amber : Kvm.hairline)),
          child: Text(s,
              style: Kvm.t(10, color: on ? Kvm.ink : Kvm.muted)),
        ),
      );

  // ---------------- ครึ่งบน: จอคอม ----------------
  Widget _mirrorHalf() => Container(
        decoration: const BoxDecoration(
            color: Kvm.pad,
            border: Border(bottom: BorderSide(color: Kvm.hairline))),
        child: Column(children: [
          Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: const BoxDecoration(
                color: Kvm.surface,
                border: Border(bottom: BorderSide(color: Kvm.hairline))),
            child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                      'กำลังแสดง: ${widget.activeMonitor == 0 ? 'จอ 1 (หลัก)' : 'จอ ${widget.activeMonitor + 1}'}',
                      style: Kvm.t(10, color: Kvm.amber)),
                  if (widget.zoomListenable != null)
                    ValueListenableBuilder<double>(
                      valueListenable: widget.zoomListenable!,
                      builder: (_, z, __) => GestureDetector(
                        onTap: widget.onResetZoom,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 1),
                          decoration: BoxDecoration(
                              color: z > 1.01
                                  ? Kvm.amber.withOpacity(.15)
                                  : Kvm.pad,
                              border: Border.all(
                                  color: z > 1.01 ? Kvm.amber : Kvm.hairline)),
                          child: Text(
                              z > 1.01
                                  ? 'ซูม ${z.toStringAsFixed(1)}x · แตะรีเซ็ต'
                                  : 'ถ่างนิ้วเพื่อซูม',
                              style: Kvm.t(10,
                                  color: z > 1.01 ? Kvm.ink : Kvm.dim)),
                        ),
                      ),
                    ),
                  Text('RELAY', style: Kvm.t(10, color: Kvm.online)),
                ]),
          ),
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(8),
              decoration:
                  Kvm.box(bg: const Color(0xFF101013), border: Kvm.hairlineStrong),
              child: LayoutBuilder(
                builder: (ctx, c) {
                  final size = Size(c.maxWidth, c.maxHeight);
                  WidgetsBinding.instance.addPostFrameCallback(
                      (_) => widget.onMirrorSize?.call(size));
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (d) =>
                        widget.onTapAbsolute(d.localPosition, size),
                    onScaleStart: widget.onMirrorScaleStart,
                    onScaleUpdate: widget.onMirrorScaleUpdate,
                    child: ClipRect(child: widget.mirror),
                  );
                },
              ),
            ),
          ),
        ]),
      );

  // ---------------- ครึ่งล่าง: ทัชแพด / แป้นพิมพ์ ----------------
  Widget _bottomHalf() => Column(children: [
        Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: const BoxDecoration(
              color: Kvm.surface,
              border: Border(bottom: BorderSide(color: Kvm.hairline))),
          child: Row(children: [
            Expanded(child: _tab('ทัชแพด', !keyboardMode, () {
              setState(() => keyboardMode = false);
            })),
            const SizedBox(width: 6),
            Expanded(child: _tab('แป้นพิมพ์', keyboardMode, () {
              setState(() {
                keyboardMode = true;
                customKb = false;
                _sinkGen++;
              });
            })),
          ]),
        ),
        Expanded(
            child: _systemKb
                ? Container(
                    key: ValueKey('sink$_sinkGen'),
                    color: Kvm.pad,
                    alignment: Alignment.topCenter,
                    padding: const EdgeInsets.all(14),
                    child: Column(children: [
                      Text('พิมพ์ด้วยแป้นพิมพ์ของมือถือ ข้อความจะถูกส่งไปที่คอมทันที',
                          textAlign: TextAlign.center,
                          style: Kvm.t(11, color: Kvm.dim)),
                      widget.systemKeyboardBuilder!(context),
                    ]),
                  )
                : keyboardMode
                ? _KvmKeyboard(
                    onSystem: widget.systemKeyboardBuilder == null
                        ? null
                        : () => setState(() {
                              customKb = false;
                              _sinkGen++;
                            }),
                    onType: widget.onType,
                    onBackspace: widget.onBackspace,
                    onSpace: widget.onSpace,
                    onEnter: widget.onEnter,
                    onShortcut: widget.onShortcut,
                    onModifier: widget.onModifier,
                    onBack: () => setState(() => keyboardMode = false))
                : _KvmTouchpad(
                    onMoveDelta: widget.onMoveDelta,
                    onClick: widget.onClick,
                    onScroll: widget.onScroll)),
      ]);

  Widget _tab(String s, bool on, VoidCallback f) => GestureDetector(
        onTap: f,
        child: Container(
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: on ? Kvm.amber.withOpacity(.15) : Kvm.pad,
              border: Border.all(color: on ? Kvm.amber : Kvm.hairline)),
          child: Text(s,
              style: Kvm.t(12,
                  color: on ? Kvm.ink : Kvm.muted,
                  w: FontWeight.w600,
                  ls: 1)),
        ),
      );
}

// =====================================================================
// ทัชแพด: ลาก 1 นิ้ว = ย้าย, แตะ 1 นิ้ว = คลิกซ้าย, แตะ 2 นิ้ว = คลิกขวา
// แถบขวา = เลื่อนขึ้น-ลง, ปุ่มล่าง = LMB / RMB
// =====================================================================
class _KvmTouchpad extends StatefulWidget {
  final void Function(double, double) onMoveDelta;
  final void Function(bool right) onClick;
  final void Function(double) onScroll;
  const _KvmTouchpad(
      {required this.onMoveDelta,
      required this.onClick,
      required this.onScroll});
  @override
  State<_KvmTouchpad> createState() => _KvmTouchpadState();
}

class _KvmTouchpadState extends State<_KvmTouchpad> {
  final Map<int, Offset> _pointers = {};
  int _maxFingers = 0;
  double _travel = 0;
  DateTime _downAt = DateTime.now();
  Offset? _ring;

  void _down(PointerDownEvent e) {
    if (_pointers.isEmpty) {
      _maxFingers = 0;
      _travel = 0;
      _downAt = DateTime.now();
    }
    _pointers[e.pointer] = e.localPosition;
    _maxFingers = _pointers.length > _maxFingers ? _pointers.length : _maxFingers;
    setState(() => _ring = e.localPosition);
  }

  void _move(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.localPosition;
    _travel += e.delta.distance;
    if (_pointers.length == 1) widget.onMoveDelta(e.delta.dx, e.delta.dy);
    setState(() => _ring = e.localPosition);
  }

  void _up(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.isEmpty) {
      final quick =
          DateTime.now().difference(_downAt).inMilliseconds < 250 && _travel < 10;
      if (quick) widget.onClick(_maxFingers >= 2);
      setState(() => _ring = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(children: [
        Expanded(
          child: Row(children: [
            Expanded(
              child: Listener(
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: _up,
                onPointerCancel: _up,
                child: Container(
                  decoration: Kvm.box(bg: Kvm.pad, border: Kvm.hairlineStrong),
                  padding: const EdgeInsets.all(10),
                  child: Stack(children: [
                    CustomPaint(painter: _GridPainter(), size: Size.infinite),
                    Align(
                        alignment: Alignment.topLeft,
                        child: Text('TRACKPAD // 1-FINGER DRAG',
                            style: Kvm.t(10, color: Kvm.dim))),
                    Center(
                        child: Text(
                            'ลากเลื่อนเคอร์เซอร์ · แตะ 1 นิ้วคลิกซ้าย · แตะ 2 นิ้วคลิกขวา',
                            textAlign: TextAlign.center,
                            style: Kvm.t(11, color: Kvm.dim))),
                    Align(
                        alignment: Alignment.bottomLeft,
                        child: Text('1-TAP: LMB',
                            style: Kvm.t(10, color: Kvm.dim))),
                    Align(
                        alignment: Alignment.bottomRight,
                        child: Text('2-TAP: RMB',
                            style: Kvm.t(10, color: Kvm.dim))),
                    if (_ring != null)
                      Positioned(
                        left: _ring!.dx - 26,
                        top: _ring!.dy - 26,
                        child: IgnorePointer(
                          child: Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Kvm.amber.withOpacity(.15),
                                  border: Border.all(color: Kvm.amber))),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // แถบเลื่อนขวา
            GestureDetector(
              onVerticalDragUpdate: (d) => widget.onScroll(d.delta.dy),
              child: Container(
                width: 36,
                decoration: Kvm.box(bg: Kvm.pad, border: Kvm.hairlineStrong),
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('▲', style: Kvm.t(9, color: Kvm.dim)),
                      RotatedBox(
                          quarterTurns: 1,
                          child: Text('SCROLL',
                              style: Kvm.t(9, color: Kvm.muted))),
                      Text('▼', style: Kvm.t(9, color: Kvm.dim)),
                    ]),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 36,
          child: Row(children: [
            Expanded(
                child: KvmButton(
                    onTap: () => widget.onClick(false),
                    child: const Text('คลิกซ้าย (LMB)'))),
            const SizedBox(width: 8),
            Expanded(
                child: KvmButton(
                    onTap: () => widget.onClick(true),
                    child: const Text('คลิกขวา (RMB)'))),
          ]),
        ),
      ]),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x06FFFFFF)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 28) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (double y = 0; y < size.height; y += 28) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// =====================================================================
// แป้นพิมพ์เต็ม ไทย/EN + SHIFT + ปุ่มลัด (แทนที่ทัชแพดทั้งหมด)
// =====================================================================
const _kb = {
  'th': {
    false: [
      ['๑', '๒', '๓', '๔', '๕', '๖', '๗', '๘', '๙', '๐'],
      ['ๆ', 'ไ', 'ำ', 'พ', 'ะ', 'ั', 'ี', 'ร', 'น', 'ย', 'บ', 'ล'],
      ['ฟ', 'ห', 'ก', 'ด', 'เ', '้', '่', 'า', 'ส', 'ว', 'ง', 'ผ', 'ป'],
      ['แ', 'ิ', 'ื', 'ท', 'ม', 'ใ', 'ฝ', 'อ', 'ู', 'ฎ', 'ฆ'],
    ],
    true: [
      ['+', '๑', '๒', '๓', 'ู', '฿', '๕', '๖', '๗', '๘'],
      ['ๆ', 'ฎ', 'ฑ', 'ธ', 'ํ', '๊', 'ณ', 'ฯ', 'ญ', 'ฐ', ',', 'ฅ'],
      ['ฤ', 'ฆ', 'ฏ', 'โ', 'ฌ', '็', '๋', 'ษ', 'ศ', 'ซ', '.', 'ญ'],
      ['(', 'ฉ', 'ฮ', 'ฺ', '์', '?', 'ฒ', 'ฬ', 'ฦ', 'ภ', 'ถ'],
    ],
  },
  'en': {
    false: [
      ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'],
      ['q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p'],
      ['a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l'],
      ['z', 'x', 'c', 'v', 'b', 'n', 'm', ',', '.'],
    ],
    true: [
      ['!', '@', '#', r'$', '%', '^', '&', '*', '(', ')'],
      ['Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P'],
      ['A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L'],
      ['Z', 'X', 'C', 'V', 'B', 'N', 'M', '<', '>'],
    ],
  },
};

class _KvmKeyboard extends StatefulWidget {
  final void Function(String) onType, onShortcut;
  final void Function(String, bool) onModifier;
  final VoidCallback onBackspace, onSpace, onEnter, onBack;
  final VoidCallback? onSystem; // สลับกลับไปใช้แป้นพิมพ์ของระบบมือถือ
  const _KvmKeyboard(
      {this.onSystem,
      required this.onType,
      required this.onShortcut,
      required this.onModifier,
      required this.onBackspace,
      required this.onSpace,
      required this.onEnter,
      required this.onBack});
  @override
  State<_KvmKeyboard> createState() => _KvmKeyboardState();
}

class _KvmKeyboardState extends State<_KvmKeyboard> {
  String lang = 'th';
  bool shift = false;
  final Set<String> mods = {};

  void _toggleMod(String n) {
    setState(() {
      final on = !mods.contains(n);
      on ? mods.add(n) : mods.remove(n);
      widget.onModifier(n, on);
    });
  }

  @override
  void dispose() {
    // ปล่อย modifier ที่ค้างอยู่ตอนออกจากโหมดแป้นพิมพ์
    for (final n in mods) {
      widget.onModifier(n, false);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _kb[lang]![shift]!;
    return Container(
      color: Kvm.pad,
      padding: const EdgeInsets.all(6),
      child: Column(children: [
        SizedBox(
          height: 28,
          child: Row(children: [
            Expanded(
              child: ListView(scrollDirection: Axis.horizontal, children: [
                _mod(null, () => setState(() {
                      lang = lang == 'th' ? 'en' : 'th';
                      shift = false;
                    }),
                    child: Text.rich(TextSpan(style: Kvm.t(10, w: FontWeight.w600), children: [
                      TextSpan(
                          text: lang == 'th' ? 'ไทย' : 'EN',
                          style: const TextStyle(color: Kvm.amber)),
                      TextSpan(text: lang == 'th' ? ' / EN' : ' / ไทย'),
                    ]))),
                _mod('SHIFT', () => setState(() => shift = !shift), on: shift),
                _mod('Win', () => _toggleMod('Win'), on: mods.contains('Win')),
                _mod('Ctrl', () => _toggleMod('Ctrl'), on: mods.contains('Ctrl')),
                _mod('Alt', () => _toggleMod('Alt'), on: mods.contains('Alt')),
                _mod('Tab', () => widget.onShortcut('Tab')),
                _mod('Esc', () => widget.onShortcut('Esc')),
                if (widget.onSystem != null)
                  _mod('แป้นพิมพ์ระบบ', widget.onSystem!),
              ]),
            ),
            const SizedBox(width: 4),
            GestureDetector(
              onTap: widget.onBack,
              child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  alignment: Alignment.center,
                  decoration: Kvm.box(border: Kvm.hairlineStrong),
                  child: Text('กลับทัชแพด', style: Kvm.t(10))),
            ),
          ]),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Column(children: [
            for (final row in rows)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(children: [
                    for (final k in row)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: _key(k, () {
                            widget.onType(k);
                            if (shift) setState(() => shift = false);
                          }),
                        ),
                      ),
                  ]),
                ),
              ),
          ]),
        ),
        SizedBox(
          height: 32,
          child: Row(children: [
            Expanded(flex: 3, child: _key('⌫ ลบ', widget.onBackspace)),
            const SizedBox(width: 4),
            Expanded(
                flex: 6,
                child: _key('SPACEBAR', widget.onSpace, color: Kvm.muted)),
            const SizedBox(width: 4),
            Expanded(
                flex: 3,
                child: GestureDetector(
                  onTap: widget.onEnter,
                  child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: Kvm.amber.withOpacity(.2),
                          border: Border.all(color: Kvm.amber)),
                      child: Text('ENTER ↵',
                          style: Kvm.t(11, w: FontWeight.w600))),
                )),
          ]),
        ),
      ]),
    );
  }

  Widget _mod(String? label, VoidCallback f,
          {bool on = false, Widget? child}) =>
      Padding(
        padding: const EdgeInsets.only(right: 4),
        child: GestureDetector(
          onTap: f,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: on ? Kvm.amber.withOpacity(.2) : const Color(0xFF161619),
                border: Border.all(color: on ? Kvm.amber : const Color(0xFF27272D))),
            child: child ?? Text(label!, style: Kvm.t(10)),
          ),
        ),
      );

  Widget _key(String s, VoidCallback f, {Color color = Kvm.ink}) =>
      _KeyCap(label: s, onTap: f, color: color);
}

class _KeyCap extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  final Color color;
  const _KeyCap({required this.label, required this.onTap, required this.color});
  @override
  State<_KeyCap> createState() => _KeyCapState();
}

class _KeyCapState extends State<_KeyCap> {
  bool down = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTapDown: (_) => setState(() => down = true),
        onTapCancel: () => setState(() => down = false),
        onTapUp: (_) => setState(() => down = false),
        onTap: widget.onTap,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: down ? const Color(0xFF26262D) : const Color(0xFF161619),
            border: Border(
              top: BorderSide(color: down ? Kvm.amber : const Color(0xFF27272D)),
              left: BorderSide(color: down ? Kvm.amber : const Color(0xFF27272D)),
              right: BorderSide(color: down ? Kvm.amber : const Color(0xFF27272D)),
              bottom: BorderSide(
                  color: down ? Kvm.amber : const Color(0xFF09090B), width: 2),
            ),
          ),
          child: Text(widget.label, style: Kvm.t(12, color: widget.color)),
        ),
      );
}

// =====================================================================
// แถบปุ่มพิเศษเหนือแป้นพิมพ์ระบบ: Win/Ctrl/Alt (ค้าง) + Tab Esc ลบ Enter ลูกศร ฯลฯ
// =====================================================================
class _KvmAccessoryBar extends StatefulWidget {
  final void Function(String) onShortcut;
  final void Function(String, bool) onModifier;
  final VoidCallback onBackspace, onEnter, onReopen, onFullKeyboard;
  const _KvmAccessoryBar(
      {super.key,
      required this.onShortcut,
      required this.onModifier,
      required this.onBackspace,
      required this.onEnter,
      required this.onReopen,
      required this.onFullKeyboard});
  @override
  State<_KvmAccessoryBar> createState() => _KvmAccessoryBarState();
}

class _KvmAccessoryBarState extends State<_KvmAccessoryBar> {
  final Set<String> mods = {};

  void _toggle(String n) {
    setState(() {
      final on = !mods.contains(n);
      on ? mods.add(n) : mods.remove(n);
      widget.onModifier(n, on);
    });
  }

  @override
  void dispose() {
    for (final n in mods) {
      widget.onModifier(n, false);
    }
    super.dispose();
  }

  Widget _chip(String label, VoidCallback f, {bool on = false}) => Padding(
        padding: const EdgeInsets.only(right: 4),
        child: GestureDetector(
          onTap: f,
          child: Container(
            constraints: const BoxConstraints(minWidth: 40),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: on ? Kvm.amber.withOpacity(.2) : const Color(0xFF161619),
                border: Border.all(
                    color: on ? Kvm.amber : const Color(0xFF27272D))),
            child: Text(label, style: Kvm.t(12)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: const BoxDecoration(
          color: Kvm.surface,
          border: Border(top: BorderSide(color: Kvm.hairlineStrong))),
      child: ListView(scrollDirection: Axis.horizontal, children: [
        _chip('Win', () => _toggle('Win'), on: mods.contains('Win')),
        _chip('Ctrl', () => _toggle('Ctrl'), on: mods.contains('Ctrl')),
        _chip('Alt', () => _toggle('Alt'), on: mods.contains('Alt')),
        _chip('Tab', () => widget.onShortcut('Tab')),
        _chip('Esc', () => widget.onShortcut('Esc')),
        _chip('⌫', widget.onBackspace),
        _chip('Enter ↵', widget.onEnter),
        _chip('←', () => widget.onShortcut('Left')),
        _chip('↑', () => widget.onShortcut('Up')),
        _chip('↓', () => widget.onShortcut('Down')),
        _chip('→', () => widget.onShortcut('Right')),
        _chip('Home', () => widget.onShortcut('Home')),
        _chip('End', () => widget.onShortcut('End')),
        _chip('Del', () => widget.onShortcut('Del')),
        _chip('เปิดแป้นพิมพ์', widget.onReopen),
        _chip('แบบเต็ม', widget.onFullKeyboard),
      ]),
    );
  }
}
