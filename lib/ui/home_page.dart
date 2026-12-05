import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/literature_quote.dart';
import '../theme.dart';
import 'widgets/heatmap.dart';
import 'widgets/lizi_motion.dart';
import 'widgets/confetti.dart';
import 'widgets/paper_chrome.dart';

/// 首页三态。数据由上层注入，本页不访问 MethodChannel / HTTP。
/// 上层对接 channel `lizi/helper` 与事件流 `lizi/claimEvents` 后，
/// 把结果写进 [HomeController] 或直接传 [HomeSnapshot]。
enum HomePhase { loading, empty, ready, error }

class ClaimLogLine {
  const ClaimLogLine({required this.message, this.accountId, this.at});

  final String message;
  final String? accountId;
  final DateTime? at;
}

class HomeSnapshot {
  const HomeSnapshot({
    this.phase = HomePhase.empty,
    this.errorMessage,
    this.loginError,
    this.email = '',
    this.accountLabel,
    this.userId = '',
    this.completedCount,
    this.dailyLimit,
    this.cooldownUntil,
    this.lastClaimStatus,
    this.jwtPrefix,
    this.busy = false,
    this.claimLogs = const [],
    this.heatmapDays,
    this.accountCount = 0,
    this.sessionCount = 0,
    this.streakDays = 0,
    this.lifetimeClaimed = 0,
    this.okSessionCount = 0,
    this.successRate = 0,
    this.todayDone = 0,
    this.todayLimit = 0,
  });

  const HomeSnapshot.loading() : this(phase: HomePhase.loading);

  const HomeSnapshot.empty() : this(phase: HomePhase.empty);

  final HomePhase phase;
  final String? errorMessage;
  final String? loginError;
  final String email;
  final String? accountLabel;
  final String userId;
  final int? completedCount;
  final int? dailyLimit;
  final DateTime? cooldownUntil;
  final String? lastClaimStatus;
  final String? jwtPrefix;
  final bool busy;
  final List<ClaimLogLine> claimLogs;
  final int accountCount;
  final int sessionCount;
  final int streakDays;
  final int lifetimeClaimed;
  final int okSessionCount;
  final double successRate;
  /// 全部账号今日已领 / 上限（每号 3 次 × 账号数）。
  final int todayDone;
  final int todayLimit;

  /// 近一年每日成功领取次数。热重载时旧快照可能为 null。
  final List<({DateTime day, int count})>? heatmapDays;

  List<({DateTime day, int count})> get monthHeat =>
      heatmapDays ?? const <({DateTime day, int count})>[];

  bool get hasSession =>
      (jwtPrefix != null && jwtPrefix!.isNotEmpty) || userId.isNotEmpty;

  String get maskedAccount {
    if (accountLabel != null && accountLabel!.isNotEmpty) return accountLabel!;
    return maskEmail(email);
  }

