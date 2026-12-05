import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../theme.dart';
import 'widgets/lizi_motion.dart';
import 'widgets/paper_chrome.dart';

/// 设置 Nested：保险箱式转盘选并发路数。枢纽叫「线程」。
class LanesPage extends StatefulWidget {
  const LanesPage({
    super.key,
    required this.store,
  });

  final Store store;

  @override
  State<LanesPage> createState() => _LanesPageState();
}

class _LanesPageState extends State<LanesPage> {
  Future<void> _set(int raw) async {
    final w = Store.clampLanes(raw);
    if (w == widget.store.claimLanes) return;
    await widget.store.setClaimLanes(w);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final n = widget.store.claimLanes;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LiziMasthead(
              title: '线程',
              code: 'THREADS / POOL',
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                primary: false,
                padding: EdgeInsets.fromLTRB(
                  16,
                  4,
                  16,
                  LiziTheme.nestedClearance(context),
                ),
                children: [
                  const PaperSection(
                    code: 'LIMIT',
                    title: '并发上限',
                    subtitle:
                        '每一路对应一个账号的完整领取循环。修改后对下一空位生效，不中断进行中的领取。',
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: ThreadWheel(
                      value: n,
                      onChanged: _set,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Card(
                    child: Column(
                      children: [
                        _SpecRow(label: '当前', value: '$n'),
                        Divider(height: 1, color: scheme.outlineVariant),
                        const _SpecRow(label: '上限', value: '20'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpecRow extends StatelessWidget {
  const _SpecRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 保险箱密码锁：外圈滚花，数字贴环转动，12 点固定开锁刻度。
class ThreadWheel extends StatefulWidget {
  const ThreadWheel({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final int value;
  final ValueChanged<int> onChanged;

  static const int slices = Store.maxLanes;
  static const double slice = math.pi * 2 / slices;

  /// 画盘与手势共用的圆心，避免差几像素手感发飘。
  static Offset centerOf(Size size) =>
      Offset(size.width / 2, size.height / 2 + 6);

  @override
  State<ThreadWheel> createState() => _ThreadWheelState();
}

class _ThreadWheelState extends State<ThreadWheel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _snap;
  late Animation<double> _anim;
  double _rotation = 0;
  int _live = 1;
  Offset? _lastLocal;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _live = Store.clampLanes(widget.value);
    _rotation = _rotationFor(_live);
    _snap = AnimationController(
      vsync: this,
      duration: LiziMotion.enter,
    )..addListener(() {
        setState(() => _rotation = _anim.value);
      });
  }

  @override
  void didUpdateWidget(ThreadWheel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = Store.clampLanes(widget.value);
    if (!_dragging && !_snap.isAnimating && next != _live) {
      _live = next;
      _rotation = _nearestEquivalent(_rotation, _rotationFor(next));
    }
  }

  @override
  void dispose() {
    _snap.dispose();
    super.dispose();
  }

  double _rotationFor(int w) => -(Store.clampLanes(w) - 1) * ThreadWheel.slice;

  int _valueFrom(double r) {
    var i = (-r / ThreadWheel.slice).round() % ThreadWheel.slices;
    if (i < 0) i += ThreadWheel.slices;
    return i + 1;
  }

  double _nearestEquivalent(double from, double to) {
    var snapped = to;
    while (snapped - from > math.pi) {
      snapped -= math.pi * 2;
    }
    while (from - snapped > math.pi) {
      snapped += math.pi * 2;
    }
    return snapped;
  }

  void _emit(int w) {
    if (w == _live) return;
    _live = w;
    HapticFeedback.selectionClick();
    widget.onChanged(w);
  }

  void _onDragStart(Offset local) {
    _snap.stop();
    _dragging = true;
    _lastLocal = local;
  }

  void _onDragUpdate(Offset local, Offset center) {
    final prev = _lastLocal;
    if (prev == null) {
      _lastLocal = local;
      return;
    }
    final a0 = math.atan2(prev.dy - center.dy, prev.dx - center.dx);
    final a1 = math.atan2(local.dy - center.dy, local.dx - center.dx);
    var delta = a1 - a0;
    if (delta > math.pi) delta -= math.pi * 2;
    if (delta < -math.pi) delta += math.pi * 2;
    setState(() {
      _rotation += delta;
      _lastLocal = local;
    });
    _emit(_valueFrom(_rotation));
  }

  void _onDragEnd() {
    _dragging = false;
    _lastLocal = null;
    final w = _valueFrom(_rotation);
    _emit(w);
    _animateTo(w);
  }

  void _step(int delta) {
    if (_dragging) return;
    final w = Store.clampLanes(_valueFrom(_rotation) + delta);
    _emit(w);
    _animateTo(w);
  }

  void _animateTo(int w) {
    _snap.stop();
    final target = _nearestEquivalent(_rotation, _rotationFor(w));
    if (!mounted) return;
    if (MediaQuery.disableAnimationsOf(context) ||
        (target - _rotation).abs() < 0.001) {
      setState(() => _rotation = target);
      return;
    }
    _anim = Tween<double>(begin: _rotation, end: target).animate(
      CurvedAnimation(parent: _snap, curve: LiziMotion.settle),
    );
    _snap
      ..duration = LiziMotion.enter
      ..forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final w = _valueFrom(_rotation);
    return LayoutBuilder(
      builder: (context, box) {
        final side = math.min(box.maxWidth, 300.0);
        final size = Size(side, side + 18);
        return Semantics(
          label: '线程轮盘',
          value: '$w 线程',
          increasedValue: '${math.min(w + 1, Store.maxLanes)} 线程',
          decreasedValue: '${math.max(w - 1, 1)} 线程',
          onIncrease: () => _step(1),
          onDecrease: () => _step(-1),
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (d) => _onDragStart(d.localPosition),
              onPanUpdate: (d) {
                _onDragUpdate(d.localPosition, ThreadWheel.centerOf(size));
              },
              onPanEnd: (_) => _onDragEnd(),
              onPanCancel: _onDragEnd,
              child: CustomPaint(
                size: Size(side, side + 18),
                painter: _LockPainter(
                  rotation: _rotation,
                  selected: w,
                  rim: scheme.surfaceContainerHighest,
                  face: scheme.surfaceContainerLow,
                  hub: scheme.surface,
                  accent: scheme.primary,
                  ink: scheme.onSurface,
                  muted: scheme.onSurfaceVariant,
                  hairline: scheme.outlineVariant,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LockPainter extends CustomPainter {
  const _LockPainter({
    required this.rotation,
    required this.selected,
    required this.rim,
    required this.face,
    required this.hub,
    required this.accent,
    required this.ink,
    required this.muted,
    required this.hairline,
  });

  final double rotation;
  final int selected;
  final Color rim;
  final Color face;
  final Color hub;
  final Color accent;
  final Color ink;
  final Color muted;
  final Color hairline;

  static const int knurls = 72;

  @override
  void paint(Canvas canvas, Size size) {
    final center = ThreadWheel.centerOf(size);
    final outer = size.width / 2 - 14;
    final knurlInner = outer - 9;
    final faceR = knurlInner - 1.5;
    final numberR = faceR * 0.78;
    final hubR = faceR * 0.46;
    const slice = ThreadWheel.slice;
    const n = ThreadWheel.slices;

    canvas.drawCircle(
      center,
      outer,
      Paint()
        ..color = rim
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );

    final knurlFill = Paint()
      ..color = face
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    for (var i = 0; i < knurls; i++) {
      final a0 = rotation + i * math.pi * 2 / knurls;
      final a1 = rotation + (i + 0.55) * math.pi * 2 / knurls;
      final path = Path()
        ..moveTo(
          center.dx + knurlInner * math.cos(a0),
          center.dy + knurlInner * math.sin(a0),
        )
        ..lineTo(
          center.dx + outer * math.cos(a0),
          center.dy + outer * math.sin(a0),
        )
        ..lineTo(
          center.dx + outer * math.cos(a1),
          center.dy + outer * math.sin(a1),
        )
        ..lineTo(
          center.dx + knurlInner * math.cos(a1),
          center.dy + knurlInner * math.sin(a1),
        )
        ..close();
      canvas.drawPath(path, knurlFill);
    }

    canvas.drawCircle(
      center,
      outer,
      Paint()
        ..color = hairline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..isAntiAlias = true,
    );
    canvas.drawCircle(
      center,
      knurlInner,
      Paint()
        ..color = hairline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..isAntiAlias = true,
    );

    canvas.drawCircle(
      center,
      faceR,
      Paint()
        ..color = face
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
    canvas.drawCircle(
      center,
      faceR,
      Paint()
        ..color = hairline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..isAntiAlias = true,
    );

    final tick = Paint()
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + rotation + i * slice;
      final on = i == selected - 1;
      final c = math.cos(a);
      final s = math.sin(a);
      tick
        ..color = on ? ink : hairline
        ..strokeWidth = on ? 1.8 : 1;
      canvas.drawLine(
        Offset(center.dx + (faceR - 3) * c, center.dy + (faceR - 3) * s),
        Offset(
          center.dx + (faceR - (on ? 14 : 8)) * c,
          center.dy + (faceR - (on ? 14 : 8)) * s,
        ),
        tick,
      );
    }

    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + rotation + i * slice;
      final on = i == selected - 1;
      final pos = Offset(
        center.dx + numberR * math.cos(a),
        center.dy + numberR * math.sin(a),
      );
      final tp = TextPainter(
        text: TextSpan(
          text: '${i + 1}',
          style: TextStyle(
            fontSize: on ? 13 : 11,
            fontWeight: on ? FontWeight.w700 : FontWeight.w500,
            color: on ? ink : muted,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(a + math.pi / 2);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }

    canvas.drawCircle(
      center,
      hubR,
      Paint()
        ..color = hub
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
    canvas.drawCircle(
      center,
      hubR,
      Paint()
        ..color = hairline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..isAntiAlias = true,
    );

    final valueTp = TextPainter(
      text: TextSpan(
        children: [
          TextSpan(
            text: '$selected\n',
            style: TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.w800,
              letterSpacing: selected >= 10 ? -1.6 : -0.6,
              height: 1.02,
              color: ink,
            ),
          ),
          TextSpan(
            text: '路',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              letterSpacing: 2.4,
              color: muted,
            ),
          ),
        ],
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(minWidth: hubR, maxWidth: hubR * 1.8);
    valueTp.paint(
      canvas,
      Offset(
        center.dx - valueTp.width / 2,
        center.dy - valueTp.height / 2 + 4,
      ),
    );

    // 12 点固定开锁刻度，不跟盘转。
    final tipY = center.dy - outer - 1;
    final index = Path()
      ..moveTo(center.dx, tipY + 13)
      ..lineTo(center.dx - 6, tipY)
      ..lineTo(center.dx + 6, tipY)
      ..close();
    canvas.drawPath(
      index,
      Paint()
        ..color = accent
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(covariant _LockPainter old) {
    return old.rotation != rotation ||
        old.selected != selected ||
        old.rim != rim ||
        old.face != face ||
        old.hub != hub ||
        old.accent != accent ||
        old.ink != ink ||
        old.muted != muted ||
        old.hairline != hairline;
  }
}
