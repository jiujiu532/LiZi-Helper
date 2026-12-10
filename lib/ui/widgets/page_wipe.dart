import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'lizi_motion.dart';

/// 档案页片斜向擦除切换（灵感源自 Wenku8 ArchivePlaneTransition）：
/// 仅在合成层推进 ClipPath + Transform，全程零重排、120Hz 丝滑落定，结束后完全释放合成层。
enum ArchivePlaneKind { incoming, outgoing }

class ArchivePlaneTransition extends SingleChildRenderObjectWidget {
  const ArchivePlaneTransition({
    super.key,
    required this.animation,
    required super.child,
    this.kind = ArchivePlaneKind.incoming,
    this.direction = 1.0,
  });

  final Animation<double> animation;
  final ArchivePlaneKind kind;
  final double direction;

  @override
  ArchivePlaneRender createRenderObject(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ArchivePlaneRender(
      animation,
      kind,
      direction,
      scheme.brightness == Brightness.dark,
      scheme.primary,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    ArchivePlaneRender renderObject,
  ) {
    final scheme = Theme.of(context).colorScheme;
    renderObject.update(
      animation,
      kind,
      direction,
      dark: scheme.brightness == Brightness.dark,
      accent: scheme.primary,
    );
  }
}

class ArchivePlaneRender extends RenderProxyBox {
  ArchivePlaneRender(
    this._animation,
    this._kind,
    this._direction,
    this._dark,
    this._accent,
  );

  Animation<double> _animation;
  ArchivePlaneKind _kind;
  double _direction;
  bool _dark;
  Color _accent;
  final _clipLayer = LayerHandle<ClipPathLayer>();
  final _transformLayer = LayerHandle<TransformLayer>();

  static const _curve = Cubic(0.18, 0.80, 0.18, 1.0);

  double get _progress =>
      _curve.transform(_animation.value.clamp(0.0, 1.0));

  Offset get _displacement {
    final p = _progress;
    final dir = _direction >= 0 ? 1.0 : -1.0;
    return switch (_kind) {
      ArchivePlaneKind.incoming => Offset(-42 * dir * (1 - p), 16 * (1 - p)),
      ArchivePlaneKind.outgoing => Offset(20 * dir * p, -6 * p),
    };
  }

  double get _slant => math.min(196.0, size.width * 0.48);

  double _x(double v) => _direction >= 0 ? v : size.width - v;

  Path _clipPath() {
    final p = _progress;
    final slant = _slant;
    final edge = (size.width + slant) * p;
    return Path()
      ..moveTo(_x(0), 0)
      ..lineTo(_x(edge), 0)
      ..lineTo(_x(edge - slant), size.height)
      ..lineTo(_x(0), size.height)
      ..close();
  }

  Matrix4 get _matrix =>
      Matrix4.translationValues(_displacement.dx, _displacement.dy, 0);

  void _tick() {
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  void update(
    Animation<double> animation,
    ArchivePlaneKind kind,
    double direction, {
    required bool dark,
    required Color accent,
  }) {
    if (_animation != animation) {
      if (attached) _animation.removeListener(_tick);
      _animation = animation;
      if (attached) _animation.addListener(_tick);
    }
    _kind = kind;
    _direction = direction;
    _dark = dark;
    _accent = accent;
    _tick();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _animation.addListener(_tick);
  }

  @override
  void detach() {
    _animation.removeListener(_tick);
    super.detach();
  }

  @override
  Rect get paintBounds =>
      (Offset.zero & size).expandToInclude((Offset.zero & size).shift(_displacement));

  void _paintTranslated(PaintingContext context, Offset offset) {
    _transformLayer.layer = context.pushTransform(
      needsCompositing,
      offset,
      _matrix,
      super.paint,
      oldLayer: _transformLayer.layer,
    );
  }

  void _paintDiagonalEdge(PaintingContext context, Offset offset, double p) {
    final edgeFade = math.sin(p * math.pi).clamp(0.0, 1.0);
    if (edgeFade <= 0.01) return;
    final slant = _slant;
    final edge = (size.width + slant) * p;
    final top = Offset(offset.dx + _x(edge), offset.dy);
    final bot = Offset(offset.dx + _x(edge - slant), offset.dy + size.height);
    final dir = _direction >= 0 ? 1.0 : -1.0;

    // 1. 擦除前沿外侧的细腻斜向投影带（纯矢量渐变，零 saveLayer / 零模糊开销）
    const featherW = 26.0;
    final shadowPath = Path()
      ..moveTo(top.dx, top.dy)
      ..lineTo(top.dx + dir * featherW, top.dy)
      ..lineTo(bot.dx + dir * featherW, bot.dy)
      ..lineTo(bot.dx, bot.dy)
      ..close();
    final mid = Offset((top.dx + bot.dx) * 0.5, (top.dy + bot.dy) * 0.5);
    final shadowAlpha = (_dark ? 0.34 : 0.13) * edgeFade;
    final shadowPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.black.withValues(alpha: shadowAlpha),
          Colors.black.withValues(alpha: 0.0),
        ],
      ).createShader(
        Rect.fromPoints(
          mid,
          Offset(mid.dx + dir * featherW, mid.dy),
        ),
      );
    context.canvas.drawPath(shadowPath, shadowPaint);