  HomeSnapshot copyWith({
    HomePhase? phase,
    Object? errorMessage = _unset,
    Object? loginError = _unset,
    String? email,
    Object? accountLabel = _unset,
    String? userId,
    Object? completedCount = _unset,
    Object? dailyLimit = _unset,
    Object? cooldownUntil = _unset,
    Object? lastClaimStatus = _unset,
    Object? jwtPrefix = _unset,
    bool? busy,
    List<ClaimLogLine>? claimLogs,
    List<({DateTime day, int count})>? heatmapDays,
    int? accountCount,
    int? sessionCount,
    int? streakDays,
    int? lifetimeClaimed,
    int? okSessionCount,
    double? successRate,
    int? todayDone,
    int? todayLimit,
  }) {
    return HomeSnapshot(
      phase: phase ?? this.phase,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      loginError: identical(loginError, _unset)
          ? this.loginError
          : loginError as String?,
      email: email ?? this.email,
      accountLabel: identical(accountLabel, _unset)
          ? this.accountLabel
          : accountLabel as String?,
      userId: userId ?? this.userId,
      completedCount: identical(completedCount, _unset)
          ? this.completedCount
          : completedCount as int?,
      dailyLimit: identical(dailyLimit, _unset)
          ? this.dailyLimit
          : dailyLimit as int?,
      cooldownUntil: identical(cooldownUntil, _unset)
          ? this.cooldownUntil
          : cooldownUntil as DateTime?,
      lastClaimStatus: identical(lastClaimStatus, _unset)
          ? this.lastClaimStatus
          : lastClaimStatus as String?,
      jwtPrefix: identical(jwtPrefix, _unset)
          ? this.jwtPrefix
          : jwtPrefix as String?,
      busy: busy ?? this.busy,
      claimLogs: claimLogs ?? this.claimLogs,
      heatmapDays: heatmapDays ?? this.heatmapDays,
      accountCount: accountCount ?? this.accountCount,
      sessionCount: sessionCount ?? this.sessionCount,
      streakDays: streakDays ?? this.streakDays,
      lifetimeClaimed: lifetimeClaimed ?? this.lifetimeClaimed,
      okSessionCount: okSessionCount ?? this.okSessionCount,
      successRate: successRate ?? this.successRate,
      todayDone: todayDone ?? this.todayDone,
      todayLimit: todayLimit ?? this.todayLimit,
    );
  }
}

const Object _unset = Object();

String maskEmail(String email) {
  final trimmed = email.trim();
  final at = trimmed.indexOf('@');
  if (at <= 0) {
    if (trimmed.length <= 2) return trimmed;
    return '${trimmed[0]}***';
  }
  final name = trimmed.substring(0, at);
  final domain = trimmed.substring(at);
  if (name.length == 1) return '${name[0]}*$domain';
  if (name.length == 2) return '${name[0]}*${name[1]}$domain';
  return '${name[0]}***${name[name.length - 1]}$domain';
}

/// 由上层持有：领取/查询结果、事件流追加都走这里，首页只读。
class HomeController extends ChangeNotifier {
  HomeController({this.snapshot = const HomeSnapshot.empty()});

  /// 本次运行日志上限。满了丢掉最旧的，避免 EventChannel 无限拷贝。
  static const int maxClaimLogs = 400;

  HomeSnapshot snapshot;

  /// 领取过程中每号的今日进度，切页也还在。
  final Map<String, (int, int)> liveToday = {};
  final Set<String> claimingIds = {};
  /// 排队尚未开跑的号。
  final List<String> queuedIds = [];

  String? get claimingAccountId =>
      claimingIds.isEmpty ? null : claimingIds.first;

  int get activeLaneCount => claimingIds.length;

  bool isClaiming(String accountId) => claimingIds.contains(accountId);

  bool isQueued(String accountId) => queuedIds.contains(accountId);

  void replace(HomeSnapshot next) {
    snapshot = next;
    notifyListeners();
  }

  void markClaiming(String? accountId) {
    claimingIds.clear();
    queuedIds.clear();
    if (accountId != null && accountId.isNotEmpty) {
      claimingIds.add(accountId);
    }
    notifyListeners();
  }

  void beginClaim(String accountId) {
    queuedIds.remove(accountId);
    claimingIds.add(accountId);
    notifyListeners();
  }

  void endClaim(String accountId) {
    claimingIds.remove(accountId);
    queuedIds.remove(accountId);
    notifyListeners();
  }

  void enqueue(String accountId) {
    if (claimingIds.contains(accountId) || queuedIds.contains(accountId)) {
      return;
    }
    queuedIds.add(accountId);
    notifyListeners();
  }

  void dequeue(String accountId) {
    queuedIds.remove(accountId);
    notifyListeners();
  }

  void setLiveToday(String accountId, int completed, int limit) {
    final y = limit > 0 ? limit : 3;
    liveToday[accountId] = (completed.clamp(0, y), y);
    notifyListeners();
  }

  (int, int)? liveOf(String accountId) => liveToday[accountId];

