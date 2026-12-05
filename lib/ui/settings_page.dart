import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../native/helper_channel.dart';
import '../theme.dart';
import 'backup_page.dart';
import 'lanes_page.dart';
import 'widgets/page_wipe.dart';
import 'widgets/paper_chrome.dart';
import 'schedule_page.dart';

/// 设置枢纽：定时、线程、备份、关于、赞助与反馈。
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.store,
    required this.channel,
    this.onNestingChanged,
  });

  final Store store;
  final HelperChannel channel;
  final ValueChanged<bool>? onNestingChanged;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _navKey = GlobalKey<NavigatorState>();
  late final _NestObserver _observer;

  @override
  void initState() {
    super.initState();
    _observer = _NestObserver((nested) {
      widget.onNestingChanged?.call(nested);
    });
  }

  @override
  void dispose() {
    widget.onNestingChanged?.call(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 系统返回默认只弹根 Navigator；二级页在内层栈，用官方 NavigatorPopHandler 接住。
    return NavigatorPopHandler<void>(
      onPopWithResult: (_) => _navKey.currentState?.maybePop(),
      child: Navigator(
        key: _navKey,
        observers: [_observer],
        onGenerateRoute: (settings) {
          return MaterialPageRoute<void>(
            builder: (_) => _SettingsHub(
              store: widget.store,
              channel: widget.channel,
            ),
          );
        },
      ),
    );
  }
}

class _NestObserver extends NavigatorObserver {
  _NestObserver(this.onChanged);
  final ValueChanged<bool> onChanged;

  void _emit() {
    final nav = navigator;
    onChanged(nav != null && nav.canPop());
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _emit();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _emit();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _emit();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _emit();
}

class _SettingsHub extends StatefulWidget {
  const _SettingsHub({
    required this.store,
    required this.channel,
  });

  final Store store;
  final HelperChannel channel;

  @override
  State<_SettingsHub> createState() => _SettingsHubState();
}

class _SettingsHubState extends State<_SettingsHub> {
  Store get store => widget.store;
  HelperChannel get channel => widget.channel;

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(
      PaperPageRoute<void>(builder: (_) => page),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const LiziMasthead(title: '设置', code: '04 / SETTINGS'),
            Expanded(
              child: ListView(
                primary: false,
                padding: EdgeInsets.fromLTRB(
                  16,
                  12,
                  16,
                  LiziTheme.dockClearance(context),
                ),
                children: [
                  PaperMenuTile(
                    title: '定时',
                    subtitle: store.scheduleHubLabel,
                    onTap: () => _open(
                      SchedulePage(store: store, channel: channel),
                    ),
                  ),
                  const SizedBox(height: 10),
                  PaperMenuTile(
                    title: '线程',
                    subtitle: Store.lanesLabel(store.claimLanes),
                    onTap: () => _open(
                      LanesPage(store: store),
                    ),
                  ),
                  const SizedBox(height: 10),
                  PaperMenuTile(
                    title: '备份与恢复',
                    subtitle: store.backupHubLabel,
                    onTap: () => _open(BackupPage(store: store)),
                  ),
                  const SizedBox(height: 10),
                  PaperMenuTile(
                    title: '关于',
                    subtitle: '版本 0.0.1',
                    onTap: () => _open(const _AboutPage()),
                  ),
                  const SizedBox(height: 10),
                  PaperMenuTile(
                    title: '赞助与反馈',
                    subtitle: '自愿支持 · 问题反馈',
                    onTap: () => _open(const _SupportPage()),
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

class _AboutPage extends StatelessWidget {
  const _AboutPage();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LiziMasthead(
              title: '关于',
              code: 'ABOUT',
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                primary: false,
                padding: EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  LiziTheme.nestedClearance(context),
                ),
                children: [
                  const PaperSection(
                    title: '栗子助手',
                    subtitle: '本机领取工具。账号与令牌只保存在这台设备。',
                  ),
                  Card(
                    child: Column(
                      children: [
                        const _InfoRow(label: '版本', value: '0.0.1'),
                        Divider(height: 1, color: scheme.outlineVariant),
                        const _InfoRow(label: '包名', value: 'com.lizi.helper'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                      child: Text(
                        '领奖走本机通道，不在界面层另写请求。导出文件含明文密码和令牌，只放本机，不要提交仓库。',
                        style: TextStyle(
                          height: 1.55,
                          color: scheme.onSurface,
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
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SupportPage extends StatelessWidget {
  const _SupportPage();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LiziMasthead(
              title: '赞助与反馈',
              code: 'SUPPORT',
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                primary: false,
                padding: EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  LiziTheme.nestedClearance(context),
                ),
                children: [
                  const PaperSection(
                    title: '赞助',
                    subtitle: '自愿。不绑定领取次数，也不换功能。',
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                      child: Text(
                        '功能可直接使用。收款入口尚未开放，以后若放码会写在这一页，不会放进领取流程。',
                        style: TextStyle(height: 1.55, color: scheme.onSurface),
                      ),
                    ),
                  ),
                  const PaperSection(
                    title: '反馈',
                    subtitle: '不要发送邮箱、密码或完整令牌。',
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                      child: Text(
                        '界面、闹钟、导入导出异常时，把复现步骤写在赛题仓库。日志和截图里的账号请打码。',
                        style: TextStyle(height: 1.55, color: scheme.onSurface),
                      ),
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
