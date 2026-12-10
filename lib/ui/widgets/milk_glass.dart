import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../theme.dart';

/// 奶白磨砂玻璃容器。
///
/// 正常模式下使用轻量高斯模糊 + 极细腻的奶白内高光描边；
/// 开启「低性能模式」后自动跳过 [BackdropFilter]，退化为柔和半透明奶白表面。
class MilkGlassSurface extends StatelessWidget {
  const MilkGlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.blurSigma = 18,
    this.opacity = 0.78,
    this.showBorder = true,
    this.showShadow = true,
    this.subtleShadow = false,
    this.liveBlur = true,
    this.padding,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final double blurSigma;
  final double opacity;
  final bool showBorder;
  final bool showShadow;

  /// 页眉圆钮、筛选胶囊等小型悬浮控件使用极轻投影，避免阴影向下漫延干扰正文首行。
  final bool subtleShadow;

  /// 是否启用实时 GPU 背景模糊。处于纯色底面上的小圆钮/胶囊可置 false 省去离屏抓图开销，
  /// 悬浮底栏、顶部轻提示及自定义背景图上的玻璃保持 true 并经 BackdropGroup 共享采样。
  final bool liveBlur;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final lowPerf = LiziAppearanceScope.lowPerfOf(context);
    final useBlur = liveBlur && !lowPerf && blurSigma > 0;
    // 无实时模糊时微幅提高底色实体度，保持与磨砂玻璃完全一致的通透质感
    final baseOpacity = dark ? (opacity + 0.14).clamp(0.90, 0.97) : opacity;
    final effectiveOpacity =
        !useBlur ? (baseOpacity + 0.08).clamp(0.0, 0.98) : baseOpacity;
    final tint = LiziTheme.glassTint(context, opacity: effectiveOpacity);
    final borderColor = dark
        ? Colors.white.withValues(alpha: 0.13)
        : Colors.white.withValues(alpha: 0.78);
    final outerHairline =
        scheme.outlineVariant.withValues(alpha: dark ? 0.35 : 0.65);

    // Flutter 的 BoxDecoration 若同时传 color 与 gradient 会直接忽略 color！
    // 把顶部柔光直接叠加在 tint 上做成单一双段渐变，确保磨砂底色真实生效、绝不透空。
    final topTint = Color.alphaBlend(
      Colors.white.withValues(alpha: dark ? 0.065 : 0.34),
      tint,
    );

    Widget content = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: showBorder
            ? Border.all(
                color: dark
                    ? borderColor
                    : Color.lerp(outerHairline, borderColor, 0.45)!,
                width: 0.9,
              )
            : null,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [topTint, tint],
          stops: const [0.0, 0.55],
        ),
      ),
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );

    if (useBlur) {
      final hasGroup = BackdropGroup.of(context) != null;
      final filter = ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma);
      content = ClipRRect(
        borderRadius: borderRadius,
        child: hasGroup
            ? BackdropFilter.grouped(filter: filter, child: content)
            : BackdropFilter(filter: filter, child: content),
      );
    } else {
      content = ClipRRect(
        borderRadius: borderRadius,
        child: content,
      );
    }

    if (!showShadow) return content;

    final shadows = subtleShadow
        ? <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.20 : 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ]
        : <BoxShadow>[
            BoxShadow(
              color: (dark ? Colors.black : scheme.primary).withValues(
                alpha: dark ? 0.34 : 0.08,
              ),
              blurRadius: dark ? 22 : 18,
              spreadRadius: -2,
              offset: const Offset(0, 8),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.22 : 0.045),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ];

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: shadows,
      ),
      child: content,
    );
  }
}

/// 滚动区域顶部/底部的柔和雾化遮罩。
///
/// 顶部遮罩仅在列表真正向下滚动后才渐显（滚动在顶部时透明度为 0，绝不挡住首行控件）。
class ScrollEdgeMist extends StatefulWidget {
  const ScrollEdgeMist({
    super.key,
    required this.child,
    this.topHeight = 16,
    this.bottomHeight = 28,
  });

  final Widget child;
  final double topHeight;
  final double bottomHeight;

  @override
  State<ScrollEdgeMist> createState() => _ScrollEdgeMistState();
}

class _ScrollEdgeMistState extends State<ScrollEdgeMist> {
  double _topAlpha = 0.0;

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    final next = (n.metrics.pixels / 24.0).clamp(0.0, 1.0);
    if ((next - _topAlpha).abs() > 0.02) {
      setState(() => _topAlpha = next);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).colorScheme.surface;
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Stack(
        children: [
          widget.child,
          if (widget.topHeight > 0 && _topAlpha > 0.01)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: widget.topHeight,
              child: IgnorePointer(
                child: Opacity(
                  opacity: _topAlpha,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          bg,
                          bg.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (widget.bottomHeight > 0)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: widget.bottomHeight,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        bg,
                        bg.withValues(alpha: 0.65),
                        bg.withValues(alpha: 0.0),
                      ],
                      stops: const [0.0, 0.42, 1.0],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 纯净莫奈纸面画布：仅保留右上角极微弱的日光感莫奈柔晕，
/// 彻底移除横纵网格线与定位十字，避免任何背景线条穿过文字或紧贴页眉首行。
class ArchiveGridBackdrop extends StatelessWidget {
  const ArchiveGridBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final mono = LiziAppearanceScope.maybeOf(context)?.palette.monochrome ?? false;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: scheme.surface),
        if (!mono)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _ArchiveGridPainter(
                    glowColor: scheme.primary.withValues(
                      alpha: dark ? 0.04 : 0.045,
                    ),
                  ),
                ),
              ),
            ),
          ),
        child,
      ],
    );
  }
}

class _ArchiveGridPainter extends CustomPainter {
  const _ArchiveGridPainter({
    required this.glowColor,
  });

  final Color glowColor;

  @override
  void paint(Canvas canvas, Size size) {
    // 顶部右上角极轻的莫奈日光柔晕，无硬边、不穿插任何网格线条
    final glow = Paint()
      ..shader = ui.Gradient.radial(
        Offset(size.width * 0.85, 56),
        size.width * 0.9,
        [glowColor, glowColor.withValues(alpha: 0)],
      );
    canvas.drawRect(Offset.zero & size, glow);
  }

  @override
  bool shouldRepaint(_ArchiveGridPainter old) => old.glowColor != glowColor;
}