  /// 领取事件逐行追加，供 EventChannel 回调使用。
  /// 行首 `[accountId] ` 对上号；无前缀的行（闹钟等）不对到正在领的号。
  void appendClaimLog(String message, {DateTime? at}) {
    final parsed = splitTaggedLog(message);
    final pair = progressFromLog(parsed.$2);
    final id = parsed.$1;
    if (pair != null && id != null && id.isNotEmpty) {
      final y = pair.$2 > 0 ? pair.$2 : 3;
      liveToday[id] = (pair.$1.clamp(0, y), y);
    }
    final taggedForHome = id != null &&
        id.isNotEmpty &&
        (claimingIds.length == 1 ? claimingIds.first == id : false);
    final prev = snapshot.claimLogs;
    final next = <ClaimLogLine>[
      if (prev.length >= maxClaimLogs)
        ...prev.sublist(prev.length - maxClaimLogs + 1)
      else
        ...prev,
      ClaimLogLine(
        message: parsed.$2,
        accountId: id,
        at: at ?? DateTime.now(),
      ),
    ];
    snapshot = snapshot.copyWith(
      lastClaimStatus: parsed.$2,
      completedCount: pair == null || !taggedForHome ? _unset : pair.$1,
      dailyLimit: pair == null || !taggedForHome ? _unset : pair.$2,
      claimLogs: next,
    );
    notifyListeners();
  }
}

/// `[accountId] 正文` → (id, 正文)；无前缀则 id 为空。
(String?, String) splitTaggedLog(String message) {
  final m = RegExp(r'^\[([^\]]+)\]\s*(.*)$').firstMatch(message);
  if (m == null) return (null, message);
  return (m.group(1), m.group(2) ?? '');
}

/// 从「进度 1/3」「今日已完成 3/3」这类状态行取出已领/上限。
(int, int)? progressFromLog(String message) {
  final m = RegExp(r'(\d+)\s*/\s*(\d+)').firstMatch(message);
  if (m == null) return null;
  final done = int.parse(m.group(1)!);
  final limit = int.parse(m.group(2)!);
  if (limit <= 0 || limit > 24) return null;
  return (done, limit);
}

typedef HomeCredentialsCallback = void Function(String email, String password);

