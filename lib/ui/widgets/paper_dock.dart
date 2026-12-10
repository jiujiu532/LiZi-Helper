import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import 'lizi_motion.dart';
import 'milk_glass.dart';
import 'paper_icons.dart';

class PaperDockItem {
  const PaperDockItem({
    required this.glyph,
    required this.label,
  });

  final PaperGlyph glyph;
  final String label;
}

/// 奶白磨砂玻璃悬浮底栏：支持点按与手指左右拖滑预览切换，内置物理弹簧滑块与触觉反馈。
class PaperDock extends StatefulWidget {
  const PaperDock({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.items,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<PaperDockItem> items;

  @override
  State<PaperDock> createState() => _PaperDockState();
}

class _PaperDockState extends State<PaperDock> with TickerProviderStateMixin {
  static const double _padH = 6.0;
  static const double _padV = 5.0;

  late final AnimationController _pos;
  late final AnimationController _dragScale;
  late List<int> _activations;
  int? _hoverIndex;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _pos = AnimationController.unbounded(
      vsync: this,
      value: widget.selectedIndex.toDouble(),
      animationBehavior: AnimationBehavior.preserve,
    );
    _dragScale = AnimationController(
      vsync: this,
      duration: LiziMotion.contact,
      reverseDuration: const Duration(milliseconds: 240),
      animationBehavior: AnimationBehavior.preserve,
    );
    _activations = List<int>.filled(widget.items.length, 0);
  }

  @override
  void didUpdateWidget(PaperDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.items.length != _activations.length) {
      _activations = List<int>.filled(widget.items.length, 0);
    }
    if (!_dragging && widget.selectedIndex != oldWidget.selectedIndex) {
      _animateTo(widget.selectedIndex.toDouble());
    }
  }

  @override
  void dispose() {
    _pos.dispose();
    _dragScale.dispose();
    super.dispose();
  }

  void _animateTo(double target, {double velocity = 0}) {
    if (!mounted) return;
    if (LiziMotion.reducedOf(context)) {
      _pos.value = target;
      return;
    }
    final sim = SpringSimulation(
      LiziMotion.dockSpring,
      _pos.value,
      target,
      velocity,
    );
    _pos.animateWith(sim);
  }

  void _selectIndex(int i, {double velocity = 0}) {
    final clamped = i.clamp(0, widget.items.length - 1);
    setState(() {
      _activations[clamped] = _activations[clamped] + 1;
    });
    _animateTo(clamped.toDouble(), velocity: velocity);
    if (clamped != widget.selectedIndex) {
      LiziHaptics.selection(context);
      widget.onSelected(clamped);
    } else {
      LiziHaptics.selection(context);
    }
  }

  void _handleDragStart(DragStartDetails d, double innerW) {
    if (widget.items.isEmpty) return;
    _dragging = true;
    _pos.stop();
    _dragScale.forward();
    _updateDrag(d.localPosition.dx, innerW);
  }

  void _handleDragUpdate(DragUpdateDetails d, double innerW) {
    if (!_dragging || widget.items.isEmpty) return;
    _updateDrag(d.localPosition.dx, innerW);
  }

  void _updateDrag(double localDx, double innerW) {
    final n = widget.items.length;
    final slotW = innerW / n;
    final raw = ((localDx - _padH - slotW * 0.5) / slotW)
        .clamp(-0.18, n - 1 + 0.18);
    _pos.value = raw;
    final lane = raw.round().clamp(0, n - 1);
    if (lane != _hoverIndex) {
      _hoverIndex = lane;
      LiziHaptics.selection(context);
      setState(() {});
    }
  }

  void _handleDragEnd(DragEndDetails d, double innerW) {
    if (!_dragging) return;
    _dragging = false;
    _dragScale.reverse();
    final n = widget.items.length;
    final target = (_hoverIndex ?? _pos.value.round()).clamp(0, n - 1);
    _hoverIndex = null;
    final slotW = (innerW / n).clamp(1.0, 200.0);
    final v = (d.primaryVelocity ?? 0) / slotW;
    _selectIndex(target, velocity: v.clamp(-8.0, 8.0));
  }

