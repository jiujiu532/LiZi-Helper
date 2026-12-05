import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../models.dart';
import '../theme.dart';
import 'widgets/heatmap.dart';
import 'home_page.dart';
import 'widgets/paper_chrome.dart';

/// 历史：近 14 日成功次数 + 会话。日志从右上角圆钮打开。
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, this.store, this.controller});

  final Store? store;
  final HomeController? controller;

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
  void dispose() {
    widget.controller?.removeListener(_onLogs);
    super.dispose();
  }

  void _onLogs() {
    if (mounted) setState(() {});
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

  List<Session> get _visibleSessions {
    final all = List<Session>.from(_store.sessions);
    all.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final id = _activeFilter;
    if (id == null) return all;
    return [for (final s in all) if (s.accountId == id) s];
  }

  List<DateTime> get _axisDays {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day)
        .subtract(const Duration(days: 13));
    return [for (var i = 0; i < 14; i++) start.add(Duration(days: i))];
  }

  List<_Series> get _series {
    final days = _axisDays;
    String key(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final filter = _activeFilter;
    if (filter == null) {
      return [
        _Series(
          id: 'all',
          label: '全部',
          colorIndex: 0,
          points: [
            for (final d in days)
              (
                day: d,
                count: _claimedOnDay(null, key(d)),
              ),
          ],
        ),
      ];
    }
    Account? acc;
    for (final a in _store.accounts) {
      if (a.id == filter) {
        acc = a;
        break;
      }
    }
    final label = acc == null
        ? _emailFor(filter)
        : (acc.nickname.trim().isNotEmpty
            ? acc.nickname.trim()
            : _emailFor(filter));
    return [
      _Series(
        id: filter,
        label: label,
        colorIndex: 0,
        points: [
          for (final d in days)
            (
              day: d,
              count: _claimedOnDay(filter, key(d)),
            ),
        ],
      ),
    ];
  }

  /// 当天领到的次数：同号多次会话只取当日最大累计。
  /// 「全部」三个号各 3/3 就是 9，不是 3 条会话。
  int _claimedOnDay(String? accountId, String dayKey) {
    return Store.claimedOnDay(_store.sessions, accountId, dayKey);
  }

  void _openLogs() {
    final logs = widget.controller?.snapshot.claimLogs ?? const <ClaimLogLine>[];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PaperSection(
                  code: 'LIVE / LOG',
                  title: '领取日志',
                  subtitle: '本次运行里的领取过程，关掉 App 不会保留。',
                ),
                if (logs.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 24),
                    child: Text('还没有领取过程。点首页领取后会写到这里。'),
                  )
                else
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(ctx).height * 0.5,
                    ),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final line in logs.reversed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (line.at != null)
                                  Text(
                                    _fmtClock(line.at!),
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11,
                                      color: Theme.of(ctx)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                                  ),
                                Text(line.message),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final n = widget.controller?.snapshot.claimLogs.length ?? 0;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LiziMasthead(
              title: '历史',
              code: 'PERSONAL / RECORDS',
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '日志',
                        style: TextStyle(
                          fontSize: 9,
                          letterSpacing: 1.2,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      PaperCircleButton(
                        tooltip: '领取日志',
                        onPressed: _openLogs,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Icon(
                              Icons.article_outlined,
                              size: 18,
                              color: scheme.onSurface,
                            ),
                            if (n > 0)
                              Positioned(
                                right: -7,
                                top: -7,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: scheme.onSurface,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    n > 99 ? '99' : '$n',
                                    style: TextStyle(
                                      fontSize: 9,
                                      height: 1.1,
                                      color: scheme.surface,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Expanded(child: _buildBody()),
          ],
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
        detail: '首页领过一次之后，近 14 天和每次会话会出现在这里。',
      );
    }

    final sessions = _visibleSessions;
    final series = _series;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        primary: false,
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          LiziTheme.dockClearance(context),
        ),
        children: [
          if (_store.accounts.isNotEmpty) ...[
            _AccountFilterBar(
              accounts: _store.accounts,
              selectedId: _activeFilter,
              onChanged: (id) => setState(() => _filterAccountId = id),
            ),
            const SizedBox(height: 12),
          ],
          _LineCard(series: series, days: _axisDays),
          PaperSection(
            code: 'SESSIONS',
            title: '会话',
            subtitle: '每次领取一条。',
            trailing: PaperCircleButton(
              tooltip: '清空会话记录',
              onPressed: sessions.isEmpty ? null : _confirmClearSessions,
              backgroundColor: const Color(0xFFFCE7F3),
              foregroundColor: const Color(0xFFBE123C),
              child: const Icon(Icons.delete_outline, size: 18),
            ),
          ),
          _SessionStats(
            sessions: sessions,
            accountCount: _store.accounts.length,
          ),
          if (sessions.isEmpty)
            const _MessageCard(
              icon: Icons.filter_alt_off_outlined,
              title: '这个号没有记录',
              detail: '换筛选，或先领取一次。',
              compact: true,
            )
          else
            for (final s in sessions) ...[
              _SessionTile(
                session: s,
                email: _emailFor(s.accountId),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }

  void _confirmClearSessions() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空会话记录'),
        content: const Text('所有会话记录都会删掉，热力图和统计也会归零。确定吗？'),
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
}

String _shortId(String id) {
  if (id.isEmpty) return '未知账号';
  if (id.length <= 10) return id;
  return '${id.substring(0, 8)}…';
}

class _Series {
  const _Series({
    required this.id,
    required this.label,
    required this.colorIndex,
    required this.points,
  });

  final String id;
  final String label;
  final int colorIndex;
  final List<({DateTime day, int count})> points;
}

/// 折线颜色跟当前调色板走：由浅到深取热度色阶，首列用主题主色。
List<Color> _lineColorsOf(LiziPalette pal) => [
      pal.seed,
      pal.heat1,
      pal.heat2,
      pal.heat3,
      pal.snake,
    ];

class _AccountFilterBar extends StatelessWidget {
  const _AccountFilterBar({
    required this.accounts,
    required this.selectedId,
    required this.onChanged,
  });

  final List<Account> accounts;
  final String? selectedId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return PaperChoice<String?>(
      value: selectedId,
      options: {
        null: '全部',
        for (final a in accounts)
          a.id: a.nickname.trim().isNotEmpty
              ? a.nickname.trim()
              : a.email,
      },
      onChanged: onChanged,
    );
  }
}

class _LineCard extends StatelessWidget {
  const _LineCard({required this.series, required this.days});

  final List<_Series> series;
  final List<DateTime> days;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lineColors = _lineColorsOf(PaletteScope.of(context));
    var maxCount = 1;
    for (final s in series) {
      for (final p in s.points) {
        if (p.count > maxCount) maxCount = p.count;
      }
    }
    final yInterval = maxCount > 8 ? (maxCount / 4).ceilToDouble() : 1.0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 176,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: (days.length - 1).toDouble(),
                  minY: 0,
                  maxY: maxCount.toDouble(),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipColor: (_) => scheme.inverseSurface,
                      getTooltipItems: (spots) {
                        return [
                          for (final spot in spots)
                            LineTooltipItem(
                              '${series[spot.barIndex].label}  ${spot.y.toInt()}',
                              TextStyle(
                                color: scheme.onInverseSurface,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ];
                      },
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 22,
                        interval: yInterval,
                        getTitlesWidget: (value, meta) {
                          if (value != value.roundToDouble()) {
                            return const SizedBox.shrink();
                          }
                          return Text(
                            '${value.toInt()}',
                            style: TextStyle(
                              fontSize: 10,
                              color: scheme.onSurfaceVariant,
                            ),
                          );
                        },
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 22,
                        interval: 3,
                        getTitlesWidget: (value, meta) {
                          final i = value.round();
                          if (i < 0 || i >= days.length) {
                            return const SizedBox.shrink();
                          }
                          if (i % 3 != 0 && i != days.length - 1) {
                            return const SizedBox.shrink();
                          }
                          final d = days[i];
                          return SideTitleWidget(
                            meta: meta,
                            space: 4,
                            child: Text(
                              '${d.month}/${d.day}',
                              style: TextStyle(
                                fontSize: 10,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: yInterval,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: scheme.outlineVariant,
                      strokeWidth: 0.6,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  lineBarsData: [
                    for (final s in series)
                      LineChartBarData(
                        spots: [
                          for (var i = 0; i < s.points.length; i++)
                            FlSpot(i.toDouble(), s.points[i].count.toDouble()),
                        ],
                        isCurved: false,
                        color: lineColors[s.colorIndex % lineColors.length],
                        barWidth: 1.8,
                        dotData: FlDotData(
                          show: true,
                          getDotPainter: (spot, percent, bar, index) {
                            return FlDotCirclePainter(
                              radius: 2.6,
                              color: bar.color ?? scheme.primary,
                              strokeWidth: 0,
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (series.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  for (final s in series)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 10,
                          height: 2,
                          color: lineColors[s.colorIndex % lineColors.length],
                        ),
                        const SizedBox(width: 6),
                        Text(
                          s.label,
                          style: TextStyle(
                            fontSize: 11,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 会话统计块：累计次数 / 耗时 / 成败 / 成功率 / 账号数。
class _SessionStats extends StatelessWidget {
  const _SessionStats({required this.sessions, required this.accountCount});

  final List<Session> sessions;
  final int accountCount;

  String _fmtDuration(Duration d) {
    if (d <= Duration.zero) return '<1s';
    if (d.inHours > 0) return '${d.inHours}h ${d.inMinutes % 60}m';
    if (d.inMinutes > 0) return '${d.inMinutes}m ${d.inSeconds % 60}s';
    if (d.inSeconds > 0) return '${d.inSeconds}s';
    final ms = d.inMilliseconds;
    if (ms >= 100) return '${(ms / 1000).toStringAsFixed(1)}s';
    return '${ms}ms';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = sessions.length;
    var ok = 0;
    final totalMs = sessions.fold<int>(
      0,
      (sum, s) {
        final end = s.endedAt ?? s.startedAt;
        return sum + end.difference(s.startedAt).inMilliseconds.clamp(0, 1 << 60);
      },
    );
    for (final s in sessions) {
      if (s.ok) ok++;
    }
    final rate = total == 0 ? 0 : (ok * 100 / total);
    final rateText = rate == rate.roundToDouble()
        ? '${rate.toInt()}%'
        : '${rate.toStringAsFixed(1)}%';
    final cells = <(String, String)>[
      ('累计次数', '$total'),
      ('累计耗时', _fmtDuration(Duration(milliseconds: totalMs))),
      ('成功次数', '$ok'),
      ('失败次数', '${total - ok}'),
      ('成功率', total == 0 ? '—' : rateText),
      ('总账号数', '$accountCount'),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Wrap(
          spacing: 0,
          runSpacing: 12,
          children: [
            for (final (label, value) in cells)
              SizedBox(
                width: (MediaQuery.sizeOf(context).width - 64) / 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 11,
                        letterSpacing: 0.4,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      _fmtDateTime(t),
                      if (took != null) _fmtSessionDuration(took),
                    ].join('  ·  '),
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      letterSpacing: 0.4,
                      color: scheme.onSurfaceVariant,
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
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  s.ok ? '成功' : '未完成',
                  style: TextStyle(
                    fontSize: 12,
                    color: s.ok ? scheme.onSurface : scheme.error,
                  ),
                ),
              ],
            ),
          ],
        ),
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
        padding: EdgeInsets.fromLTRB(20, compact ? 20 : 36, 20, compact ? 20 : 36),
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