final Listenable _silentListenable = Listenable.merge(const []);

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    this.controller,
    this.snapshot,
    this.onClaim,
    this.onQuery,
    this.onCopyJwt,
    this.onAccountTap,
    this.onClaimAll,
    this.onThemeChanged,
  });

  final HomeController? controller;
  final HomeSnapshot? snapshot;
  final HomeCredentialsCallback? onClaim;
  final HomeCredentialsCallback? onQuery;

  /// 复制令牌。上层可写入剪贴板（完整值不要传进本页）。
  final VoidCallback? onCopyJwt;
  final VoidCallback? onAccountTap;
  final VoidCallback? onClaimAll;
  final ValueChanged<String>? onThemeChanged;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Timer? _ticker;
  DateTime _now = DateTime.now();

  HomeSnapshot get _data =>
      widget.controller?.snapshot ??
      widget.snapshot ??
      const HomeSnapshot.empty();

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_onController);
    _ensureTicker();
  }

  @override
  void didUpdateWidget(HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onController);
      widget.controller?.addListener(_onController);
    }
    _ensureTicker();
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onController);
    _ticker?.cancel();
    super.dispose();
  }

  void _onController() {
    if (!mounted) return;
    _ensureTicker();
    setState(() {});
  }

  void _ensureTicker() {
    final until = _data.cooldownUntil;
    final need = until != null && until.isAfter(DateTime.now());
    if (need && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _now = DateTime.now());
        final end = _data.cooldownUntil;
        if (end == null || !end.isAfter(DateTime.now())) {
          _ticker?.cancel();
          _ticker = null;
        }
      });
    } else if (!need && _ticker != null) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  void _onAccountChip() {
    if (widget.onAccountTap != null) {
      widget.onAccountTap!();
      return;
    }
    showPaperToast(context, '请到账号页管理多账号');
  }

  void _cycleTheme() {
    final next = LiziTheme.nextId(PaletteScope.of(context).id);
    widget.onThemeChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: widget.controller ?? _silentListenable,
          builder: (context, _) {
            final data = _data;
            final busy = data.busy || data.phase == HomePhase.loading;
            return Column(
              children: [
                LiziMasthead(
                  title: '栗子助手',
                  code: '01 / HOME',
                  actions: [
                    PaperCircleButton(
                      tooltip: '切换主题',
                      onPressed: _cycleTheme,
                      child: const Icon(Icons.palette_outlined, size: 18),
                    ),
                  ],
                ),
                if (data.busy) const LinearProgressIndicator(minHeight: 2),
                Expanded(
                  child: ListView(
                    primary: false,
                    padding: EdgeInsets.fromLTRB(
                      16,
                      8,
                      16,
                      LiziTheme.dockClearance(context),
                    ),
                    children: _body(data, busy),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _body(HomeSnapshot data, bool busy) {
    final head = <Widget>[
      _DailyQuote(),
      const SizedBox(height: 16),
      ClaimHeatmap(days: data.monthHeat),
      const SizedBox(height: 12),
      _StatsRow(
        accountCount: data.accountCount,
        lifetimeClaimed: data.lifetimeClaimed,
        okSessionCount: data.okSessionCount,
        successRate: data.successRate,
      ),
    ];

    if (data.phase == HomePhase.empty) {
      return [
        ...head,
        const SizedBox(height: 16),
        _NeedAccountCard(onAdd: _onAccountChip, enabled: !busy),
      ];
    }

    return [
      ...head,
      const SizedBox(height: 16),
      _buildPhaseBody(data),
      if (data.loginError != null && data.loginError!.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(
          data.loginError!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ],
      const SizedBox(height: 16),
      _ActionRow(
        busy: busy,
        onClaimAll: widget.onClaimAll,
        completed: data.todayDone,
        dailyLimit: data.todayLimit,
      ),
    ];
  }

  Widget _buildPhaseBody(HomeSnapshot data) {
    switch (data.phase) {
      case HomePhase.loading:
        return const _LoadingCard();
      case HomePhase.empty:
        return const _EmptyCard();
      case HomePhase.error:
        return Column(
          children: [
            _ErrorCard(message: data.errorMessage ?? '加载失败'),
            const SizedBox(height: 12),
            _ProgressCard(
              completed: data.todayDone,
              dailyLimit: data.todayLimit,
              cooldownUntil: data.cooldownUntil,
              now: _now,
              busy: data.busy,
              accountCount: data.accountCount,
            ),
          ],
        );
      case HomePhase.ready:
        return _ProgressCard(
          completed: data.todayDone,
          dailyLimit: data.todayLimit,
          cooldownUntil: data.cooldownUntil,
          now: _now,
          busy: data.busy,
          accountCount: data.accountCount,
        );
    }
  }
}

class _DailyQuote extends StatefulWidget {
  const _DailyQuote();

  @override
  State<_DailyQuote> createState() => _DailyQuoteState();
}

class _DailyQuoteState extends State<_DailyQuote>
    with SingleTickerProviderStateMixin {
  late final AnimationController _enter;
  LiteratureQuote _quote = LiteratureQuote.randomLocal();

  @override
  void initState() {
    super.initState();
    _enter = AnimationController(
      vsync: this,
      duration: LiziMotion.enter,
    )..value = 1;
    _load();
  }

  Future<void> _load() async {
    final q = await LiteratureQuote.fetch();
    if (!mounted) return;
    setState(() => _quote = q);
    if (MediaQuery.disableAnimationsOf(context)) {
      _enter.value = 1;
    } else {
      _enter.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final weekday = const ['一', '二', '三', '四', '五', '六', '日'][now.weekday - 1];
    return AnimatedBuilder(
      animation: _enter,
      builder: (context, child) {
        final t = LiziMotion.ease.transform(_enter.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 8),
            child: child,
          ),
        );
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(() => _quote = LiteratureQuote.randomLocal());
          unawaited(_load());
        },
        child: Padding(
        padding: const EdgeInsets.fromLTRB(2, 6, 8, 8),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 2,
                margin: const EdgeInsets.only(top: 4, bottom: 4, right: 14),
                color: scheme.onSurface.withValues(alpha: 0.22),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${now.month}月${now.day}日 · 星期$weekday',
                      style: TextStyle(
                        fontFamily: 'serif',
                        fontFamilyFallback: const [
                          'Noto Serif CJK SC',
                          'Source Han Serif SC',
                          'Songti SC',
                          'STSong',
                          'serif',
                        ],
                        fontSize: 12,
                        letterSpacing: 1.4,
                        height: 1.4,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _quote.text,
                      style: TextStyle(
                        fontFamily: 'serif',
                        fontFamilyFallback: const [
                          'Noto Serif CJK SC',
                          'Source Han Serif SC',
                          'Songti SC',
                          'STSong',
                          'serif',
                        ],
                        fontSize: 22,
                        height: 1.42,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _quote.credit,
                      style: TextStyle(
                        fontFamily: 'serif',
                        fontFamilyFallback: const [
                          'Noto Serif CJK SC',
                          'Source Han Serif SC',
                          'Songti SC',
                          'STSong',
                          'serif',
                        ],
                        fontSize: 12,
                        letterSpacing: 0.6,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({
    required this.accountCount,
    required this.lifetimeClaimed,
    required this.okSessionCount,
    required this.successRate,
  });

  final int accountCount;
  final int lifetimeClaimed;
  final int okSessionCount;
  final double successRate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rate = '${(successRate * 100).round()}%';
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 4),
      child: Row(
        children: [
          _StatCell(label: '累计领取', value: '$lifetimeClaimed'),
          _StatSep(color: scheme.outlineVariant),
          _StatCell(label: '成功次数', value: '$okSessionCount'),
          _StatSep(color: scheme.outlineVariant),
          _StatCell(label: '成功率', value: rate),
          _StatSep(color: scheme.outlineVariant),
          _StatCell(label: '账号', value: '$accountCount'),
        ],
      ),
    );
  }
}

class _StatSep extends StatelessWidget {
  const _StatSep({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      color: color,
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              height: 1.1,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              letterSpacing: 0.8,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('今日进度', style: TextStyle(fontWeight: FontWeight.w600)),
            SizedBox(height: 8),
            LinearProgressIndicator(minHeight: 3),
          ],
        ),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
        child: Column(
          children: [
            Icon(Icons.inbox_outlined, size: 36, color: scheme.onSurfaceVariant),
            const SizedBox(height: 12),
            const Text('暂无账号', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(
              '到账号页添加后再回来领取。',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _NeedAccountCard extends StatelessWidget {
  const _NeedAccountCard({required this.onAdd, required this.enabled});

  final VoidCallback onAdd;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '还没有账号',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '首页不负责添加账密。先到账号页保存一组邮箱和密码，再回来领取。',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: enabled ? onAdd : null,
              icon: const Icon(Icons.person_add_outlined),
              label: const Text('去账号页添加'),
            ),
            const SizedBox(height: 8),
            Text(
              '多账号、换号都在账号页。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer,
      child: ListTile(
        leading: Icon(Icons.error_outline, color: scheme.onErrorContainer),
        title: Text('出错了', style: TextStyle(color: scheme.onErrorContainer)),
        subtitle: Text(
          message,
          style: TextStyle(color: scheme.onErrorContainer),
        ),
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    required this.completed,
    required this.dailyLimit,
    required this.cooldownUntil,
    required this.now,
    this.busy = false,
    this.accountCount = 0,
  });

  /// 单号每日 3 次；合计上限 = 账号数 × 3。
  static const int perAccountLimit = 3;

  final int? completed;
  final int? dailyLimit;
  final DateTime? cooldownUntil;
  final DateTime now;
  final bool busy;
  final int accountCount;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final n = accountCount < 1 ? 1 : accountCount;
    final y = (dailyLimit != null && dailyLimit! > 0)
        ? dailyLimit!
        : perAccountLimit * n;
    final x = (completed ?? 0).clamp(0, y);
    final queried = dailyLimit != null && dailyLimit! > 0;
    final progress = (x / y).clamp(0.0, 1.0);
    final done = x >= y;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '今日已领',
                    style: text.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '$x / $y',
                  style: text.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    height: 1,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                minHeight: 3,
                value: busy && !queried ? null : progress,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _hint(
                x: x,
                y: y,
                done: done,
                queried: queried,
                busy: busy,
                cooldownUntil: cooldownUntil,
                now: now,
                accountCount: n,
              ),
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  static String _hint({
    required int x,
    required int y,
    required bool done,
    required bool queried,
    required bool busy,
    required DateTime? cooldownUntil,
    required DateTime now,
    required int accountCount,
  }) {
    if (busy) {
      return x > 0 ? '领取中 · 全部账号 $x / $y' : '领取中 · $accountCount 个号合计 $y 次';
    }
    if (done) return '今日已满 · $accountCount 个号合计 $y 次';
    final cool = _cooldownText(cooldownUntil, now);
    if (cool != null) return cool;
    if (!queried && x == 0) {
      return '$accountCount 个号，每号 $perAccountLimit 次，合计 $y';
    }
    return '全部账号已领 $x / $y';
  }

  static String? _cooldownText(DateTime? until, DateTime now) {
    if (until == null) return null;
    final remain = until.difference(now);
    if (remain <= Duration.zero) return '冷却结束，可以领下一份';
    final h = remain.inHours;
    final m = remain.inMinutes.remainder(60);
    final s = remain.inSeconds.remainder(60);
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    if (h > 0) {
      return '冷却 ${h.toString().padLeft(2, '0')}:$mm:$ss';
    }
    return '冷却 $mm:$ss';
  }
}

class _ActionRow extends StatefulWidget {
  const _ActionRow({
    required this.busy,
    this.onClaimAll,
    this.completed,
    this.dailyLimit,
  });

  final bool busy;
  final VoidCallback? onClaimAll;
  final int? completed;
  final int? dailyLimit;

  @override
  State<_ActionRow> createState() => _ActionRowState();
}

class _ActionRowState extends State<_ActionRow> {
  bool _burst = false;

  @override
  void didUpdateWidget(covariant _ActionRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final y = widget.dailyLimit ?? 0;
    final x = widget.completed ?? 0;
    if (widget.busy && y > 0 && x >= y && !_burst) {
      _burst = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final box = context.findRenderObject() as RenderBox?;
        if (box != null && box.hasSize) {
          burstConfetti(context, box.localToGlobal(box.size.center(Offset.zero)));
        }
      });
    }
    if (!widget.busy) _burst = false;
  }

  @override
  Widget build(BuildContext context) {
    final y = (widget.dailyLimit != null && widget.dailyLimit! > 0)
        ? widget.dailyLimit!
        : 3;
    final x = (widget.completed ?? 0).clamp(0, y);
    final progress = y <= 0 ? 0.0 : x / y;
    return ClaimPillRing(
      progress: progress,
      height: 56,
      child: SizedBox(
        width: double.infinity,
        height: 48,
        child: FilledButton(
          style: FilledButton.styleFrom(
            shape: const StadiumBorder(),
            minimumSize: const Size(0, 48),
            padding: EdgeInsets.zero,
          ),
          onPressed: widget.busy ? null : widget.onClaimAll,
          child: Text(
            progress > 0 ? '领取全部账号  $x/$y' : '领取全部账号',
          ),
        ),
      ),
    );
  }
}
