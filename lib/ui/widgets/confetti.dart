import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'heatmap.dart';
import 'lizi_motion.dart';

/// 从 [origin]（全局坐标）绽放莫奈色星芒与细腻纸箔。
/// 显式使用 [AnimationBehavior.preserve] + [Positioned.fill]，确保在 Android 16
/// 高刷机或系统缩放为 0x 时仍稳定绽放，播放完毕后自动卸载 Overlay 零残留。
void burstConfetti(BuildContext context, Offset origin) {
  if (LiziMotion.reducedOf(context)) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final palette = PaletteScope.of(context);
  final scheme = Theme.of(context).colorScheme;
  final colors = [
    palette.seed,
    scheme.primary,
    palette.heat2,
    palette.heat1,
    scheme.tertiary,
    palette.swatches.last,
    scheme.brightness == Brightness.dark
        ? const Color(0xFFFFF4E0)
        : scheme.surfaceContainerLowest,
  ];
  final overlayBox = overlay.context.findRenderObject();
  final resolvedOrigin =
      overlayBox is RenderBox ? overlayBox.globalToLocal(origin) : origin;

  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) {
      return Positioned.fill(
        child: _ConfettiLayer(
          origin: resolvedOrigin,
          colors: colors,
          ringColor: scheme.primary,
          onDone: () {
            if (entry.mounted) entry.remove();
          },
        ),
      );
    },
  );
  overlay.insert(entry);
}

class _ConfettiLayer extends StatefulWidget {
  const _ConfettiLayer({
    required this.origin,
    required this.colors,
    required this.ringColor,
    required this.onDone,
  });

  final Offset origin;
  final List<Color> colors;
  final Color ringColor;
  final VoidCallback onDone;

  @override
  State<_ConfettiLayer> createState() => _ConfettiLayerState();
}

class _ConfettiLayerState extends State<_ConfettiLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final List<_Bit> _bits;

  @override
  void initState() {
    super.initState();
    final rng = math.Random();
    final c = widget.colors;
    _bits = [
      for (var i = 0; i < 42; i++)
        _Bit(
          angle: -math.pi * 0.08 - rng.nextDouble() * math.pi * 0.84,
          speed: 145 + rng.nextDouble() * 255,
          spin: (rng.nextDouble() - 0.5) * 8.5,
          size: 5.0 + rng.nextDouble() * 6.0,
          color: c[rng.nextInt(c.length)],
          star: i % 3 == 0,
        ),
    ];
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 960),
      animationBehavior: AnimationBehavior.preserve,
    )..forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          return CustomPaint(
            size: Size.infinite,
            painter: _ConfettiPainter(
              origin: widget.origin,
              bits: _bits,
              ringColor: widget.ringColor,
              t: _ctrl.value,
            ),
          );
        },
      ),
    );
  }
}

class _Bit {
  const _Bit({
    required this.angle,
    required this.speed,
    required this.spin,
    required this.size,
    required this.color,
    required this.star,
  });

  final double angle;
  final double speed;
  final double spin;
  final double size;
  final Color color;
  final bool star;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter({
    required this.origin,
    required this.bits,
    required this.ringColor,
    required this.t,
  });

  final Offset origin;
  final List<_Bit> bits;
  final Color ringColor;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    // 1. 双层扩散莫奈雾光环
    if (t < 0.70) {
      final rt = Curves.easeOutCubic.transform((t / 0.70).clamp(0.0, 1.0));
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4 * (1 - rt)
        ..color = ringColor.withValues(alpha: (1 - rt) * 0.58);
      canvas.drawCircle(origin, 14 + rt * 88, ringPaint);
      if (t > 0.08) {
        final rt2 =
            Curves.easeOutCubic.transform(((t - 0.08) / 0.62).clamp(0.0, 1.0));
        final innerPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6 * (1 - rt2)
          ..color = ringColor.withValues(alpha: (1 - rt2) * 0.36);
        canvas.drawCircle(origin, 10 + rt2 * 56, innerPaint);
      }
    }