  void _handleDragCancel() {
    if (!_dragging) return;
    _dragging = false;
    _hoverIndex = null;
    _dragScale.reverse();
    _animateTo(widget.selectedIndex.toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final n = widget.items.length;
    const itemW = 64.0;
    final targetW = itemW * n + _padH * 2;
    final barW = targetW.clamp(0.0, MediaQuery.sizeOf(context).width - 32);
    final innerW = barW - _padH * 2;
    final slotW = innerW / n;
    final activeVisualIndex = _hoverIndex ?? widget.selectedIndex;

    final pillColor = dark
        ? scheme.primary.withValues(alpha: 0.22)
        : scheme.primary.withValues(alpha: 0.12);
    final pillBorder = scheme.primary.withValues(alpha: dark ? 0.28 : 0.14);

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, bottom + LiziTheme.dockBottomGap),
      child: Center(
        child: SizedBox(
          width: barW,
          height: LiziTheme.dockHeight,
          child: MilkGlassSurface(
            borderRadius: BorderRadius.circular(LiziTheme.radiusDock),
            blurSigma: 18,
            opacity: dark ? 0.78 : 0.80,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragStart: (d) => _handleDragStart(d, innerW),
              onHorizontalDragUpdate: (d) => _handleDragUpdate(d, innerW),
              onHorizontalDragEnd: (d) => _handleDragEnd(d, innerW),
              onHorizontalDragCancel: _handleDragCancel,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: _padH,
                  vertical: _padV,
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // 物理弹簧滑动高亮胶囊（带速度拉伸液态形变 + 过冲回弹）
                    AnimatedBuilder(
                      animation: Listenable.merge([_pos, _dragScale]),
                      builder: (context, _) {
                        final p = _pos.value;
                        final left = (p * slotW).clamp(
                          -5.0,
                          innerW - slotW + 5.0,
                        );
                        final velStretch =
                            (_pos.velocity.abs() * 0.014).clamp(0.0, 0.14);
                        final sx = 1.0 + _dragScale.value * 0.07 + velStretch;
                        final sy =
                            1.0 - _dragScale.value * 0.04 - velStretch * 0.45;
                        return Positioned(
                          left: left,
                          top: 0,
                          bottom: 0,
                          width: slotW,
                          child: Transform.scale(
                            scaleX: sx,
                            scaleY: sy,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: pillColor,
                                borderRadius: BorderRadius.circular(
                                  LiziTheme.radiusDock - 5,
                                ),
                                border: Border.all(
                                  color: pillBorder,
                                  width: 0.9,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    // 4 个标签按钮
                    Row(
                      children: [
                        for (var i = 0; i < n; i++)
                          Expanded(
                            child: _DockButton(
                              item: widget.items[i],
                              selected: i == activeVisualIndex,
                              activation: _activations[i],
                              onTap: () => _selectIndex(i),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockButton extends StatelessWidget {
  const _DockButton({
    required this.item,
    required this.selected,
    required this.activation,
    required this.onTap,
  });

  final PaperDockItem item;
  final bool selected;
  final int activation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = selected ? scheme.primary : scheme.onSurfaceVariant;
    return PressScale(
      scaleTo: 0.92,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          splashColor: scheme.primary.withValues(alpha: 0.10),
          highlightColor: Colors.transparent,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PaperGlyphIcon(
                glyph: item.glyph,
                color: color,
                selected: selected,
                activation: activation,
                size: 21,
              ),
              const SizedBox(height: 2),
              AnimatedDefaultTextStyle(
                duration: LiziMotion.contact,
                curve: LiziMotion.ease,
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.1,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: color,
                ),
                child: Text(item.label, maxLines: 1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
