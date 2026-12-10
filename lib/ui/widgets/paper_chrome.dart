import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import 'lizi_motion.dart';
import 'milk_glass.dart';

/// 档案标尺分区头：`01 / CODE ────────────── ▪` + 标题 + 副标题。
class PaperSection extends StatelessWidget {
  const PaperSection({
    super.key,
    this.code = '',
    required this.title,
    this.subtitle = '',
    this.trailing,
  });

  /// 空则不画编号标尺行。
  final String code;
  final String title;
  final String subtitle;

  /// 标题行右侧的动作位（如清理圆钮）。
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (code.isNotEmpty) ...[
            Row(
              children: [
                Text(
                  code,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    letterSpacing: 1.35,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    height: 0.8,
                    color: scheme.outlineVariant.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 3.5,
                  height: 3.5,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(0.8),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        color: scheme.onSurface,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.42,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                trailing!,
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// 统一分组容器：把同一组多条设置/账号/记录收在一张干净的柔白卡片里，
/// 内部用极细缩进分割线区分，彻底告别「砖块叠罗汉」。
class PaperGroupCard extends StatelessWidget {
  const PaperGroupCard({
    super.key,
    required this.children,
    this.dividerIndent = 16,
  });

  final List<Widget> children;
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        items.add(
          Divider(
            height: 0.6,
            thickness: 0.6,
            indent: dividerIndent,
            endIndent: 16,
            color: scheme.outlineVariant.withValues(alpha: 0.48),
          ),
        );
      }
      items.add(children[i]);
    }
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: items,
      ),
    );
  }
}

