import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import 'lizi_motion.dart';

/// 当前外观，由 [MyApp] 注入。
class PaletteScope extends InheritedWidget {
  const PaletteScope({super.key, required this.palette, required super.child});

  final LiziPalette palette;

  static LiziPalette of(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<PaletteScope>()?.palette ??
        LiziTheme.paperSage;
  }

  @override
  bool updateShouldNotify(PaletteScope oldWidget) =>
      oldWidget.palette.id != palette.id ||
      oldWidget.palette.seed != palette.seed;
}

/// GitHub 贡献图：近一年、列是周、可横滑、无滚动条。蛇只在可见周上走。
class ClaimHeatmap extends StatefulWidget {
  const ClaimHeatmap({super.key, required this.days});

  final List<({DateTime day, int count})> days;

  @override
  State<ClaimHeatmap> createState() => _ClaimHeatmapState();
}

class _ClaimHeatmapState extends State<ClaimHeatmap>
    with SingleTickerProviderStateMixin {
  static const _gap = 3.0;
  static const _cell = 11.0;
  static const _labelW = 22.0;
  static const _monthH = 20.0;
  static const _weekLabels = ['一', '二', '三', '四', '五', '六', '日'];
  static const _months = [
    '1月',
    '2月',
    '3月',
    '4月',
    '5月',
    '6月',
    '7月',
    '8月',
    '9月',
    '10月',
    '11月',
    '12月',
  ];
  static const _snakeLen = 5;

  late final AnimationController _tick;
  late final ScrollController _scroll;
  List<_Cell> _cells = const [];
  List<int> _path = const [];
  int _maxCount = 0;
  int _weeks = 0;
  int _head = 0;
  int _visStart = 0;
  int _visEnd = 0;
  bool _didJump = false;
  int _yearTotal = 0;

  double get _stride => _cell + _gap;

  @override
  void initState() {
    super.initState();
    _scroll = ScrollController()..addListener(_onScroll);
    _tick = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
      animationBehavior: AnimationBehavior.preserve,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() {
            if (_path.isNotEmpty) {
              _head = (_head + 1) % _path.length;
            }
          });
          _tick.forward(from: 0);
        }
      });
    _rebuild(widget.days);
    _tick.forward();
  }

  @override
  void didUpdateWidget(ClaimHeatmap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.days, widget.days)) {
      _rebuild(widget.days);
    }
  }

  @override
  void dispose() {
    _tick.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _rebuild(List<({DateTime day, int count})> days) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final thisMonday = today.subtract(Duration(days: today.weekday - 1));
    final startMonday = thisMonday.subtract(const Duration(days: 7 * 52));
    final map = <String, int>{};
    for (final d in days) {
      final k = DateTime(d.day.year, d.day.month, d.day.day);
      map['${k.year}-${k.month}-${k.day}'] = d.count;
    }
    final padded = <_Cell>[
      for (var w = 0; w < 53; w++)
        for (var d = 0; d < 7; d++)
          _cellFor(startMonday.add(Duration(days: w * 7 + d)), today, map),
    ];
    _cells = padded;
    _weeks = 53;
    _maxCount = padded.fold<int>(0, (m, c) => c.count > m ? c.count : m);
    _yearTotal = padded.fold<int>(0, (s, c) => s + c.count);
    _didJump = false;
    _visStart = math.max(0, _weeks - 20);
    _visEnd = _weeks;
    _refreshPath();
    _head = 0;
  }

  static _Cell _cellFor(DateTime day, DateTime today, Map<String, int> map) {
    if (day.isAfter(today)) return const _Cell.empty();
    final k = '${day.year}-${day.month}-${day.day}';
    return _Cell(day: day, count: map[k] ?? 0);
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    _updateVisible(_scroll.position.viewportDimension);
  }

  void _updateVisible(double viewportW) {
    if (_weeks == 0) return;
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    final start = (offset / _stride).floor().clamp(0, _weeks - 1);
    final end = ((offset + viewportW) / _stride).ceil().clamp(1, _weeks);
    if (start == _visStart && end == _visEnd) return;
    setState(() {
      _visStart = start;
      _visEnd = end;
      _refreshPath();
      _head = 0;
    });
  }

  void _refreshPath() {
    _path = _snakePath(_cells, _weeks, _visStart, _visEnd);
  }

  /// 只在当前可见列上蛇形走（上→下，下一列下→上）。
  static List<int> _snakePath(
    List<_Cell> cells,
    int weeks,
    int visStart,
    int visEnd,
  ) {
    final out = <int>[];
    final from = visStart.clamp(0, weeks);
    final to = visEnd.clamp(from, weeks);
    for (var w = from; w < to; w++) {
      if ((w - from).isEven) {
        for (var d = 0; d < 7; d++) {
          final i = w * 7 + d;
          if (i < cells.length && cells[i].day != null) out.add(i);
        }
      } else {
        for (var d = 6; d >= 0; d--) {
          final i = w * 7 + d;
          if (i < cells.length && cells[i].day != null) out.add(i);
        }
      }
    }
    return out;
  }

  Color _fill(LiziPalette p, int count) {
    if (count <= 0) return p.heatEmpty;
    if (_maxCount <= 1) return p.heat3;
    final t = count / _maxCount;
    if (t < 0.34) return p.heat1;
    if (t < 0.67) return p.heat2;
    return p.heat3;
  }

  /// 仅在完全可见的列上标注月份，杜绝左缘残字裁切与右缘 "12月" 截断。
  List<(int, String)> _monthMarks() {
    if (_weeks <= 0 || _cells.isEmpty) return const [];
    final firstFull = _scroll.hasClients
        ? (_scroll.offset / _stride).ceil().clamp(0, _weeks - 1)
        : _visStart.clamp(0, _weeks - 1);
    final to = _visEnd.clamp(firstFull + 1, _weeks);
    final out = <(int, String)>[];
    int? lastMonth;
    int? lastYear;
    for (var w = firstFull; w < to; w++) {
      final day = _weekFirstDay(w);
      if (day == null) continue;
      if (lastMonth == day.month && lastYear == day.year) continue;
      if (out.isNotEmpty && w - out.last.$1 < 3) continue;
      out.add((w, _months[day.month - 1]));
      lastMonth = day.month;
      lastYear = day.year;
    }
    return out;
  }

  DateTime? _weekFirstDay(int week) {
    if (week < 0 || week >= _weeks) return null;
    for (var d = 0; d < 7; d++) {
      final i = week * 7 + d;
      if (i >= _cells.length) break;
      final day = _cells[i].day;
      if (day != null) return day;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final p = PaletteScope.of(context);
    final reduce = LiziMotion.reducedOf(context);
    final snake = <int, int>{};
    if (!reduce && _path.isNotEmpty) {
      for (var k = 0; k < math.min(_snakeLen, _path.length); k++) {
        snake[_path[(_head - k + _path.length) % _path.length]] = k;
      }
    }
    final weeks = _weeks < 1 ? 1 : _weeks;
    final gridW = weeks * _stride - _gap + 18;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '近一年领取',
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                Text(
                  _yearTotal == 0 ? '还没有成功领取' : '$_yearTotal 次',
                  style: text.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _labelW,
                  child: Column(
                    children: [
                      const SizedBox(height: _monthH),
                      for (var d = 0; d < 7; d++) ...[
                        if (d > 0) const SizedBox(height: _gap),
                        SizedBox(
                          height: _cell,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              _weekLabels[d],
                              style: text.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontSize: 9,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted || !_scroll.hasClients) return;
                        if (!_didJump) {
                          _didJump = true;
                          _scroll.jumpTo(_scroll.position.maxScrollExtent);
                        }
                        _updateVisible(constraints.maxWidth);
                      });
                      return ScrollConfiguration(
                        behavior: ScrollConfiguration.of(context).copyWith(
                          scrollbars: false,
                          overscroll: false,
                        ),
                        child: SingleChildScrollView(
                          controller: _scroll,
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(
                            parent: AlwaysScrollableScrollPhysics(),
                          ),
                          child: SizedBox(
                            width: gridW,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  height: _monthH,
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      for (final mark in _monthMarks())
                                        Positioned(
                                          left: math.min(
                                            mark.$1 * _stride,
                                            math.max(0.0, gridW - 26),
                                          ),
                                          child: Text(
                                            mark.$2,
                                            style: text.labelSmall?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w500,
                                              height: 1.2,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                for (var d = 0; d < 7; d++) ...[
                                  if (d > 0) const SizedBox(height: _gap),
                                  Row(
                                    children: [
                                      for (var w = 0; w < weeks; w++) ...[
                                        if (w > 0) const SizedBox(width: _gap),
                                        SizedBox(
                                          width: _cell,
                                          height: _cell,
                                          child: _dot(p, w * 7 + d, snake),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  '较少',
                  style: text.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 6),
                _Swatch(color: p.heatEmpty),
                const SizedBox(width: 2),
                _Swatch(color: p.heat1),
                const SizedBox(width: 2),
                _Swatch(color: p.heat2),
                const SizedBox(width: 2),
                _Swatch(color: p.heat3),
                const SizedBox(width: 6),
                Text(
                  '更多',
                  style: text.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _dot(LiziPalette p, int index, Map<int, int> snake) {
    if (index < 0 || index >= _cells.length) {
      return const SizedBox.expand();
    }
    final cell = _cells[index];
    if (cell.day == null) {
      return const SizedBox.expand();
    }
    final today = DateTime.now();
    final isToday = cell.day!.year == today.year &&
        cell.day!.month == today.month &&
        cell.day!.day == today.day;
    var fill = _fill(p, cell.count);
    final snakePos = snake[index];
    if (snakePos != null) {
      final t = 1.0 - (snakePos / _snakeLen);
      fill = Color.lerp(p.heat1, p.snake, t.clamp(0.35, 1))!;
    }
    return Tooltip(
      message: '${cell.day!.year}/${cell.day!.month}/${cell.day!.day}  ${cell.count} 次',
      child: AnimatedContainer(
        duration: LiziMotion.contact,
        curve: LiziMotion.ease,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(3),
          border: isToday ? Border.all(color: p.snake, width: 1.1) : null,
        ),
      ),
    );
  }
}

class _Cell {
  const _Cell({this.day, this.count = 0});
  const _Cell.empty()
      : day = null,
        count = 0;
  final DateTime? day;
  final int count;
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
