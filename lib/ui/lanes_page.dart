import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../theme.dart';
import 'widgets/confetti.dart';
import 'widgets/lizi_motion.dart';
import 'widgets/milk_glass.dart';
import 'widgets/paper_chrome.dart';

/// 设置二级页：20 通道柱状电平仪 + 3 档场景预设（无冗余重复表格）。
class LanesPage extends StatefulWidget {
  const LanesPage({
    super.key,
    required this.store,
  });

  final Store store;

  @override
  State<LanesPage> createState() => _LanesPageState();
}

class _LanesPageState extends State<LanesPage> {
  Future<void> _set(int raw) async {
    final w = Store.clampLanes(raw);
    if (w == widget.store.claimLanes) return;
    LiziHaptics.selection(context);
    await widget.store.setClaimLanes(w);
    if (mounted) setState(() {});
  }

  String _estimateText(int lanes, int accounts) {
    if (accounts <= 0) return '每路独立完成 1 个账号的领奖冷却循环';
    final waves = (accounts / lanes).ceil();
    final mins = math.max(1, waves * 2);
    return '当前 $accounts 个账号 · 约 $waves 批 · 预计 $mins 分钟扫完';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final n = widget.store.claimLanes;
    final accounts = widget.store.accounts.length;
    final tierLabel = n <= 4
        ? '静谧省电'
        : (n <= 12 ? '均衡推荐' : '极速扫号');

    return Scaffold(
      body: ArchiveGridBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LiziMasthead(
                title: '线程',
                code: 'THREADS / POOL',
                onBack: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: ScrollEdgeMist(
                  bottomHeight: 24,
                  child: ListView(
                    primary: false,
                    padding: EdgeInsets.fromLTRB(
                      16,
                      4,
                      16,
                      LiziTheme.nestedClearance(context),
                    ),
                    children: [
                      const PaperSection(
                        code: '01 / CONCURRENCY',
                        title: '并发泳道',
                      ),
                      ArchiveStagger(
                        index: 0,
                        child: LanesControl(
                          value: n,
                          tierLabel: tierLabel,
                          hintText: _estimateText(n, accounts),
                          onChanged: _set,
                        ),
                      ),
                      const PaperSection(
                        code: '02 / PRESETS',
                        title: '场景档位',
                      ),
                      ArchiveStagger(
                        index: 1,
                        child: PaperGroupCard(
                          dividerIndent: 58,
                          children: [
                            _ModePresetRow(
                              icon: Icons.eco_outlined,
                              title: '静谧省电',
                              subtitle: '适合 1–5 个账号，低发热稳态运行',
                              lanes: 2,
                              selected: n <= 4,
                              onTap: () => _set(2),
                            ),
                            _ModePresetRow(
                              icon: Icons.balance_outlined,
                              title: '均衡推荐',
                              subtitle: '适合十几～几十个账号，兼顾速度与风控',
                              lanes: 6,
                              selected: n >= 5 && n <= 12,
                              onTap: () => _set(6),
                            ),
                            _ModePresetRow(
                              icon: Icons.bolt_rounded,
                              title: '极速扫号',
                              subtitle: '几十上百个账号全速并行，最短耗时完成',
                              lanes: 20,
                              selected: n >= 13,
                              onTap: () => _set(20),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          '调整后自动保存并对下一空位生效，不会中断进行中的领取。',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.45,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 20 通道柱状并发仪表 + `- / 滑轨 / +` 精密控制器。
class LanesControl extends StatelessWidget {
  const LanesControl({
    super.key,
    required this.value,
    required this.onChanged,
    this.tierLabel = '',
    this.hintText = '',
  });

  final int value;
  final ValueChanged<int> onChanged;
  final String tierLabel;
  final String hintText;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final clamped = Store.clampLanes(value);

    return Semantics(
      label: '并发线程',
      value: '$clamped 线程',
      increasedValue: '${(clamped + 1).clamp(1, Store.maxLanes)} 线程',
      decreasedValue: '${(clamped - 1).clamp(1, Store.maxLanes)} 线程',
      onIncrease: () => onChanged(clamped + 1),
      onDecrease: () => onChanged(clamped - 1),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      SmoothCount(
                        value: clamped,
                        style: TextStyle(
                          fontSize: 48,
                          height: 1.0,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.6,
                          color: scheme.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '/ ${Store.maxLanes} 路',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  if (tierLabel.isNotEmpty)
                    PreservedSwitcher(
                      duration: LiziMotion.enter,
                      curve: LiziMotion.springOut,
                      scale: true,
                      slideBegin: const Offset(0, 0.12),
                      child: Container(
                        key: ValueKey(tierLabel),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.13),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          tierLabel,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (hintText.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  hintText,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              // 20 条动态并发柱状电平表（初次进场波浪升起，并支持直接点任意柱子丝滑跳转）
              SizedBox(
                height: 38,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 1; i <= Store.maxLanes; i++) ...[
                      if (i > 1) const SizedBox(width: 4),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => onChanged(i),
                          child: Builder(
                            builder: (context) {
                              final targetH = i <= clamped
                                  ? 14.0 + (i / Store.maxLanes) * 24.0
                                  : 9.0;
                              return PreservedTweenBuilder(
                                begin: LiziMotion.reducedOf(context)
                                    ? targetH
                                    : 6.0,
                                end: targetH,
                                duration: Duration(milliseconds: 340 + i * 16),
                                curve: LiziMotion.springOut,
                                builder: (context, h, _) {
                                  return Container(
                                    height: h.clamp(6.0, 38.0),
                                    decoration: BoxDecoration(
                                      color: i <= clamped
                                          ? Color.lerp(
                                              scheme.primary
                                                  .withValues(alpha: 0.42),
                                              scheme.primary,
                                              i / Store.maxLanes,
                                            )
                                          : scheme.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _StepCircle(
                    icon: Icons.remove_rounded,
                    enabled: clamped > 1,
                    onTap: () => onChanged(clamped - 1),
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        activeTrackColor: scheme.primary,
                        inactiveTrackColor: scheme.surfaceContainerHighest,
                        thumbColor: scheme.primary,
                        overlayColor: scheme.primary.withValues(alpha: 0.12),
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 9,
                        ),
                        tickMarkShape: SliderTickMarkShape.noTickMark,
                      ),
                      child: Slider(
                        value: clamped.toDouble(),
                        min: 1,
                        max: Store.maxLanes.toDouble(),
                        divisions: Store.maxLanes - 1,
                        onChanged: (v) => onChanged(v.round()),
                      ),
                    ),
                  ),
                  _StepCircle(
                    icon: Icons.add_rounded,
                    enabled: clamped < Store.maxLanes,
                    onTap: () => onChanged(clamped + 1),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModePresetRow extends StatelessWidget {
  const _ModePresetRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.lanes,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final int lanes;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: AnimatedContainer(
        duration: LiziMotion.contact,
        color: selected
            ? scheme.primary.withValues(alpha: 0.06)
            : Colors.transparent,
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
        child: Row(
          children: [
            AnimatedContainer(
              duration: LiziMotion.enter,
              curve: LiziMotion.settle,
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: selected
                    ? scheme.primary
                    : scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: 18,
                color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '$lanes 路',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: selected
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 20,
              color: selected
                  ? scheme.primary
                  : scheme.outlineVariant.withValues(alpha: 0.8),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepCircle extends StatelessWidget {
  const _StepCircle({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PressScale(
      enabled: enabled,
      scaleTo: 0.9,
      child: Material(
        color: enabled
            ? scheme.surfaceContainerHigh
            : scheme.surfaceContainerHigh.withValues(alpha: 0.45),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(
              icon,
              size: 18,
              color: enabled
                  ? scheme.onSurface
                  : scheme.onSurfaceVariant.withValues(alpha: 0.35),
            ),
          ),
        ),
      ),
    );
  }
}
