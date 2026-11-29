import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'lizi_motion.dart';

/// 从 [origin]（全局坐标）喷一小捧纸屑。
void burstConfetti(BuildContext context, Offset origin) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) {
      final box = ctx.findRenderObject();
      Offset local = origin;
      if (box is RenderBox) {
        local = box.globalToLocal(origin);
      }
      return _ConfettiLayer(
        origin: local,
        onDone: () {
          entry.remove();
        },
      );
    },
  );
  overlay.insert(entry);
}

class _ConfettiLayer extends StatefulWidget {
  const _ConfettiLayer({required this.origin, required this.onDone});

  final Offset origin;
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
    _bits = [
      for (var i = 0; i < 28; i++)
        _Bit(
          angle: -math.pi * 0.15 - rng.nextDouble() * math.pi * 0.7,
          speed: 140 + rng.nextDouble() * 220,
          spin: (rng.nextDouble() - 0.5) * 8,
          size: 4 + rng.nextDouble() * 5,
          color: _palette[rng.nextInt(_palette.length)],
          squarish: rng.nextBool(),
        ),
    ];
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    )..forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  static const _palette = [
    Color(0xFF607D71),
    Color(0xFF2F4A3F),
    Color(0xFFB45309),
    Color(0xFFF59E0B),
    Color(0xFF9F1239),
    Color(0xFFF4F3EF),
  ];

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final t = Curves.easeOutCubic.transform(_ctrl.value);
          return CustomPaint(
            painter: _Painter(
              origin: widget.origin,
              bits: _bits,
              t: t,
            ),
            size: Size.infinite,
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
    required this.squarish,
  });

  final double angle;
  final double speed;
  final double spin;
  final double size;
  final Color color;
  final bool squarish;
}

class _Painter extends CustomPainter {
  _Painter({required this.origin, required this.bits, required this.t});

  final Offset origin;
  final List<_Bit> bits;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final fade = (1 - t).clamp(0.0, 1.0);
    for (final b in bits) {
      final dist = b.speed * t;
      final gravity = 180 * t * t;
      final p = origin +
          Offset(math.cos(b.angle) * dist, math.sin(b.angle) * dist + gravity);
      final paint = Paint()..color = b.color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(b.spin * t);
      if (b.squarish) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: b.size, height: b.size * 0.6),
            const Radius.circular(1),
          ),
          paint,
        );
      } else {
        canvas.drawCircle(Offset.zero, b.size * 0.35, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _Painter old) => old.t != t;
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
      reverseDuration: LiziMotion.enter,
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
        final t = LiziMotion.ease.transform(_press.value);
        return Transform.scale(scale: 1 - t * 0.12, child: child);
      },
      child: widget.child,
    );
  }
}

/// 圆钮外一圈浅色进度环。领满一圈再喷花。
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
          CustomPaint(
            size: Size.square(size),
            painter: _RingPainter(
              track: scheme.primary.withValues(alpha: 0.16),
              fill: scheme.primary.withValues(alpha: 0.72),
              progress: t,
              stroke: stroke,
            ),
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

/// 长条按钮外一圈圆角进度环，和账号卡上的圆圈同一套逻辑。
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
      child: CustomPaint(
        painter: _PillRingPainter(
          track: scheme.primary.withValues(alpha: 0.18),
          fill: scheme.primary,
          progress: t,
          stroke: stroke,
        ),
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
      Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke),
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
