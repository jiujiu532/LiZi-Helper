import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../models.dart';
import '../native/helper_channel.dart';
import '../theme.dart';
import 'widgets/lizi_motion.dart';
import 'widgets/milk_glass.dart';
import 'widgets/paper_chrome.dart';
import 'widgets/paper_icons.dart';

/// 方案 B：默关；每天 HH:mm 或每隔 N 分钟（N≥30）。本页不领奖。
class SchedulePage extends StatefulWidget {
  const SchedulePage({super.key, this.store, this.channel});

  final Store? store;
  final HelperChannel? channel;

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage>
    with WidgetsBindingObserver {
  Store? _store;
  late final HelperChannel _channel;
  final _intervalCtrl = TextEditingController();

  bool _saving = false;
  bool _enabled = false;
  String _mode = 'daily';
  TimeOfDay _daily = const TimeOfDay(hour: 9, minute: 5);
  bool _canExact = true;
  String? _intervalError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _channel = widget.channel ?? HelperChannel();
    final store = widget.store;
    if (store != null) {
      _applyStore(store);
    } else {
      unawaited(_loadStore());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_refreshExact());
    });
  }

  void _applyStore(Store store) {
    final s = store.schedule;
    _store = store;
    _enabled = s.enabled;
    _mode = s.mode == 'interval' ? 'interval' : 'daily';
    _daily = TimeOfDay(hour: s.hour, minute: s.minute);
    _intervalCtrl.text = '${s.intervalMinutes}';
  }

  Future<void> _loadStore() async {
    try {
      final store = Store(channel: _channel);
      await store.load();
      if (!mounted) return;
      setState(() => _applyStore(store));
    } catch (e) {
      if (!mounted) return;
      _toast('读取定时配置失败: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 从系统「闹钟和提醒」授权页返回时立即刷新精确闹钟状态
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshExact());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _intervalCtrl.dispose();
    super.dispose();
  }

  void _pop() {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
      return;
    }
    final root = Navigator.of(context, rootNavigator: true);
    if (root.canPop()) root.pop();
  }

  int? _parseInterval() {
    final n = int.tryParse(_intervalCtrl.text.trim());
    return n;
  }

  bool _validateInterval() {
    if (_mode != 'interval') {
      setState(() => _intervalError = null);
      return true;
    }
    final n = _parseInterval();
    if (n == null) {
      setState(() => _intervalError = '请输入分钟数');
      return false;
    }
    if (n < ScheduleConfig.minIntervalMinutes) {
      setState(
        () => _intervalError =
            '间隔不能低于 ${ScheduleConfig.minIntervalMinutes} 分钟',
      );
      return false;
    }
    setState(() => _intervalError = null);
    return true;
  }

  Future<void> _pickTime() async {
    final picked = await _showMonetTimeSheet(context, initial: _daily);
    if (picked == null || !mounted) return;
    setState(() => _daily = picked);
  }

  Future<void> _openExactSettings() async {
    try {
      await _channel.openExactAlarmSettings().timeout(
        const Duration(seconds: 4),
      );
    } on HelperException catch (e) {
      _toast(e.message);
    } on TimeoutException {
      _toast('打开系统设置超时');
    }
  }

  Future<void> _refreshExact() async {
    try {
      final exact = await _channel.canScheduleExact().timeout(
        const Duration(seconds: 2),
      );
      if (!mounted) return;
      setState(() => _canExact = exact);
    } catch (_) {
      // 通道卡住 / 非 Android：保持可编辑，不挡表单。
    }
  }

  Future<void> _save() async {
    if (!_validateInterval()) return;
    final store = _store;
    if (store == null) {
      _toast('存储尚未就绪');
      return;
    }
    final minutes = _parseInterval() ?? ScheduleConfig.minIntervalMinutes;
    final next = ScheduleConfig(
      enabled: _enabled,
      mode: _mode,
      hour: _daily.hour,
      minute: _daily.minute,
      intervalMinutes: minutes,
    );
    setState(() => _saving = true);
    try {
      await store.setSchedule(next);
      if (!_enabled) {
        await _channel.cancelSchedule().timeout(const Duration(seconds: 4));
        if (!mounted) return;
        _toast('已关闭定时');
        return;
      }
      final Map<String, Object?> r;
      if (_mode == 'interval') {
        r = await _channel.scheduleInterval(minutes).timeout(
          const Duration(seconds: 4),
        );
      } else {
        r = await _channel.scheduleDaily(_daily.hour, _daily.minute).timeout(
          const Duration(seconds: 4),
        );
      }
      unawaited(_refreshExact());
      if (!mounted) return;
      if (r['exact'] == true) {
        _toast('定时已生效');
      } else {
        _toast('已设为大约时刻（系统未授予精确闹钟）');
      }
    } on HelperException catch (e) {
      _toast(e.message);
    } on TimeoutException {
      _toast('系统闹钟接口超时，配置已写入本地');
    } catch (e) {
      _toast('保存失败: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    showPaperToast(context, msg);
  }

  String _hhmm(TimeOfDay t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bottom = LiziTheme.nestedClearance(context);
    return Scaffold(
      body: ArchiveGridBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LiziMasthead(
                title: '定时',
                code: 'ALARM / SCHEDULE',
                onBack: _pop,
              ),
              if (_saving) const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: ScrollEdgeMist(
                  bottomHeight: 24,
                  child: ListView(
                    primary: false,
                    padding: EdgeInsets.fromLTRB(16, 4, 16, bottom),
                    children: [
                      const PaperSection(
                        code: '01 / POLICY',
                        title: '领取闹钟',
                        subtitle: '默认关闭。打开后仅注册系统闹钟，不会立刻领奖。',
                      ),
                      if (!_canExact) ...[
                        _ExactAlarmBanner(onOpen: _openExactSettings),
                        const SizedBox(height: 12),
                      ],
                      ArchiveStagger(
                        index: 0,
                        child: PaperGroupCard(
                          dividerIndent: 16,
                          children: [
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 13, 14, 13),
                              child: Row(
                                children: [
                                  AnimatedContainer(
                                    duration: LiziMotion.enter,
                                    curve: LiziMotion.settle,
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: _enabled
                                          ? scheme.primary
                                              .withValues(alpha: 0.14)
                                          : scheme.surfaceContainerHigh,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      Icons.alarm_rounded,
                                      size: 18,
                                      color: _enabled
                                          ? scheme.primary
                                          : scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(width: 13),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '启用定时',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                            color: scheme.onSurface,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '到点由后台前台服务自动领取全部有效账号',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  PaperSwitch(
                                    value: _enabled,
                                    onChanged: _saving
                                        ? null
                                        : (v) => setState(() => _enabled = v),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const PaperSection(
                        code: '02 / REPEAT MODE',
                        title: '重复方式',
                      ),
                      ArchiveStagger(
                        index: 1,
                        child: PaperChoice<String>(
                          value: _mode,
                          options: const {
                            'daily': '每天固定时刻',
                            'interval': '每隔 N 分钟',
                          },
                          onChanged: _saving
                              ? null
                              : (v) => setState(() {
                                    _mode = v;
                                    _intervalError = null;
                                  }),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ArchiveStagger(
                        index: 2,
                        child: AnimatedSize(
                          duration: LiziMotion.enter,
                          curve: LiziMotion.settle,
                          alignment: Alignment.topCenter,
                          child: AnimatedSwitcher(
                            duration: LiziMotion.enter,
                            switchInCurve: LiziMotion.settle,
                            switchOutCurve: LiziMotion.retract,
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: anim,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, 0.05),
                                  end: Offset.zero,
                                ).animate(anim),
                                child: child,
                              ),
                            ),
                            child: _mode == 'daily'
                                ? PaperGroupCard(
                                    key: const ValueKey('mode-daily'),
                                    children: [
                                      InkWell(
                                        onTap: _saving ? null : _pickTime,
                                        child: Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            16,
                                            16,
                                            14,
                                            16,
                                          ),
                                          child: Row(
                                            children: [
                                              Container(
                                                width: 36,
                                                height: 36,
                                                decoration: BoxDecoration(
                                                  color: scheme
                                                      .surfaceContainerHigh,
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Icon(
                                                  Icons.schedule_rounded,
                                                  size: 18,
                                                  color: scheme.primary,
                                                ),
                                              ),
                                              const SizedBox(width: 13),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      '每天时刻',
                                                      style: TextStyle(
                                                        fontSize: 13,
                                                        color: scheme
                                                            .onSurfaceVariant,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      _hhmm(_daily),
                                                      style: TextStyle(
                                                        fontSize: 24,
                                                        height: 1.15,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        letterSpacing: -0.5,
                                                        color: scheme.onSurface,
                                                        fontFeatures: const [
                                                          FontFeature
                                                              .tabularFigures(),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 12,
                                                  vertical: 6,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: scheme.primary
                                                      .withValues(alpha: 0.12),
                                                  borderRadius:
                                                      BorderRadius.circular(16),
                                                ),
                                                child: Text(
                                                  '更改',
                                                  style: TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: scheme.primary,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  )
                                : Card(
                                    key: const ValueKey('mode-interval'),
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        16,
                                        16,
                                        16,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          TextField(
                                            controller: _intervalCtrl,
                                            enabled: !_saving,
                                            keyboardType: TextInputType.number,
                                            decoration: InputDecoration(
                                              labelText: '间隔（分钟）',
                                              hintText:
                                                  '至少 ${ScheduleConfig.minIntervalMinutes}',
                                              errorText: _intervalError,
                                            ),
                                            onChanged: (_) {
                                              if (_intervalError != null) {
                                                _validateInterval();
                                              }
                                            },
                                          ),
                                          const SizedBox(height: 12),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 8,
                                            children: [
                                              for (final m in const [
                                                30,
                                                60,
                                                120,
                                                240,
                                              ])
                                                PressScale(
                                                  enabled: !_saving,
                                                  scaleTo: 0.94,
                                                  child: ActionChip(
                                                    label: Text('$m 分钟'),
                                                    onPressed: _saving
                                                        ? null
                                                        : () => setState(() {
                                                              _intervalCtrl
                                                                  .text = '$m';
                                                              _intervalError =
                                                                  null;
                                                            }),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          Text(
                                            '最短 ${ScheduleConfig.minIntervalMinutes} 分钟，冷却仍在后台服务内完成。',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          '保存后写入本地并注册系统闹钟；开机后仅在已开启时自动重排下一次。',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.45,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      PressScale(
                        enabled: !_saving && _store != null,
                        scaleTo: 0.97,
                        child: SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              shape: const StadiumBorder(),
                              elevation: 0,
                            ),
                            onPressed: _saving || _store == null ? null : _save,
                            child: const Text(
                              '保存并生效',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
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

class _ExactAlarmBanner extends StatelessWidget {
  const _ExactAlarmBanner({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.alarm_off, color: scheme.onTertiaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '未授予精确闹钟',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: scheme.onTertiaryContainer,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '每日时刻可能被系统推迟。可在系统设置中允许「闹钟和提醒」。拒绝后仍会设大约时刻。',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onTertiaryContainer,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: onOpen,
                      child: const Text('去系统设置'),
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

/// 自定义 24 小时双滚轮莫奈时间选择弹层（取代原生 12 小时粉橙表盘）。
Future<TimeOfDay?> _showMonetTimeSheet(
  BuildContext context, {
  required TimeOfDay initial,
}) {
  return showModalBottomSheet<TimeOfDay>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => _MonetTimePickerSheet(initial: initial),
  );
}

class _MonetTimePickerSheet extends StatefulWidget {
  const _MonetTimePickerSheet({required this.initial});

  final TimeOfDay initial;

  @override
  State<_MonetTimePickerSheet> createState() => _MonetTimePickerSheetState();
}

class _MonetTimePickerSheetState extends State<_MonetTimePickerSheet> {
  static const _presets = <TimeOfDay>[
    TimeOfDay(hour: 0, minute: 5),
    TimeOfDay(hour: 7, minute: 30),
    TimeOfDay(hour: 9, minute: 5),
    TimeOfDay(hour: 12, minute: 0),
    TimeOfDay(hour: 21, minute: 0),
  ];

  late int _hour;
  late int _minute;
  late final FixedExtentScrollController _hourCtrl;
  late final FixedExtentScrollController _minCtrl;

  @override
  void initState() {
    super.initState();
    _hour = widget.initial.hour;
    _minute = widget.initial.minute;
    _hourCtrl = FixedExtentScrollController(initialItem: _hour);
    _minCtrl = FixedExtentScrollController(initialItem: _minute);
  }

  @override
  void dispose() {
    _hourCtrl.dispose();
    _minCtrl.dispose();
    super.dispose();
  }

  void _jumpTo(TimeOfDay t) {
    LiziHaptics.selection(context);
    setState(() {
      _hour = t.hour;
      _minute = t.minute;
    });
    _hourCtrl.animateToItem(
      t.hour,
      duration: LiziMotion.enter,
      curve: LiziMotion.settle,
    );
    _minCtrl.animateToItem(
      t.minute,
      duration: LiziMotion.enter,
      curve: LiziMotion.settle,
    );
  }

  String _two(int v) => v.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final sheetBg =
        dark ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest;
    final bottomPad = MediaQuery.paddingOf(context).bottom;

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.45),
          width: 0.7,
        ),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, bottomPad + 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: scheme.outlineVariant.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '每天领取时刻',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '24 小时制 · 上下滑动滚轮选取',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_two(_hour)}:${_two(_minute)}',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: scheme.primary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 32,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _presets.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) {
                final t = _presets[i];
                final active = t.hour == _hour && t.minute == _minute;
                return GestureDetector(
                  onTap: () => _jumpTo(t),
                  child: AnimatedContainer(
                    duration: LiziMotion.contact,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: active
                          ? scheme.primary
                          : scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      '${_two(t.hour)}:${_two(t.minute)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: active ? scheme.onPrimary : scheme.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 196,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: 46,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: scheme.primary.withValues(alpha: 0.18),
                      width: 0.8,
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: _TimeWheelColumn(
                        controller: _hourCtrl,
                        count: 24,
                        selected: _hour,
                        unit: '时',
                        onChanged: (v) {
                          LiziHaptics.selection(context);
                          setState(() => _hour = v);
                        },
                      ),
                    ),
                    Text(
                      ':',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: scheme.primary,
                      ),
                    ),
                    Expanded(
                      child: _TimeWheelColumn(
                        controller: _minCtrl,
                        count: 60,
                        selected: _minute,
                        unit: '分',
                        onChanged: (v) {
                          LiziHaptics.selection(context);
                          setState(() => _minute = v);
                        },
                      ),
                    ),
                  ],
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 48,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [sheetBg, sheetBg.withValues(alpha: 0.0)],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  height: 48,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [sheetBg, sheetBg.withValues(alpha: 0.0)],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: PressScale(
                  scaleTo: 0.97,
                  child: SizedBox(
                    height: 46,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        shape: const StadiumBorder(),
                        elevation: 0,
                      ),
                      onPressed: () => Navigator.of(context).pop(
                        TimeOfDay(hour: _hour, minute: _minute),
                      ),
                      child: const Text(
                        '确定',
                        style: TextStyle(fontWeight: FontWeight.w700),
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
  }
}

class _TimeWheelColumn extends StatelessWidget {
  const _TimeWheelColumn({
    required this.controller,
    required this.count,
    required this.selected,
    required this.unit,
    required this.onChanged,
  });

  final FixedExtentScrollController controller;
  final int count;
  final int selected;
  final String unit;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListWheelScrollView.useDelegate(
      controller: controller,
      itemExtent: 46,
      perspective: 0.0025,
      diameterRatio: 1.5,
      physics: const FixedExtentScrollPhysics(),
      onSelectedItemChanged: (idx) => onChanged(idx % count),
      childDelegate: ListWheelChildLoopingListDelegate(
        children: [
          for (var i = 0; i < count; i++)
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    i.toString().padLeft(2, '0'),
                    style: TextStyle(
                      fontSize: i == selected ? 25 : 19,
                      fontWeight:
                          i == selected ? FontWeight.w800 : FontWeight.w500,
                      color: i == selected
                          ? scheme.onSurface
                          : scheme.onSurfaceVariant.withValues(alpha: 0.55),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (i == selected) ...[
                    const SizedBox(width: 3),
                    Text(
                      unit,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.primary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
