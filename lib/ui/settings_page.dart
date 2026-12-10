import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../native/helper_channel.dart';
import '../theme.dart';
import 'appearance_page.dart';
import 'backup_page.dart';
import 'lanes_page.dart';
import 'schedule_page.dart';
import 'widgets/lizi_motion.dart';
import 'widgets/milk_glass.dart';
import 'widgets/page_wipe.dart';
import 'widgets/paper_chrome.dart';

/// 设置枢纽：主题与外观、定时、线程、备份、关于、赞助与反馈。
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.store,
    required this.channel,
    this.appearance,
    this.visitEpoch = 0,
    this.onNestingChanged,
  });

  final Store store;
  final HelperChannel channel;
  final LiziAppearance? appearance;
  final int visitEpoch;
  final ValueChanged<bool>? onNestingChanged;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _navKey = GlobalKey<NavigatorState>();
  late final _NestObserver _observer;
  late final ValueNotifier<int> _visitNotifier;

  @override
  void initState() {
    super.initState();
    _visitNotifier = ValueNotifier<int>(widget.visitEpoch);
    _observer = _NestObserver((nested) {
      widget.onNestingChanged?.call(nested);
    });
  }

  @override
  void didUpdateWidget(SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visitEpoch != widget.visitEpoch) {
      _visitNotifier.value = widget.visitEpoch;
    }
  }

  @override
  void dispose() {
    _visitNotifier.dispose();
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
            builder: (_) => ValueListenableBuilder<int>(
              valueListenable: _visitNotifier,
              builder: (_, epoch, _) => _SettingsHub(
                store: widget.store,
                channel: widget.channel,
                appearance: widget.appearance,
                visitEpoch: epoch,
              ),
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
    this.appearance,
    this.visitEpoch = 0,
  });

  final Store store;
  final HelperChannel channel;
  final LiziAppearance? appearance;
  final int visitEpoch;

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
    final scheme = Theme.of(context).colorScheme;
    final palette = LiziTheme.of(store.themeId, customSeed: store.customSeed);

    return Scaffold(
      body: ArchiveGridBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              const LiziMasthead(title: '设置', code: '04 / SETTINGS'),
              Expanded(
                child: ScrollEdgeMist(
                  child: ListView(
                    primary: false,
                    padding: EdgeInsets.fromLTRB(
                      16,
                      8,
                      16,
                      LiziTheme.dockClearance(context),
                    ),
                    children: [
                      ArchiveStagger(
                        index: 0,
                        epoch: widget.visitEpoch,
                        child: PaperGroupCard(
                          dividerIndent: 64,
                          children: [
                            PaperGroupRow(
                              leading: _MiniSwatchIcon(colors: palette.swatches),
                              title: '主题与外观',
                              subtitle: store.appearanceHubLabel,
                              onTap: () => _open(
                                AppearancePage(
                                  store: store,
                                  appearance: widget.appearance,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      ArchiveStagger(
                        index: 1,
                        epoch: widget.visitEpoch,
                        child: PaperGroupCard(
                          dividerIndent: 64,
                          children: [
                            PaperGroupRow(
                              leading: _HubIconBadge(
                                icon: Icons.schedule_rounded,
                                color: scheme.primary,
                              ),
                              title: '定时',
                              subtitle: store.scheduleHubLabel,
                              onTap: () => _open(
                                SchedulePage(store: store, channel: channel),
                              ),
                            ),
                            PaperGroupRow(
                              leading: _HubIconBadge(
                                icon: Icons.tune_rounded,
                                color: scheme.primary,
                              ),
                              title: '线程',
                              subtitle: Store.lanesLabel(store.claimLanes),
                              onTap: () => _open(LanesPage(store: store)),
                            ),
                            PaperGroupRow(
                              leading: _HubIconBadge(
                                icon: Icons.cloud_outlined,
                                color: scheme.primary,
                              ),
                              title: '备份与恢复',
                              subtitle: store.backupHubLabel,
                              onTap: () => _open(BackupPage(store: store)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      ArchiveStagger(
                        index: 2,
                        epoch: widget.visitEpoch,
                        child: PaperGroupCard(
                          dividerIndent: 64,
                          children: [
                            PaperGroupRow(
                              leading: _HubIconBadge(
                                icon: Icons.info_outline_rounded,
                                color: scheme.onSurfaceVariant,
                              ),
                              title: '关于',
                              subtitle: '版本 1.0.0',
                              onTap: () => _open(const _AboutPage()),
                            ),
                            PaperGroupRow(
                              leading: _HubIconBadge(
                                icon: Icons.favorite_border_rounded,
                                color: scheme.onSurfaceVariant,
                              ),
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniSwatchIcon extends StatelessWidget {
  const _MiniSwatchIcon({required this.colors});

  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Container(
      width: 36,
      height: 36,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color:
            dark ? scheme.surfaceContainerHigh : scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.12)
              : scheme.outlineVariant,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox.expand(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final c in colors) Expanded(child: ColoredBox(color: c)),
            ],
          ),
        ),
      ),
    );
  }
}

class _HubIconBadge extends StatelessWidget {
  const _HubIconBadge({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 18, color: color),
    );
  }
}

class _AboutPage extends StatelessWidget {
  const _AboutPage();

  Future<void> _copy(BuildContext context, String label, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    showPaperToast(context, '已复制$label：$value');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: ArchiveGridBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LiziMasthead(
                title: '关于',
                code: 'ABOUT / ARCHIVE',
                onBack: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: ScrollEdgeMist(
                  bottomHeight: 24,
                  child: ListView(
                    primary: false,
                    padding: EdgeInsets.fromLTRB(
                      16,
                      10,
                      16,
                      LiziTheme.nestedClearance(context),
                    ),
                    children: [
                      // 顶部品牌陈列：克制的几何徽标 + 标题 + 版本胶囊
                      ArchiveStagger(
                        index: 0,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 8),
                          child: Column(
                            children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xFF1E1E22),
                                      Color(0xFF131316),
                                      Color(0xFF0B0B0D),
                                    ],
                                    stops: [0.0, 0.55, 1.0],
                                  ),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.12),
                                    width: 0.8,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: scheme.brightness ==
                                                Brightness.dark
                                            ? 0.45
                                            : 0.22,
                                      ),
                                      blurRadius: 16,
                                      offset: const Offset(0, 7),
                                    ),
                                  ],
                                ),
                                child: const CustomPaint(
                                  painter: _LiziBrandMarkPainter(
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 11),
                              Text(
                                '栗子助手',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                  color: scheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 3.5,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  'v1.0.0  ·  MIT Open Source',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '轻盈、克制的本机每日领奖档案',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const PaperSection(
                        code: '01 / BUILD INFO',
                        title: '应用信息',
                      ),
                      ArchiveStagger(
                        index: 1,
                        child: PaperGroupCard(
                          dividerIndent: 52,
                          children: [
                            _InfoRow(
                              icon: Icons.tag_rounded,
                              label: '版本',
                              value: '1.0.0',
                              onTap: () => _copy(context, '版本号', '1.0.0'),
                            ),
                            _InfoRow(
                              icon: Icons.apps_rounded,
                              label: '包名',
                              value: 'com.lizi.helper',
                              onTap: () =>
                                  _copy(context, '包名', 'com.lizi.helper'),
                            ),
                            _InfoRow(
                              icon: Icons.memory_rounded,
                              label: '协议层',
                              value: 'Android Native Java',
                              onTap: () => _copy(
                                context,
                                '协议层',
                                'Android Native Java',
                              ),
                            ),
                            _InfoRow(
                              icon: Icons.gavel_rounded,
                              label: '开源许可',
                              value: 'MIT License',
                              onTap: () => _copy(context, '许可', 'MIT License'),
                            ),
                          ],
                        ),
                      ),
                      const PaperSection(
                        code: '02 / PRIVACY',
                        title: '隐私与安全',
                      ),
                      ArchiveStagger(
                        index: 2,
                        child: PaperGroupCard(
                          dividerIndent: 62,
                          children: const [
                            _NoteRow(
                              icon: Icons.verified_user_outlined,
                              title: '本机原生直连',
                              body: '所有登录与领奖请求均通过本机原生层直发，界面层不另发业务请求，无第三方中转。',
                            ),
                            _NoteRow(
                              icon: Icons.lock_outline_rounded,
                              title: '本地凭据安全',
                              body: '账号与令牌仅存于当前设备；导出的 JSON 含明文凭据，请只存放在本机私有位置。',
                            ),
                          ],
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

/// M1「星格 L 碑」品牌徽标：与桌面应用图标 100% 同步的纯白几何 L 体块 + 四角星芒。
class _LiziBrandMarkPainter extends CustomPainter {
  const _LiziBrandMarkPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 512.0;
    final sy = size.height / 512.0;
    canvas.save();
    canvas.scale(sx, sy);

    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // 建筑感圆角纯白 L 体块
    final lPath = Path()
      ..moveTo(156, 132)
      ..lineTo(194, 132)
      ..cubicTo(208, 132, 216, 140, 216, 154)
      ..lineTo(216, 280)
      ..cubicTo(216, 290, 224, 298, 234, 298)
      ..lineTo(358, 298)
      ..cubicTo(372, 298, 380, 306, 380, 320)
      ..lineTo(380, 356)
      ..cubicTo(380, 370, 370, 380, 356, 380)
      ..lineTo(156, 380)
      ..cubicTo(142, 380, 132, 370, 132, 356)
      ..lineTo(132, 156)
      ..cubicTo(132, 142, 142, 132, 156, 132)
      ..close();
    canvas.drawPath(lPath, fill);

    // 右上负空间锐利四角星芒
    final starPath = Path()
      ..moveTo(316, 128)
      ..cubicTo(319, 180, 332, 193, 384, 196)
      ..cubicTo(332, 199, 319, 212, 316, 264)
      ..cubicTo(313, 212, 300, 199, 248, 196)
      ..cubicTo(300, 193, 313, 180, 316, 128)
      ..close();
    canvas.drawPath(starPath, fill);

    canvas.restore();
  }

  @override
  bool shouldRepaint(_LiziBrandMarkPainter old) => old.color != color;
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 11.5, 16, 11.5),
        child: Row(
          children: [
            Icon(icon, size: 17, color: scheme.primary.withValues(alpha: 0.85)),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoteRow extends StatelessWidget {
  const _NoteRow({
    required this.icon,
    required this.title,
    required this.body,
    this.badge,
  });

  final IconData icon;
  final String title;
  final String body;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.11),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: scheme.primary),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    if (badge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          badge!,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SupportPage extends StatelessWidget {
  const _SupportPage();

  Future<void> _copyDiagnostics(BuildContext context) async {
    final platform = defaultTargetPlatform.name;
    final info = 'App: 栗子助手 v1.0.0 (com.lizi.helper)\n'
        'Platform: $platform\n'
        'Build: ${kReleaseMode ? "release" : "debug"}';
    await Clipboard.setData(ClipboardData(text: info));
    if (!context.mounted) return;
    showPaperToast(context, '已复制脱敏环境信息（不含账号与令牌）');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: ArchiveGridBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LiziMasthead(
                title: '赞助与反馈',
                code: 'SUPPORT / NOTES',
                onBack: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: ScrollEdgeMist(
                  bottomHeight: 24,
                  child: ListView(
                    primary: false,
                    padding: EdgeInsets.fromLTRB(
                      16,
                      10,
                      16,
                      LiziTheme.nestedClearance(context),
                    ),
                    children: [
                      // 顶部温和承诺卡：简洁点题，告别生硬说明文字框
                      ArchiveStagger(
                        index: 0,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: scheme.primary.withValues(alpha: 0.18),
                              width: 0.7,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: scheme.primary.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  Icons.favorite_border_rounded,
                                  size: 20,
                                  color: scheme.primary,
                                ),
                              ),
                              const SizedBox(width: 13),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '纯净免费 · 无扰使用',
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700,
                                        color: scheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '全部功能完整开放，不绑定领取次数，也不会在日常领取流程中插播任何赞助入口。',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        height: 1.5,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const PaperSection(
                        code: '01 / SUPPORT',
                        title: '支持与赞赏',
                      ),
                      ArchiveStagger(
                        index: 1,
                        child: PaperGroupCard(
                          dividerIndent: 62,
                          children: const [
                            _NoteRow(
                              icon: Icons.coffee_outlined,
                              title: '自愿赞赏入口',
                              badge: '暂未开放',
                              body: '收款渠道目前尚未开放；未来如有变动仅会安静陈列在本页。',
                            ),
                            _NoteRow(
                              icon: Icons.code_rounded,
                              title: '开源共享许可',
                              badge: 'MIT',
                              body: '项目遵循 MIT 开源许可，欢迎体验反馈或提出改进建议。',
                            ),
                          ],
                        ),
                      ),
                      const PaperSection(
                        code: '02 / FEEDBACK',
                        title: '反馈与诊断',
                      ),
                      ArchiveStagger(
                        index: 2,
                        child: PaperGroupCard(
                          dividerIndent: 62,
                          children: [
                            PaperGroupRow(
                              leading: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: scheme.primary.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  Icons.copy_all_rounded,
                                  size: 18,
                                  color: scheme.primary,
                                ),
                              ),
                              title: '复制脱敏环境信息',
                              subtitle: '一键复制版本与平台，自动不含账号与令牌',
                              onTap: () => _copyDiagnostics(context),
                            ),
                            const _NoteRow(
                              icon: Icons.checklist_rounded,
                              title: '反馈建议附带',
                              body: '遇到界面、定时闹钟或备份导入异常时，请简述设备型号与复现步骤。',
                            ),
                            const _NoteRow(
                              icon: Icons.privacy_tip_outlined,
                              title: '隐私打码提醒',
                              body: '提交日志或截图前请给邮箱打码，切勿发送密码或完整令牌。',
                            ),
                          ],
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