    // 2. 纸页斜切刀口微光细线（即使同色深/浅页面切换也清晰可辨）
    final sheenColor = _dark
        ? Color.lerp(Colors.white, _accent, 0.35)!
        : _accent;
    final hairline = Paint()
      ..color = sheenColor.withValues(alpha: (_dark ? 0.30 : 0.28) * edgeFade)
      ..strokeWidth = 1.35
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;
    context.canvas.drawLine(top, bot, hairline);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null || size.isEmpty) return;
    final p = _progress;
    if (_kind == ArchivePlaneKind.incoming) {
      if (p <= 0.001) return;
      if (p >= 0.999) {
        _clipLayer.layer = null;
        _transformLayer.layer = null;
        super.paint(context, offset);
        return;
      }
      _clipLayer.layer = context.pushClipPath(
        needsCompositing,
        offset,
        Offset.zero & size,
        _clipPath(),
        _paintTranslated,
        clipBehavior: Clip.hardEdge,
        oldLayer: _clipLayer.layer,
      );
      _paintDiagonalEdge(context, offset, p);
    } else {
      _clipLayer.layer = null;
      if (p <= 0.001) {
        _transformLayer.layer = null;
        super.paint(context, offset);
        return;
      }
      _paintTranslated(context, offset);
      if (p < 0.999) {
        final veilAlpha = (_dark ? 0.22 : 0.085) * p.clamp(0.0, 1.0);
        context.canvas.drawRect(
          offset & size,
          Paint()..color = Colors.black.withValues(alpha: veilAlpha),
        );
      }
    }
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(_matrix);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final p = _progress;
    if (_kind == ArchivePlaneKind.incoming && p < 0.05) return false;
    return result.addWithPaintTransform(
      transform: _matrix,
      position: position,
      hitTest: (res, pos) => super.hitTest(res, position: pos),
    );
  }

  @override
  void dispose() {
    _clipLayer.layer = null;
    _transformLayer.layer = null;
    super.dispose();
  }
}

/// 兼容旧名：轻量平移过渡。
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
        ? Offset(14 * dir * p, -5 * p)
        : Offset(-30 * dir * (1 - p), 14 * (1 - p));
    return Transform.translate(offset: offset, child: child);
  }
}

Duration get pageWipeDuration => const Duration(milliseconds: 420);

/// 设置二级页路由：Wenku8 斜向纸页擦除入场 + 底层视差微移，120Hz 清晰可感，
/// 显式使用 [AnimationBehavior.preserve] 免疫系统 transition_animation_scale=0 导致的 5% 时长坍缩。
class PaperPageRoute<T> extends PageRouteBuilder<T> {
  PaperPageRoute({required WidgetBuilder builder})
      : super(
          opaque: true,
          transitionDuration: const Duration(milliseconds: 420),
          reverseTransitionDuration: const Duration(milliseconds: 340),
          pageBuilder: (context, animation, secondary) => builder(context),
          transitionsBuilder: (context, animation, secondary, child) {
            final reduced = LiziMotion.reducedOf(context);
            final surface = ColoredBox(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: child,
            );
            if (reduced) return surface;
            return ArchivePlaneTransition(
              animation: secondary,
              kind: ArchivePlaneKind.outgoing,
              direction: 1.0,
              child: ArchivePlaneTransition(
                animation: animation,
                kind: ArchivePlaneKind.incoming,
                direction: 1.0,
                child: surface,
              ),
            );
          },
        );

  @override
  AnimationController createAnimationController() {
    assert(navigator != null);
    return AnimationController(
      duration: transitionDuration,
      reverseDuration: reverseTransitionDuration,
      debugLabel: debugLabel,
      vsync: navigator!,
      animationBehavior: AnimationBehavior.preserve,
    );
  }
}
