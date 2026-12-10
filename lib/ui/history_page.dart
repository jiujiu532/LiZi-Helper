import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../models.dart';
import '../theme.dart';
import 'home_page.dart';
import 'widgets/lizi_motion.dart';
import 'widgets/milk_glass.dart';
import 'widgets/paper_chrome.dart';

/// 历史：01 概览（14 日圆角柱状节律 + 关键指标一体卡）+ 02 分组会话记录。
/// 账号筛选收进优雅的底部莫奈选择弹层（适配 3 个到 100 个账号）。
class HistoryPage extends StatefulWidget {
  const HistoryPage({
    super.key,
    this.store,
    this.controller,
    this.active = true,
    this.visitEpoch = 0,
  });

  final Store? store;
  final HomeController? controller;
  final bool active;
  final int visitEpoch;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late Store _store;
  bool _loading = true;
  String? _error;
  String? _filterAccountId;

  @override
  void initState() {
    super.initState();
    _store = widget.store ?? Store();
    widget.controller?.addListener(_onLogs);
    _load();
  }

  @override
  void didUpdateWidget(HistoryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onLogs);
      widget.controller?.addListener(_onLogs);
    }
    if (oldWidget.store != widget.store && widget.store != null) {
      _store = widget.store!;
    }
    if (!oldWidget.active && widget.active && mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onLogs);
    super.dispose();
  }

  void _onLogs() {
    if (mounted && widget.active) setState(() {});
  }

  Future<void> _load({bool showSpinner = false}) async {
    if (showSpinner && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      if (widget.store == null) {
        await _store.load();
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '读取历史失败：$e';
      });
    }
  }

  String? get _activeFilter {
    final id = _filterAccountId;
    if (id == null) return null;
    if (_store.accounts.any((a) => a.id == id)) return id;
    return null;
  }

  String get _activeFilterLabel {
    final id = _activeFilter;
    if (id == null) return '全部账号';
    for (final a in _store.accounts) {
      if (a.id == id) return _shortAccountLabel(a);
    }
    return '全部账号';
  }

  List<Session> get _visibleSessions {
    final all = List<Session>.from(_store.sessions);
    all.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final id = _activeFilter;
    if (id == null) return all;
    return [for (final s in all) if (s.accountId == id) s];
  }

  /// 单趟 O(S) 统计近 14 日每日领取总数，避免 14×S 重复全表扫描。
  List<({DateTime day, int count})> get _last14Days {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day)
        .subtract(const Duration(days: 13));
    final filter = _activeFilter;
    String key(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final dayKeys = <String>[
      for (var i = 0; i < 14; i++) key(start.add(Duration(days: i))),
    ];
    final perDayAcc = <String, Map<String, int>>{
      for (final k in dayKeys) k: <String, int>{},
    };
    for (final s in _store.sessions) {
      if (!s.ok) continue;
      if (filter != null && s.accountId != filter) continue;
      final dk = key(s.startedAt.toLocal());
      final accMap = perDayAcc[dk];
      if (accMap == null) continue;
      final n =
          s.toCount > 0 ? s.toCount : (s.dailyLimit > 0 ? s.dailyLimit : 1);
      final prev = accMap[s.accountId] ?? 0;
      if (n > prev) accMap[s.accountId] = n;
    }

    return [
      for (var i = 0; i < 14; i++)
        (() {
          final d = start.add(Duration(days: i));
          var sum = 0;
          for (final v in perDayAcc[dayKeys[i]]!.values) {
            sum += v;
          }
          return (day: d, count: sum);
        })(),
    ];
  }

  void _openLogs() {
    final logs = widget.controller?.snapshot.claimLogs ?? const <ClaimLogLine>[];
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final sheetBg =
        dark ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final bottom = MediaQuery.paddingOf(ctx).bottom;
        return Container(
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.45),
              width: 0.7,
            ),
          ),
          padding: EdgeInsets.fromLTRB(20, 12, 20, bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text(
                    '领取日志',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${logs.length} 条',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (logs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      '还没有本次会话的领取日志',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(ctx).height * 0.5,
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: logs.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 14,
                      thickness: 0.5,
                      color: scheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                    itemBuilder: (_, idx) {
                      final line = logs[logs.length - 1 - idx];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (line.at != null)
                            Text(
                              _fmtClock(line.at!),
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          const SizedBox(height: 2),
                          Text(
                            line.message,
                            style: TextStyle(
                              fontSize: 13,
                              color: scheme.onSurface,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openFilterSheet() async {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final sheetBg =
        dark ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final bottom = MediaQuery.paddingOf(ctx).bottom;
        return Container(
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.45),
              width: 0.7,
            ),
          ),
          padding: EdgeInsets.fromLTRB(20, 12, 20, bottom + 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                '按账号筛选记录',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.45,
                ),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    _FilterOptionRow(
                      title: '全部账号',
                      subtitle: '合并展示 ${_store.accounts.length} 个账号的数据',
                      selected: _activeFilter == null,
                      onTap: () => Navigator.of(ctx).pop('__ALL__'),
                    ),
                    for (final a in _store.accounts)
                      _FilterOptionRow(
                        title: _shortAccountLabel(a),
                        subtitle: a.email,
                        selected: _activeFilter == a.id,
                        onTap: () => Navigator.of(ctx).pop(a.id),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
    if (picked == null || !mounted) return;
    LiziHaptics.selection(context);
    setState(() {
      _filterAccountId = picked == '__ALL__' ? null : picked;
    });
  }

  void _confirmClearSessions() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空会话记录'),
        content: const Text('所有会话记录都会删掉，趋势与统计也会归零。确定吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await _store.clearSessions();
              if (mounted) setState(() {});
            },
            child: const Text('清空'),
          ),
        ],
      ),
    );
  }

  String _emailFor(String accountId) {
    for (final a in _store.accounts) {
      if (a.id == accountId) {
        return a.email.isEmpty ? _shortId(accountId) : a.email;
      }
    }
    return _shortId(accountId);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final n = widget.controller?.snapshot.claimLogs.length ?? 0;

    return Scaffold(
      body: ArchiveGridBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LiziMasthead(
                title: '历史',
                code: '03 / RECORDS',
                actions: [
                  if (_store.accounts.isNotEmpty) ...[
                    PressScale(
                      scaleTo: 0.94,
                      child: MilkGlassSurface(
                        borderRadius: BorderRadius.circular(21),
                        blurSigma: 14,
                        opacity: 0.80,
                        subtleShadow: true,
                        liveBlur: false,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(21),
                          onTap: _openFilterSheet,
                          child: SizedBox(
                            height: 42,
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 88),
                                    child: Text(
                                      _activeFilterLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: _activeFilter != null
                                            ? scheme.primary
                                            : scheme.onSurface,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 17,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  PaperCircleButton(
                    tooltip: '领取日志',
                    onPressed: _openLogs,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Icon(
                          Icons.article_outlined,
                          size: 19,
                          color: scheme.onSurface,
                        ),
                        if (n > 0)
                          Positioned(
                            right: -6,
                            top: -6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.primary,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                n > 99 ? '99' : '$n',
                                style: TextStyle(
                                  fontSize: 9,
                                  height: 1.1,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onPrimary,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              Expanded(child: ScrollEdgeMist(child: _buildBody())),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return _MessageCard(
        icon: Icons.error_outline,
        title: '加载失败',
        detail: _error!,
        action: FilledButton(
          onPressed: () => _load(showSpinner: true),
          child: const Text('重试'),
        ),
      );
    }
    if (_store.sessions.isEmpty) {
      return const _MessageCard(
        icon: Icons.history_outlined,
        title: '还没有领取记录',
        detail: '首页领过一次之后，近 14 天节律与每次会话会出现在这里。',
      );
    }

    final sessions = _visibleSessions;
    final days14 = _last14Days;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        primary: false,
        padding: EdgeInsets.fromLTRB(
          16,
          2,
          16,
          LiziTheme.dockClearance(context),
        ),
        children: [
          const PaperSection(
            code: '01 / OVERVIEW',
            title: '近 14 日概览',
          ),
          ArchiveStagger(
            index: 0,
            epoch: widget.visitEpoch,
            child: _OverviewUnifiedCard(
              days: days14,
              sessions: sessions,
              accountCount: _store.accounts.length,
              motionEpoch: widget.visitEpoch,
            ),
          ),
          PaperSection(
            code: '02 / SESSIONS',
            title: '会话记录',
            trailing: sessions.isEmpty
                ? null
                : TextButton.icon(
                    onPressed: _confirmClearSessions,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 15),
                    label: const Text(
                      '清空',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
          ),
          if (sessions.isEmpty)
            const _MessageCard(
              icon: Icons.filter_alt_off_outlined,
              title: '这个号还没有记录',
              detail: '切换其他账号筛选，或先去领取一次。',
              compact: true,
            )
          else
            ArchiveStagger(
              index: 1,
              epoch: widget.visitEpoch,
              child: PaperGroupCard(
                dividerIndent: 16,
                children: [
                  for (final s in sessions)
                    _SessionTile(
                      session: s,
                      email: _emailFor(s.accountId),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 一体化概览卡：上方 14 日圆角柱状图（与首页 7 日节律同系，彻底消除尖刺折线）+ 下方 6 格核心数据。
class _OverviewUnifiedCard extends StatelessWidget {
  const _OverviewUnifiedCard({
    required this.days,
    required this.sessions,
    required this.accountCount,
    this.motionEpoch = 0,
  });

  final List<({DateTime day, int count})> days;
  final List<Session> sessions;
  final int accountCount;
  final int motionEpoch;

  String _fmtDuration(Duration d) {
    if (d <= Duration.zero) return '<1s';
    if (d.inHours > 0) return '${d.inHours}h ${d.inMinutes % 60}m';
    if (d.inMinutes > 0) return '${d.inMinutes}m ${d.inSeconds % 60}s';
    if (d.inSeconds > 0) return '${d.inSeconds}s';
    return '${d.inMilliseconds}ms';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    var maxCount = 1;
    var sum14 = 0;
    for (final d in days) {
      if (d.count > maxCount) maxCount = d.count;
      sum14 += d.count;
    }

    final total = sessions.length;
    var ok = 0;
    final totalMs = sessions.fold<int>(0, (sum, s) {
      final end = s.endedAt ?? s.startedAt;
      return sum + end.difference(s.startedAt).inMilliseconds.clamp(0, 1 << 60);
    });
    for (final s in sessions) {
      if (s.ok) ok++;
    }
    final rate = total == 0 ? 0 : (ok * 100 / total);
    final rateText = rate == rate.roundToDouble()
        ? '${rate.toInt()}%'
        : '${rate.toStringAsFixed(1)}%';

    final cells = <(String, String, bool)>[
      ('累计会话', '$total', false),
      ('累计耗时', _fmtDuration(Duration(milliseconds: totalMs)), false),
      ('成功率', total == 0 ? '—' : rateText, true),
      ('成功次数', '$ok', false),
      ('失败次数', '${total - ok}', false),
      ('总账号数', '$accountCount', false),
    ];

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 上半：14 日圆角柱状节律图
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '每日领取分布',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '14 日共 $sum14 次',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 92,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < days.length; i++) ...[
                        if (i > 0) const SizedBox(width: 5),
                        Expanded(
                          child: Tooltip(
                            message:
                                '${days[i].day.month}/${days[i].day.day}  ${days[i].count} 次',
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (days[i].count > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Text(
                                      '${days[i].count}',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w700,
                                        color: scheme.primary,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                PreservedTweenBuilder(
                                  key: ValueKey('hist-bar-$motionEpoch-$i'),
                                  begin: LiziMotion.reducedOf(context)
                                      ? 1.0
                                      : 0.0,
                                  end: 1.0,
                                  duration: Duration(
                                    milliseconds: 420 + i * 24,
                                  ),
                                  curve: LiziMotion.springOut,
                                  builder: (context, rise, _) {
                                    final targetH = days[i].count > 0
                                        ? math.max(
                                            14.0,
                                            (days[i].count / maxCount) * 70.0,
                                          )
                                        : 6.0;
                                    final h = 6.0 +
                                        (targetH - 6.0) *
                                            rise.clamp(0.0, 1.08);
                                    return Container(
                                      width: double.infinity,
                                      height: h.clamp(6.0, 72.0),
                                      decoration: BoxDecoration(
                                        color: days[i].count > 0
                                            ? scheme.primary.withValues(
                                                alpha: 0.45 +
                                                    (days[i].count / maxCount) *
                                                        0.55,
                                              )
                                            : scheme.surfaceContainerHighest,
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final idx in const [0, 4, 9, 13])
                      Text(
                        '${days[idx].day.month}/${days[idx].day.day}',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          color: idx == 13
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                          fontWeight:
                              idx == 13 ? FontWeight.w700 : FontWeight.w400,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Divider(
            height: 0.6,
            thickness: 0.6,
            indent: 16,
            endIndent: 16,
            color: scheme.outlineVariant.withValues(alpha: 0.45),
          ),
          // 下半：6 格精简数据
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 15),
            child: Column(
              children: [
                Row(
                  children: [
                    for (var i = 0; i < 3; i++)
                      Expanded(
                        child: _HistoryStatCell(
                          label: cells[i].$1,
                          value: cells[i].$2,
                          accent: cells[i].$3,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (var i = 3; i < 6; i++)
                      Expanded(
                        child: _HistoryStatCell(
                          label: cells[i].$1,
                          value: cells[i].$2,
                          accent: cells[i].$3,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterOptionRow extends StatelessWidget {
  const _FilterOptionRow({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected ? scheme.primary : scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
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

class _HistoryStatCell extends StatelessWidget {
  const _HistoryStatCell({
    required this.label,
    required this.value,
    this.accent = false,
  });

  final String label;
  final String value;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 17,
            height: 1.15,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: accent ? scheme.primary : scheme.onSurface,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({required this.session, required this.email});

  final Session session;
  final String email;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = session;
    final t = s.startedAt.toLocal();
    final end = s.endedAt?.toLocal();
    final took = end?.difference(s.startedAt.toLocal());
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    _fmtDateTime(t),
                    if (took != null) _fmtSessionDuration(took),
                  ].join('  ·  '),
                  style: TextStyle(
                    fontSize: 11.5,
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                s.dailyLimit > 0 ? '${s.toCount}/${s.dailyLimit}' : '${s.toCount}',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: scheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                decoration: BoxDecoration(
                  color: (s.ok ? scheme.primary : scheme.error)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  s.ok ? '成功' : '未完成',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: s.ok ? scheme.primary : scheme.error,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.icon,
    required this.title,
    required this.detail,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String detail;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final inner = Card(
      child: Padding(
        padding:
            EdgeInsets.fromLTRB(20, compact ? 20 : 36, 20, compact ? 20 : 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 36, color: scheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (action != null) ...[
              const SizedBox(height: 16),
              action!,
            ],
          ],
        ),
      ),
    );
    if (compact) return inner;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: inner,
      ),
    );
  }
}

String _shortAccountLabel(Account a) {
  final nick = a.nickname.trim();
  final raw = nick.isNotEmpty ? nick : a.email.trim();
  final at = raw.indexOf('@');
  if (at > 0) return raw.substring(0, at);
  return raw.isEmpty ? '账号' : raw;
}

String _shortId(String id) {
  if (id.isEmpty) return '未知账号';
  if (id.length <= 10) return id;
  return '${id.substring(0, 8)}…';
}

String _fmtDateTime(DateTime t) {
  final m = t.month.toString().padLeft(2, '0');
  final d = t.day.toString().padLeft(2, '0');
  final hh = t.hour.toString().padLeft(2, '0');
  final mm = t.minute.toString().padLeft(2, '0');
  return '$m.$d  $hh:$mm';
}

String _fmtClock(DateTime t) {
  final h = t.hour.toString().padLeft(2, '0');
  final m = t.minute.toString().padLeft(2, '0');
  final s = t.second.toString().padLeft(2, '0');
  return '$h:$m:$s';
}

String _fmtSessionDuration(Duration d) {
  if (d <= Duration.zero) return '<1s';
  if (d.inHours > 0) return '${d.inHours}h ${d.inMinutes % 60}m';
  if (d.inMinutes > 0) return '${d.inMinutes}m ${d.inSeconds % 60}s';
  if (d.inSeconds > 0) return '${d.inSeconds}s';
  final ms = d.inMilliseconds;
  if (ms >= 100) return '${(ms / 1000).toStringAsFixed(1)}s';
  return '${ms}ms';
}
