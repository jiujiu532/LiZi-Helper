import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme.dart';

/// 物理弹簧与温和缓动体系：120Hz 丝滑过冲、清晰回弹、落定后零常驻开销。
abstract final class LiziMotion {
  static const contact = Duration(milliseconds: 115);
  static const enter = Duration(milliseconds: 320);
  static const exit = Duration(milliseconds: 240);
  static const iconGesture = Duration(milliseconds: 640);
  static const ease = Curves.easeOutCubic;
  static const retract = Curves.easeOutCubic;
  static const settle = Cubic(0.20, 1.0, 0.32, 1.0);
  static const page = Cubic(0.18, 0.78, 0.20, 1.0);
  static const springOut = Cubic(0.18, 1.30, 0.32, 1.0);

  /// 物理弹簧参数（底栏滑块具有明显的丝滑果冻过冲感）。
  static const SpringDescription dockSpring = SpringDescription(
    mass: 1.0,
    stiffness: 260.0,
    damping: 19.0,
  );

  static const SpringDescription softSpring = SpringDescription(
    mass: 1.0,
    stiffness: 240.0,
    damping: 18.0,
  );

  /// 是否应跳过动效：仅受应用内「低性能模式」控制，
  /// 不受 Android 开发者选项 `transition_animation_scale=0`（Flutter #155048）误杀。
  static bool reducedOf(BuildContext context) =>
      LiziAppearanceScope.lowPerfOf(context);
}

/// 统一触觉反馈，遵循用户的「触觉反馈」开关。
abstract final class LiziHaptics {
  static void selection(BuildContext context) {
    if (!LiziAppearanceScope.hapticsOf(context)) return;
    HapticFeedback.selectionClick();
  }

  static void light(BuildContext context) {
    if (!LiziAppearanceScope.hapticsOf(context)) return;
    HapticFeedback.lightImpact();
  }

  static void medium(BuildContext context) {
    if (!LiziAppearanceScope.hapticsOf(context)) return;
    HapticFeedback.mediumImpact();
  }
}

/// 按下柔和回压、松手弹簧回弹。
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.scaleTo = 0.945,
  });

  final Widget child;
  final bool enabled;
  final double scaleTo;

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
      reverseDuration: const Duration(milliseconds: 320),
      animationBehavior: AnimationBehavior.preserve,
    );
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || LiziMotion.reducedOf(context)) {
      return widget.child;
    }
    return Listener(
      onPointerDown: (_) {
        LiziHaptics.selection(context);
        _press.forward();
      },
      onPointerUp: (_) => _press.reverse(),
      onPointerCancel: (_) => _press.reverse(),
      child: AnimatedBuilder(
        animation: _press,
        builder: (context, child) {
          final curve = _press.status == AnimationStatus.reverse
              ? LiziMotion.springOut
              : LiziMotion.ease;
          final t = curve.transform(_press.value).clamp(0.0, 1.18);
          final delta = (1.0 - widget.scaleTo) * t;
          return Transform.scale(
            scale: 1.0 - delta,
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// 档案卡片错峰入场：支持传入 [epoch] 在切回标签或数据就绪时重新流畅上浮落定，
/// 动画结束后直接返回原 child（零常驻图层与 Ticker 开销）。
class ArchiveStagger extends StatefulWidget {
  const ArchiveStagger({
    super.key,
    required this.child,
    this.index = 0,
    this.offsetY = 22,
    this.epoch = 0,
  });

  final Widget child;
  final int index;
  final double offsetY;
  final int epoch;

  @override
  State<ArchiveStagger> createState() => _ArchiveStaggerState();
}

class _ArchiveStaggerState extends State<ArchiveStagger>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final double _delayFraction;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final delayMs = (widget.index * 65).clamp(0, 320);
    const animMs = 460;
    final totalMs = animMs + delayMs;
    _delayFraction = delayMs / totalMs;
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
      animationBehavior: AnimationBehavior.preserve,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _play();
  }

  @override
  void didUpdateWidget(ArchiveStagger oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.epoch != widget.epoch) {
      _play();
    }
  }

  void _play() {
    if (LiziMotion.reducedOf(context)) {
      _ctrl.value = 1;
      return;
    }
    _ctrl.forward(from: 0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        if (_ctrl.value >= 0.999) return child!;
        final raw = _ctrl.value <= _delayFraction
            ? 0.0
            : ((_ctrl.value - _delayFraction) / (1.0 - _delayFraction))
                .clamp(0.0, 1.0);
        final t = LiziMotion.settle.transform(raw);
        final scale = 0.968 + 0.032 * t;
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, widget.offsetY * (1 - t)),
            child: Transform.scale(
              scale: scale,
              child: child,
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// 免疫 Android `transition_animation_scale=0`（Flutter #155048/#164287 导致的 5% 时长坍缩）
/// 的轻量数值补间组件；落定后零常驻 Ticker，仅在应用内开启「低性能模式」时直接跳过。
class PreservedTweenBuilder extends StatefulWidget {
  const PreservedTweenBuilder({
    super.key,
    this.begin,
    required this.end,
    required this.duration,
    this.curve = Curves.linear,
    required this.builder,
    this.child,
  });

  final double? begin;
  final double end;
  final Duration duration;
  final Curve curve;
  final Widget Function(BuildContext context, double value, Widget? child)
      builder;
  final Widget? child;

  @override
  State<PreservedTweenBuilder> createState() => _PreservedTweenBuilderState();
}

class _PreservedTweenBuilderState extends State<PreservedTweenBuilder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late double _from;
  late double _to;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _from = widget.begin ?? widget.end;
    _to = widget.end;
    _ctrl = AnimationController(
      vsync: this,
      duration: widget.duration,
      animationBehavior: AnimationBehavior.preserve,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _run();
  }

  @override
  void didUpdateWidget(PreservedTweenBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _ctrl.duration = widget.duration;
    }
    if (oldWidget.end != widget.end) {
      _from = _currentValue(oldWidget.curve);
      _to = widget.end;
      _run();
    }
  }

  void _run() {
    if (LiziMotion.reducedOf(context) ||
        widget.duration <= Duration.zero ||
        (_from - _to).abs() < 1e-6) {
      _from = _to;
      _ctrl.value = 1.0;
      return;
    }
    _ctrl.forward(from: 0.0);
  }

  double _currentValue(Curve curve) {
    final t = curve.transform(_ctrl.value.clamp(0.0, 1.0));
    return _from + (_to - _from) * t;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        return widget.builder(context, _currentValue(widget.curve), child);
      },
      child: widget.child,
    );
  }
}

