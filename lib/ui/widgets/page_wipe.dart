import 'package:material_ui/material_ui.dart';

import 'lizi_motion.dart';

/// 切页：平移，无裁剪（ClipPath 在 progress=0 时会把整页剪没）。
class PageWipe extends StatelessWidget {
  const PageWipe({
    super.key,
    required this.progress,
    required this.direction,
    required this.outgoing,
    required this.child,
  });

  final double progress;
  final double direction;
  final bool outgoing;
  final Widget child;

  static const curve = LiziMotion.page;

  @override
  Widget build(BuildContext context) {
    final p = curve.transform(progress.clamp(0.0, 1.0));
    if (!outgoing && p >= 0.999) return child;
    if (outgoing && p <= 0.001) return child;
    final dir = direction >= 0 ? 1.0 : -1.0;
    final offset = outgoing
        ? Offset(10 * dir * p, -4 * p)
        : Offset(-24 * dir * (1 - p), 12 * (1 - p));
    return Transform.translate(offset: offset, child: child);
  }
}

Duration get pageWipeDuration => LiziMotion.enter;

/// 设置子页：不透明滑入，盖住上一页，返回时不透出残留。
class PaperPageRoute<T> extends PageRouteBuilder<T> {
  PaperPageRoute({required WidgetBuilder builder})
      : super(
          opaque: true,
          barrierColor: const Color(0xFFF4F3EF),
          transitionDuration: const Duration(milliseconds: 180),
          reverseTransitionDuration: const Duration(milliseconds: 160),
          pageBuilder: (context, animation, secondary) => builder(context),
          transitionsBuilder: (context, animation, secondary, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeOutCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0.04, 0),
                  end: Offset.zero,
                ).animate(curved),
                child: ColoredBox(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  child: child,
                ),
              ),
            );
          },
        );
}
