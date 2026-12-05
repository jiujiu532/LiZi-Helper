import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'lizi_motion.dart';

/// 档案线稿图标：圆角描边，选中时底部短线。
enum PaperGlyph { home, account, history, settings }

class PaperGlyphIcon extends StatelessWidget {
  const PaperGlyphIcon({
    super.key,
    required this.glyph,
    required this.color,
    this.selected = false,
    this.size = 22,
  });

  final PaperGlyph glyph;
  final Color color;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _GlyphPainter(glyph: glyph, color: color),
          ),
          Positioned(
            bottom: 0,
            child: AnimatedContainer(
              duration: LiziMotion.contact,
              curve: LiziMotion.ease,
              width: selected ? 10 : 0,
              height: 1.6,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter({required this.glyph, required this.color});

  final PaperGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    final s = size.shortestSide;
    canvas.save();
    canvas.scale(s / 24, s / 24);
    switch (glyph) {
      case PaperGlyph.home:
        canvas.drawPath(
          Path()
            ..moveTo(4, 11)
            ..lineTo(12, 4)
            ..lineTo(20, 11)
            ..lineTo(20, 20)
            ..lineTo(15, 20)
            ..lineTo(15, 14)
            ..lineTo(9, 14)
            ..lineTo(9, 20)
            ..lineTo(4, 20)
            ..close(),
          stroke,
        );
      case PaperGlyph.account:
        canvas.drawCircle(const Offset(12, 8.5), 3.4, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(5.5, 19)
            ..quadraticBezierTo(12, 13.5, 18.5, 19),
          stroke,
        );
      case PaperGlyph.history:
        canvas.drawCircle(const Offset(12, 13), 7.2, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(12, 13)
            ..lineTo(12, 9.4)
            ..moveTo(12, 13)
            ..lineTo(15.2, 14.6),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(7.2, 5.2)
            ..quadraticBezierTo(12, 2.4, 16.8, 5.2),
          stroke,
        );
      case PaperGlyph.settings:
        canvas.drawCircle(const Offset(12, 12), 3.1, stroke);
        canvas.drawPath(
          Path()
            ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 7.4)),
          stroke,
        );
        for (var i = 0; i < 6; i++) {
          final a = i * 3.14159265 / 3;
          canvas.drawLine(
            Offset(12 + 6.2 * math.cos(a), 12 + 6.2 * math.sin(a)),
            Offset(12 + 8.6 * math.cos(a), 12 + 8.6 * math.sin(a)),
            stroke,
          );
        }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlyphPainter oldDelegate) =>
      oldDelegate.glyph != glyph || oldDelegate.color != color;
}

/// 牛奶色胶囊开关，拇指有按压位移。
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
    final enabled = onChanged != null;
    final on = value;
    return Semantics(
      toggled: on,
      enabled: enabled,
      button: true,
      child: GestureDetector(
        onTap: enabled ? () => onChanged!(!on) : null,
        child: AnimatedContainer(
          duration: LiziMotion.enter,
          curve: LiziMotion.settle,
          width: 50,
          height: 30,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: on
                ? scheme.onSurface.withValues(alpha: enabled ? 0.82 : 0.35)
                : scheme.surfaceContainerHighest.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: on ? Colors.transparent : scheme.outlineVariant,
            ),
          ),
          child: AnimatedAlign(
            duration: LiziMotion.enter,
            curve: LiziMotion.settle,
            alignment: on ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: on ? scheme.surface : scheme.surfaceContainerLowest,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 6,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