    // 2. 四芒星芒与纸箔粒子
    const gravity = 460.0;
    final fade = t < 0.55 ? 1.0 : ((1 - t) / 0.45).clamp(0.0, 1.0);
    for (final b in bits) {
      final dx = math.cos(b.angle) * b.speed * t * (1 - t * 0.25);
      final dy = math.sin(b.angle) * b.speed * t + 0.5 * gravity * t * t;
      final p = Paint()..color = b.color.withValues(alpha: fade * 0.92);
      canvas.save();
      canvas.translate(origin.dx + dx, origin.dy + dy);
      canvas.rotate(b.spin * t);
      if (b.star) {
        final s = b.size * 0.78;
        final path = Path()
          ..moveTo(0, -s)
          ..quadraticBezierTo(0, 0, s, 0)
          ..quadraticBezierTo(0, 0, 0, s)
          ..quadraticBezierTo(0, 0, -s, 0)
          ..quadraticBezierTo(0, 0, 0, -s)
          ..close();
        canvas.drawPath(path, p);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: b.size,
              height: b.size * 0.55,
            ),
            const Radius.circular(1.4),
          ),
          p,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

/// 满 3/3 或操作成功时画一只勾，线自己走完一遍，不留常量动画。
class CheckDraw extends StatefulWidget {
  const CheckDraw({
    super.key,
    required this.color,
    this.size = 18,
  });

  final Color color;
  final double size;

  @override
  State<CheckDraw> createState() => _CheckDrawState();
}

class _CheckDrawState extends State<CheckDraw>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: LiziMotion.enter,
      animationBehavior: AnimationBehavior.preserve,
    )..forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final skip = LiziMotion.reducedOf(context);
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final v = skip ? 1.0 : LiziMotion.settle.transform(_ctrl.value);
        return CustomPaint(
          size: Size.square(widget.size),
          painter: _CheckPainter(color: widget.color, progress: v),
        );
      },
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter({required this.color, required this.progress});

  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final a = Offset(size.width * 0.22, size.height * 0.52);
    final b = Offset(size.width * 0.44, size.height * 0.72);
    final c = Offset(size.width * 0.80, size.height * 0.30);
    final path = Path()..moveTo(a.dx, a.dy);
    if (progress <= 0.4) {
      final f = progress / 0.4;
      path.lineTo(a.dx + (b.dx - a.dx) * f, a.dy + (b.dy - a.dy) * f);
    } else {
      path.lineTo(b.dx, b.dy);
      final f = ((progress - 0.4) / 0.6).clamp(0.0, 1.0);
      path.lineTo(b.dx + (c.dx - b.dx) * f, b.dy + (c.dy - b.dy) * f);
    }
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.progress != progress || old.color != color;
}

/// 进度条带平滑追赶，数字变化时带滚轮过渡。
class SmoothCount extends StatelessWidget {
  const SmoothCount({
    super.key,
    required this.value,
    this.style,
  });

  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return PreservedSwitcher(
      duration: LiziMotion.enter,
      curve: LiziMotion.settle,
      slideBegin: const Offset(0, 0.25),
      child: Text('$value', key: ValueKey(value), style: style),
    );
  }
}

/// 空状态占位图：淡画一只栗子轮廓，无重线条。
class ChestnutSketch extends StatelessWidget {
  const ChestnutSketch({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.45);
    return CustomPaint(
      size: Size.square(size),
      painter: _ChestnutPainter(c),
    );
  }
}

class _ChestnutPainter extends CustomPainter {
  _ChestnutPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final s = size.shortestSide;
    canvas.save();
    canvas.scale(s / 48, s / 48);
    final body = Path()
      ..moveTo(24, 8)
      ..cubicTo(29, 13, 40, 19, 40, 30)
      ..cubicTo(40, 38, 33, 42, 24, 42)
      ..cubicTo(15, 42, 8, 38, 8, 30)
      ..cubicTo(8, 19, 19, 13, 24, 8)
      ..close();
    canvas.drawPath(body, p);
    canvas.drawPath(
      Path()
        ..moveTo(11, 33)
        ..quadraticBezierTo(24, 28, 37, 33),
      p,
    );
    canvas.drawLine(const Offset(24, 8), const Offset(24, 5), p);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ChestnutPainter old) => old.color != color;
}

