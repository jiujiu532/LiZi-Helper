import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 对齐 Wenku8 `NovelMotion`：短接触、缓出、按压回弹。不搬液态玻璃。
abstract final class LiziMotion {
  static const contact = Duration(milliseconds: 120);
  static const enter = Duration(milliseconds: 280);
  static const exit = Duration(milliseconds: 240);
  static const ease = Curves.easeOutCubic;
  static const retract = Curves.easeOutCubic;
  static const settle = Cubic(0.22, 1, 0.36, 1);
  static const page = Cubic(0.22, 1, 0.36, 1);
}

/// 按下整块略微压扁，松手回弹。
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.enabled = true,
  });

  final Widget child;
  final bool enabled;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _press;

  @override
  void initState() {
    super.initState();
    _press = AnimationController(
      vsync: this,
      duration: LiziMotion.contact,
      reverseDuration: LiziMotion.exit,
    );
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return Listener(
      onPointerDown: (_) {
        HapticFeedback.selectionClick();
        _press.forward();
      },
      onPointerUp: (_) => _press.reverse(),
      onPointerCancel: (_) => _press.reverse(),
      child: AnimatedBuilder(
        animation: _press,
        builder: (context, child) {
          final t = LiziMotion.ease.transform(_press.value);
          return Transform.scale(
            scale: 1 - t * 0.08,
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}
