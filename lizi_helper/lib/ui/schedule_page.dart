import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../models.dart';
import '../native/helper_channel.dart';
import '../theme.dart';
import 'paper_chrome.dart';
import 'paper_icons.dart';

/// 方案 B：默关；每天 HH:mm 或每隔 N 分钟（N≥30）。本页不领奖。
class SchedulePage extends StatefulWidget {
  const SchedulePage({super.key, this.store, this.channel});

  final Store? store;
  final HelperChannel? channel;

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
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
  void dispose() {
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
    final picked = await showTimePicker(
      context: context,
      initialTime: _daily,
      helpText: '选择每天领取时刻',
      cancelText: '取消',
      confirmText: '确定',
    );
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
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: LiziMasthead(
                title: '定时',
                code: 'ALARM / SCHEDULE',
                onBack: _pop,
              ),
            ),
            if (_saving)
              const SliverToBoxAdapter(
                child: LinearProgressIndicator(minHeight: 2),
              ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, bottom),
              sliver: SliverList.list(
                children: [
                  const PaperSection(
                    code: 'ALARM / POLICY',
                    title: '领取闹钟',
                    subtitle: '默认关闭。打开后只注册系统闹钟，不会立刻领奖。',
                  ),
                  if (!_canExact) ...[
                    _ExactAlarmBanner(onOpen: _openExactSettings),
                    const SizedBox(height: 12),
                  ],
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '启用定时',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                                SizedBox(height: 4),
                                Text('到点领取当前账号'),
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
                  ),
                  const PaperSection(
                    code: 'MODE',
                    title: '重复方式',
                  ),
                  PaperChoice<String>(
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
                  const SizedBox(height: 14),
                  if (_mode == 'daily')
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                        child: Row(
                          children: [
                            Icon(Icons.schedule, color: scheme.onSurface),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    '每天时刻',
                                    style: TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _hhmm(_daily),
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: _saving ? null : _pickTime,
                              child: const Text('选择'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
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
                            const SizedBox(height: 8),
                            Text(
                              '最短 ${ScheduleConfig.minIntervalMinutes} 分钟。冷却仍在前台服务内完成。',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Text(
                    '保存后写入本地并注册系统闹钟。开机仅在已开启时重排下一次。',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _saving || _store == null ? null : _save,
                    child: const Text('保存并生效'),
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