/// 免疫 `disableAnimations` 5% 坍缩的内容过渡切换器（用于数字滚轮、题词换句、状态徽章）。
class PreservedSwitcher extends StatefulWidget {
  const PreservedSwitcher({
    super.key,
    required this.child,
    this.duration = LiziMotion.enter,
    this.curve = LiziMotion.settle,
    this.slideBegin = const Offset(0, 0.22),
    this.scale = false,
    this.alignment = Alignment.center,
  });

  final Widget child;
  final Duration duration;
  final Curve curve;
  final Offset slideBegin;
  final bool scale;
  final AlignmentGeometry alignment;

  @override
  State<PreservedSwitcher> createState() => _PreservedSwitcherState();
}

class _PreservedSwitcherState extends State<PreservedSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late Widget _current;
  Widget? _outgoing;

  @override
  void initState() {
    super.initState();
    _current = widget.child;
    _ctrl = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: 1.0,
      animationBehavior: AnimationBehavior.preserve,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && _outgoing != null) {
          if (mounted) setState(() => _outgoing = null);
        }
      });
  }

  @override
  void didUpdateWidget(PreservedSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _ctrl.duration = widget.duration;
    }
    if (widget.child.key != oldWidget.child.key) {
      if (LiziMotion.reducedOf(context) || widget.duration <= Duration.zero) {
        _outgoing = null;
        _current = widget.child;
        _ctrl.value = 1.0;
      } else {
        _outgoing = _current;
        _current = widget.child;
        _ctrl.forward(from: 0.0);
      }
    } else {
      _current = widget.child;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_outgoing == null) return _current;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final raw = _ctrl.value.clamp(0.0, 1.0);
        final inT = widget.curve.transform(raw).clamp(0.0, 1.15);
        final outAlpha = (1.0 - Curves.easeOutCubic.transform(raw)).clamp(0.0, 1.0);
        final inAlpha = inT.clamp(0.0, 1.0);
        Widget incoming = Opacity(
          opacity: inAlpha,
          child: Transform.translate(
            offset: Offset(
              widget.slideBegin.dx * 24 * (1 - inT),
              widget.slideBegin.dy * 24 * (1 - inT),
            ),
            child: widget.scale
                ? Transform.scale(scale: 0.88 + 0.12 * inT, child: _current)
                : _current,
          ),
        );
        return Stack(
          alignment: widget.alignment,
          clipBehavior: Clip.none,
          children: [
            if (_outgoing != null && outAlpha > 0.01)
              IgnorePointer(
                child: Opacity(
                  opacity: outAlpha,
                  child: _outgoing,
                ),
              ),
            incoming,
          ],
        );
      },
    );
  }
}