/// 压一下再喷，给领取圆钮用。
class BurstScale extends StatefulWidget {
  const BurstScale({super.key, required this.child});

  final Widget child;

  @override
  State<BurstScale> createState() => BurstScaleState();
}

class BurstScaleState extends State<BurstScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _press;

  @override
  void initState() {
    super.initState();
    _press = AnimationController(
      vsync: this,
      duration: LiziMotion.contact,
      reverseDuration: const Duration(milliseconds: 300),
      animationBehavior: AnimationBehavior.preserve,
    );
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  Future<void> pulse() async {
    await _press.forward();
    if (mounted) await _press.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _press,
      builder: (context, child) {
        final curve = _press.status == AnimationStatus.reverse
            ? LiziMotion.springOut
            : LiziMotion.ease;
        final t = curve.transform(_press.value);
        return Transform.scale(scale: 1 - t * 0.12, child: child);
      },
      child: widget.child,
    );
  }
}

/// 圆钮外一圈柔和进度环。领满一圈再绽放星芒。
class ClaimRing extends StatelessWidget {
  const ClaimRing({
    super.key,
    required this.progress,
    required this.child,
    this.size = 48,
    this.stroke = 2.4,
  });

  final double progress;
  final Widget child;
  final double size;
  final double stroke;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = progress.clamp(0.0, 1.0);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PreservedTweenBuilder(
            end: t,
            duration: LiziMotion.enter,
            curve: LiziMotion.settle,
            builder: (context, value, _) {
              return CustomPaint(
                size: Size.square(size),
                painter: _RingPainter(
                  track: scheme.primary.withValues(alpha: 0.16),
                  fill: scheme.primary.withValues(alpha: 0.78),
                  progress: value,
                  stroke: stroke,
                ),
              );
            },
          ),
          child,
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.track,
    required this.fill,
    required this.progress,
    required this.stroke,
  });

  final Color track;
  final Color fill;
  final double progress;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide / 2 - stroke / 2;
    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawCircle(c, r, trackPaint);
    if (progress <= 0) return;
    final fillPaint = Paint()
      ..color = fill
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      fillPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.progress != progress || old.track != track || old.fill != fill;
}

/// 长条按钮外一圈圆角进度环，丝滑追赶动画。
class ClaimPillRing extends StatelessWidget {
  const ClaimPillRing({
    super.key,
    required this.progress,
    required this.child,
    this.height = 56,
    this.stroke = 2.6,
  });

  final double progress;
  final Widget child;
  final double height;
  final double stroke;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = progress.clamp(0.0, 1.0);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: PreservedTweenBuilder(
        end: t,
        duration: LiziMotion.enter,
        curve: LiziMotion.settle,
        builder: (context, value, child) {
          return CustomPaint(
            painter: _PillRingPainter(
              track: scheme.primary.withValues(alpha: 0.18),
              fill: scheme.primary,
              progress: value,
              stroke: stroke,
            ),
            child: child,
          );
        },
        child: Padding(
          padding: EdgeInsets.all(stroke + 2),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(height / 2),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _PillRingPainter extends CustomPainter {
  const _PillRingPainter({
    required this.track,
    required this.fill,
    required this.progress,
    required this.stroke,
  });

  final Color track;
  final Color fill;
  final double progress;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        stroke / 2,
        stroke / 2,
        size.width - stroke,
        size.height - stroke,
      ),
      Radius.circular(size.height / 2),
    );
    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawRRect(rrect, trackPaint);
    if (progress <= 0) return;
    final fillPaint = Paint()
      ..color = fill
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * progress), fillPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _PillRingPainter old) =>
      old.progress != progress || old.track != track || old.fill != fill;
}
