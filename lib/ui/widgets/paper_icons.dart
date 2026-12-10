import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'lizi_motion.dart';

/// 档案线稿动态图标：选中时播放一次性分段弹簧微动效，落定后零开销静止。
enum PaperGlyph { home, account, history, settings }

class PaperGlyphIcon extends StatefulWidget {
  const PaperGlyphIcon({
    super.key,
    required this.glyph,
    required this.color,
    this.selected = false,
    this.size = 22,
    this.activation = 0,
  });

  final PaperGlyph glyph;
  final Color color;
  final bool selected;
  final double size;

  /// 外部点击递增计数，用于触发完整一次的微动效回弹。
  final int activation;

  @override
  State<PaperGlyphIcon> createState() => _PaperGlyphIconState();
}

class _PaperGlyphIconState extends State<PaperGlyphIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: LiziMotion.iconGesture,
      animationBehavior: AnimationBehavior.preserve,
    );
  }

  @override
  void didUpdateWidget(PaperGlyphIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    final triggered = (widget.selected && !oldWidget.selected) ||
        (widget.activation != oldWidget.activation);
    if (triggered) {
      _playIfAllowed();
    }
  }

  void _playIfAllowed() {
    if (!mounted) return;
    if (LiziMotion.reducedOf(context)) {
      _ctrl.value = 0;
      return;
    }
    _ctrl.forward(from: 0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  /// 三段错峰衰减弹簧（起势 → 展开 → 轻微反向回弹 → 落定）。
  static double _springWave(double t) {
    const times = [0.0, 0.12, 0.38, 0.66, 0.84, 1.0];
    const values = [0.0, -0.14, 1.0, -0.22, 0.07, 0.0];
    if (t <= 0 || t >= 1) return 0;
    for (var i = 1; i < times.length; i++) {
      if (t <= times[i]) {
        final x = (t - times[i - 1]) / (times[i] - times[i - 1]);
        final eased = Curves.easeInOutCubic.transform(x);
        return values[i - 1] + (values[i] - values[i - 1]) * eased;
      }
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          AnimatedBuilder(
            animation: _ctrl,
            builder: (context, _) {
              final p = _ctrl.value;
              final lead = _springWave(p);
              final follow = _springWave(((p - 0.07) / 0.93).clamp(0.0, 1.0));
              return CustomPaint(
                size: Size(widget.size, widget.size),
                painter: _GlyphPainter(
                  glyph: widget.glyph,
                  color: widget.color,
                  selected: widget.selected,
                  lead: lead,
                  follow: follow,
                ),
              );
            },
          ),
          Positioned(
            bottom: 0,
            child: PreservedTweenBuilder(
              end: widget.selected ? 11.0 : 0.0,
              duration: LiziMotion.enter,
              curve: LiziMotion.settle,
              builder: (context, w, _) {
                if (w <= 0.1) return const SizedBox.shrink();
                return Container(
                  width: w.clamp(0.0, 14.0),
                  height: 1.8,
                  decoration: BoxDecoration(
                    color: widget.color,
                    borderRadius: BorderRadius.circular(1),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter({
    required this.glyph,
    required this.color,
    required this.selected,
    required this.lead,
    required this.follow,
  });

  final PaperGlyph glyph;
  final Color color;
  final bool selected;
  final double lead;
  final double follow;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = selected ? 1.82 : 1.65
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    final inkFill = Paint()
      ..color = color.withValues(alpha: selected ? 0.14 : 0.0)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final s = size.shortestSide;
    canvas.save();
    canvas.scale(s / 24, s / 24);
    switch (glyph) {
      case PaperGlyph.home:
        // 屋檐明快抬起 + 门扉弹簧跃动
        final roofLift = -2.8 * lead;
        final bodyPath = Path()
          ..moveTo(4.5, 11 + roofLift * 0.45)
          ..lineTo(12, 4.2 + roofLift)
          ..lineTo(19.5, 11 + roofLift * 0.45)
          ..lineTo(19.5, 19.2)
          ..lineTo(15, 19.2)
          ..lineTo(15, 13.8 - follow * 1.4)
          ..lineTo(9, 13.8 - follow * 1.4)
          ..lineTo(9, 19.2)
          ..lineTo(4.5, 19.2)
          ..close();
        if (selected) canvas.drawPath(bodyPath, inkFill);
        canvas.drawPath(bodyPath, stroke);

      case PaperGlyph.account:
        // 头像弹性跃起 + 肩线柔弧跟进
        final headBounce = -2.8 * lead;
        final shoulderLift = -1.5 * follow;
        if (selected) {
          canvas.drawCircle(Offset(12, 8.2 + headBounce), 3.3, inkFill);
        }
        canvas.drawCircle(Offset(12, 8.2 + headBounce), 3.3, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(5.5, 18.8 + shoulderLift)
            ..quadraticBezierTo(
              12,
              13.2 + shoulderLift * 1.45,
              18.5,
              18.8 + shoulderLift,
            ),
          stroke,
        );

      case PaperGlyph.history:
        // 时钟圆盘轻摇 + 指针清脆拨动回弹
        canvas.save();
        canvas.translate(12, 12.2);
        canvas.rotate(lead * 0.24);
        if (selected) {
          canvas.drawCircle(Offset.zero, 7.1, inkFill);
        }
        canvas.drawCircle(Offset.zero, 7.1, stroke);
        final handAngle = follow * 1.25;
        canvas.save();
        canvas.rotate(handAngle);
        canvas.drawLine(Offset.zero, const Offset(0, -3.7), stroke);
        canvas.drawLine(Offset.zero, const Offset(3.1, 1.5), stroke);
        canvas.restore();
        canvas.restore();
        canvas.drawLine(
          Offset(10, 3.2 - lead * 1.1),
          Offset(14, 3.2 - lead * 1.1),
          stroke,
        );

      case PaperGlyph.settings:
        // 齿轮丝滑旋转 + 内核弹簧呼吸
        const cx = 12.0;
        const cy = 12.0;
        canvas.save();
        canvas.translate(cx, cy);
        canvas.rotate(lead * 1.15);
        final rInner = 2.6 + follow * 0.75;
        if (selected) canvas.drawCircle(Offset.zero, 5.2, inkFill);
        canvas.drawCircle(Offset.zero, rInner, stroke);
        canvas.drawCircle(Offset.zero, 5.3, stroke);
        for (var i = 0; i < 6; i++) {
          final a = i * math.pi / 3;
          canvas.drawLine(
            Offset(math.cos(a) * 5.3, math.sin(a) * 5.3),
            Offset(math.cos(a) * 7.5, math.sin(a) * 7.5),
            stroke,
          );
        }
        canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph ||
      old.color != color ||
      old.selected != selected ||
      old.lead != lead ||
      old.follow != follow;
}

/// 档案小图标：空状态 / 提示行用，统一描边风格。
enum PaperBadge { clock, cloud, sparkles, key, mail }

class PaperBadgeIcon extends StatelessWidget {
  const PaperBadgeIcon(
    this.badge, {
    super.key,
    this.size = 20,
    this.color,
  });

  final PaperBadge badge;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return CustomPaint(
      size: Size(size, size),
      painter: _BadgePainter(badge: badge, color: c),
    );
  }
}

class _BadgePainter extends CustomPainter {
  _BadgePainter({required this.badge, required this.color});

  final PaperBadge badge;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    final s = size.shortestSide;
    canvas.save();
    canvas.scale(s / 24, s / 24);
    switch (badge) {
      case PaperBadge.clock:
        canvas.drawCircle(const Offset(12, 12), 8, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(12, 7.5)
            ..lineTo(12, 12)
            ..lineTo(15.5, 14),
          stroke,
        );
      case PaperBadge.cloud:
        canvas.drawPath(
          Path()
            ..moveTo(7.5, 17.5)
            ..lineTo(17.2, 17.5)
            ..cubicTo(19.6, 17.5, 20.5, 14.5, 18.4, 13.3)
            ..cubicTo(18.5, 9.5, 14.8, 7.5, 12.2, 9.2)
            ..cubicTo(10.5, 6.8, 6.6, 8.2, 6.8, 11.4)
            ..cubicTo(4.2, 12.2, 4.6, 17.5, 7.5, 17.5),
          stroke,
        );
      case PaperBadge.sparkles:
        canvas.drawPath(
          Path()
            ..moveTo(12, 4)
            ..quadraticBezierTo(12, 12, 20, 12)
            ..quadraticBezierTo(12, 12, 12, 20)
            ..quadraticBezierTo(12, 12, 4, 12)
            ..quadraticBezierTo(12, 12, 12, 4),
          stroke,
        );
      case PaperBadge.key:
        canvas.drawCircle(const Offset(8.5, 12), 3.6, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(12.1, 12)
            ..lineTo(20, 12)
            ..moveTo(16.5, 12)
            ..lineTo(16.5, 15)
            ..moveTo(19, 12)
            ..lineTo(19, 14.3),
          stroke,
        );
      case PaperBadge.mail:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(4, 6.5, 16, 11),
            const Radius.circular(2.2),
          ),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(4.5, 7.5)
            ..lineTo(12, 13)
            ..lineTo(19.5, 7.5),
          stroke,
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BadgePainter old) =>
      old.badge != badge || old.color != color;
}

/// 莫奈奶白胶囊开关：轻柔弹簧滑动与细腻触觉反馈。
class PaperSwitch extends StatelessWidget {
  const PaperSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final enabled = onChanged != null;
    final on = value;
    return Semantics(
      toggled: on,
      enabled: enabled,
      button: true,
      child: PressScale(
        enabled: enabled,
        scaleTo: 0.93,
        child: GestureDetector(
          onTap: enabled
              ? () {
                  LiziHaptics.selection(context);
                  onChanged!(!on);
                }
              : null,
          child: PreservedTweenBuilder(
            end: on ? 1.0 : 0.0,
            duration: LiziMotion.enter,
            curve: LiziMotion.springOut,
            builder: (context, t, _) {
              final clamped = t.clamp(0.0, 1.0);
              final trackColor = Color.lerp(
                scheme.surfaceContainerHighest,
                scheme.primary.withValues(alpha: enabled ? 0.94 : 0.4),
                clamped,
              )!;
              final borderColor = Color.lerp(
                dark
                    ? Colors.white.withValues(alpha: 0.12)
                    : scheme.outlineVariant,
                Colors.transparent,
                clamped,
              )!;
              final thumbColor = Color.lerp(
                dark ? const Color(0xFFE4E7EC) : scheme.surfaceContainerLowest,
                scheme.onPrimary,
                clamped,
              )!;
              return Container(
                width: 50,
                height: 30,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: trackColor,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: borderColor),
                ),
                child: Align(
                  alignment: Alignment(
                    (-1.0 + 2.0 * t).clamp(-1.08, 1.08),
                    0,
                  ),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: thumbColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: dark ? 0.30 : 0.14,
                          ),
                          blurRadius: 6,
                          offset: const Offset(0, 1.5),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