/// 分组容器内的列表项（无独立外框，用于 [PaperGroupCard] 内部）。
class PaperGroupRow extends StatelessWidget {
  const PaperGroupRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.leading,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PressScale(
      enabled: onTap != null,
      scaleTo: 0.985,
      child: InkWell(
        onTap: onTap == null
            ? null
            : () {
                LiziHaptics.selection(context);
                onTap!();
              },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
          child: Row(
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: 13),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              trailing ??
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.72),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class PaperMenuTile extends StatelessWidget {
  const PaperMenuTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
    this.leading,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PressScale(
      enabled: onTap != null,
      child: Card(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(LiziTheme.radiusCard),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(15, 14, 12, 14),
            child: Row(
              children: [
                if (leading != null) ...[
                  leading!,
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                trailing ??
                    Icon(
                      Icons.chevron_right_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 密码可见性：开合有短动画。
class PaperEyeButton extends StatelessWidget {
  const PaperEyeButton({
    super.key,
    required this.open,
    required this.onPressed,
  });

  final bool open;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return IconButton(
      onPressed: onPressed,
      tooltip: open ? '隐藏密码' : '显示密码',
      icon: AnimatedSwitcher(
        duration: LiziMotion.contact,
        switchInCurve: LiziMotion.ease,
        switchOutCurve: LiziMotion.ease,
        transitionBuilder: (child, anim) {
          return FadeTransition(
            opacity: anim,
            child: ScaleTransition(scale: anim, child: child),
          );
        },
        child: Icon(
          open ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          key: ValueKey(open),
          color: color,
        ),
      ),
    );
  }
}

enum PaperChoiceTone { ink, mist }

class PaperChoice<T> extends StatelessWidget {
  const PaperChoice({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.tone = PaperChoiceTone.ink,
  });

  final T value;
  final Map<T, String> options;
  final ValueChanged<T>? onChanged;
  final PaperChoiceTone tone;

  @override
  Widget build(BuildContext context) {
    final longLabel = options.values.any((s) => s.length > 6);
    if (!longLabel && options.length >= 2 && options.length <= 4) {
      return _SegmentedChoice<T>(
        value: value,
        options: options,
        onChanged: onChanged,
      );
    }
    return _WrapChoice<T>(
      value: value,
      options: options,
      onChanged: onChanged,
      tone: tone,
    );
  }
}

class _WrapChoice<T> extends StatelessWidget {
  const _WrapChoice({
    required this.value,
    required this.options,
    required this.onChanged,
    required this.tone,
  });

  final T value;
  final Map<T, String> options;
  final ValueChanged<T>? onChanged;
  final PaperChoiceTone tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final mist = tone == PaperChoiceTone.mist;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final e in options.entries)
          PressScale(
            enabled: onChanged != null,
            child: GestureDetector(
              onTap: onChanged == null ? null : () => onChanged!(e.key),
              child: AnimatedContainer(
                duration: LiziMotion.enter,
                curve: LiziMotion.settle,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: e.key == value
                      ? (mist
                          ? scheme.primary.withValues(alpha: dark ? 0.22 : 0.14)
                          : scheme.primary)
                      : (dark
                          ? scheme.surfaceContainer
                          : scheme.surfaceContainerLowest),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: e.key == value
                        ? (mist
                            ? scheme.primary.withValues(alpha: 0.42)
                            : scheme.primary)
                        : (dark
                            ? Colors.white.withValues(alpha: 0.10)
                            : scheme.outlineVariant),
                  ),
                ),
                child: Text(
                  e.value,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: e.key == value
                        ? (mist ? scheme.primary : scheme.onPrimary)
                        : scheme.onSurface,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SegmentedChoice<T> extends StatelessWidget {
  const _SegmentedChoice({
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> options;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final keys = options.keys.toList();
    var index = keys.indexOf(value);
    if (index < 0) index = 0;
    final n = keys.length;
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final slot = w / n;
        return Container(
          height: 42,
          decoration: BoxDecoration(
            color: dark
                ? scheme.surfaceContainerLow
                : scheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(21),
            border: Border.all(
              color: dark
                  ? Colors.white.withValues(alpha: 0.10)
                  : scheme.outlineVariant,
            ),
          ),
          child: Stack(
            children: [
              PreservedTweenBuilder(
                end: index.toDouble(),
                duration: LiziMotion.enter,
                curve: LiziMotion.springOut,
                builder: (context, pos, child) {
                  final left = (slot * pos + 3).clamp(1.0, w - slot + 5);
                  return Positioned(
                    left: left,
                    top: 3,
                    bottom: 3,
                    width: slot - 6,
                    child: child!,
                  );
                },
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: dark ? 0.22 : 0.14),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: scheme.primary.withValues(
                        alpha: dark ? 0.36 : 0.22,
                      ),
                      width: 0.8,
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (final e in options.entries)
                    Expanded(
                      child: PressScale(
                        enabled: onChanged != null,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onChanged == null
                              ? null
                              : () => onChanged!(e.key),
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: LiziMotion.contact,
                              curve: LiziMotion.ease,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: e.key == value
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: e.key == value
                                    ? scheme.primary
                                    : scheme.onSurface,
                              ),
                              child: Text(
                                e.value,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 钉在屏幕顶部的轻提示。走 [PaperToastLayer]，不走 SnackBar。
void showPaperToast(BuildContext context, String message) {
  final host = PaperToastController.maybeOf(context);
  if (host != null) {
    host.show(message);
    return;
  }
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) => Positioned.fill(
      child: _PaperToast(
        message: message,
        onDone: () {
          if (entry.mounted) entry.remove();
        },
      ),
    ),
  );
  overlay.insert(entry);
}

/// App 根上的提示队列。新一条会顶掉旧的。
class PaperToastController extends ChangeNotifier {
  PaperToastController();

  String? _message;
  int _generation = 0;

  String? get message => _message;
  int get generation => _generation;

  static PaperToastController? maybeOf(BuildContext context) {
    return context.getInheritedWidgetOfExactType<_PaperToastScope>()?.notifier;
  }

  void show(String text) {
    _message = text;
    _generation++;
    notifyListeners();
  }

  void clear(int generation) {
    if (_generation != generation) return;
    _message = null;
    notifyListeners();
  }
}

class _PaperToastScope extends InheritedNotifier<PaperToastController> {
  const _PaperToastScope({
    required PaperToastController super.notifier,
    required super.child,
  });
}

/// 包在 [MaterialApp.builder] 里，把奶白玻璃胶囊钉在状态栏下方。
class PaperToastLayer extends StatefulWidget {
  const PaperToastLayer({super.key, required this.child});

  final Widget child;

  @override
  State<PaperToastLayer> createState() => _PaperToastLayerState();
}

class _PaperToastLayerState extends State<PaperToastLayer> {
  final PaperToastController _ctrl = PaperToastController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _PaperToastScope(
      notifier: _ctrl,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          ListenableBuilder(
            listenable: _ctrl,
            builder: (context, _) {
              final text = _ctrl.message;
              if (text == null || text.isEmpty) {
                return const SizedBox.shrink();
              }
              final gen = _ctrl.generation;
              return Positioned(
                key: const ValueKey('paper-toast'),
                top: 0,
                left: 0,
                right: 0,
                child: _PaperToast(
                  key: ValueKey(gen),
                  message: text,
                  onDone: () => _ctrl.clear(gen),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PaperToast extends StatefulWidget {
  const _PaperToast({super.key, required this.message, required this.onDone});

  final String message;
  final VoidCallback onDone;

  @override
  State<_PaperToast> createState() => _PaperToastState();
}

class _PaperToastState extends State<_PaperToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  Timer? _hold;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: LiziMotion.enter,
      reverseDuration: LiziMotion.exit,
      animationBehavior: AnimationBehavior.preserve,
    )..forward();
    _hold = Timer(const Duration(milliseconds: 1600), () async {
      if (!mounted) return;
      await _ctrl.reverse();
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _hold?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = CurvedAnimation(parent: _ctrl, curve: LiziMotion.settle);
    final scale = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: LiziMotion.springOut,
        reverseCurve: Curves.easeInCubic,
      ),
    );
    return IgnorePointer(
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          bottom: false,
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 10, 28, 0),
              child: FadeTransition(
                opacity: t,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, -0.32),
                    end: Offset.zero,
                  ).animate(t),
                  child: ScaleTransition(
                    scale: scale,
                    child: MilkGlassSurface(
                      borderRadius: BorderRadius.circular(22),
                      blurSigma: 18,
                      opacity: 0.88,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              widget.message,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: scheme.onSurface,
                                fontSize: 12.5,
                                height: 1.25,
                                fontWeight: FontWeight.w600,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
