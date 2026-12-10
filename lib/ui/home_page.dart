import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/literature_quote.dart';
import '../theme.dart';
import 'widgets/confetti.dart';
import 'widgets/heatmap.dart';
import 'widgets/lizi_motion.dart';
import 'widgets/milk_glass.dart';

/// 首页三态。数据由上层注入，本页不访问 MethodChannel / HTTP。
enum HomePhase { loading, empty, ready, error }

class ClaimLogLine {
  const ClaimLogLine({
    required this.message,
    this.accountId,
    this.at,
    this.seq = 0,
  });

  final String message;
  final String? accountId;
  final DateTime? at;
  final int seq;
}

/// 轻量单账号快照，用于聚合统计已满/待领/领取中数量（适配 1~100+ 账号）。
class HomeAccountFolio {
  const HomeAccountFolio({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.isCurrent,
    required this.done,
    required this.limit,
    required this.claimedTotal,
    required this.successRate,
    this.claiming = false,
    this.queued = false,
  });

  final String id;
  final String title;
  final String subtitle;
  final bool isCurrent;
  final int done;
  final int limit;
  final int claimedTotal;
  final double successRate;
  final bool claiming;
  final bool queued;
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
    this.accountFolios = const [],
    this.scheduleEnabled = false,
    this.scheduleSummary = '已关闭',
    this.claimLanes = 1,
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
  final int todayDone;
  final int todayLimit;
  final List<HomeAccountFolio> accountFolios;
  final bool scheduleEnabled;
  final String scheduleSummary;
  final int claimLanes;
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
    List<HomeAccountFolio>? accountFolios,
    bool? scheduleEnabled,
    String? scheduleSummary,
    int? claimLanes,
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
      accountFolios: accountFolios ?? this.accountFolios,
      scheduleEnabled: scheduleEnabled ?? this.scheduleEnabled,
      scheduleSummary: scheduleSummary ?? this.scheduleSummary,
      claimLanes: claimLanes ?? this.claimLanes,
    );
  }
}

const _unset = Object();

String maskEmail(String email) {
  final s = email.trim();
  if (s.isEmpty) return '未命名账号';
  final at = s.indexOf('@');
  if (at <= 0) {
    return s.length <= 2 ? '${s[0]}*' : '${s.substring(0, 2)}***';
  }
  final local = s.substring(0, at);
  final host = s.substring(at);
  final head = local.length <= 2 ? local[0] : local.substring(0, 2);
  return '$head***$host';
}

class HomeController extends ChangeNotifier {
  HomeController({HomeSnapshot? snapshot})
      : snapshot = snapshot ?? const HomeSnapshot.empty();

  static const int maxClaimLogs = 400;

  HomeSnapshot snapshot;
  final Map<String, (int, int)> liveToday = {};
  final Set<String> claimingIds = {};
  final List<String> queuedIds = [];
  int _logSeq = 0;

  int get lastLogSeq => _logSeq;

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

  void appendClaimLog(String message, {DateTime? at, bool notify = true}) {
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
    final seq = ++_logSeq;
    final next = <ClaimLogLine>[
      if (prev.length >= maxClaimLogs)
        ...prev.sublist(prev.length - maxClaimLogs + 1)
      else
        ...prev,
      ClaimLogLine(
        message: parsed.$2,
        accountId: id,
        at: at ?? DateTime.now(),
        seq: seq,
      ),
    ];
    snapshot = snapshot.copyWith(
      lastClaimStatus: parsed.$2,
      completedCount: pair == null || !taggedForHome ? _unset : pair.$1,
      dailyLimit: pair == null || !taggedForHome ? _unset : pair.$2,
      claimLogs: next,
    );
    if (notify) notifyListeners();
  }
}

(String?, String) splitTaggedLog(String message) {
  final m = RegExp(r'^\[([^\]]+)\]\s*(.*)$').firstMatch(message);
  if (m == null) return (null, message);
  return (m.group(1), m.group(2) ?? '');
}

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
    this.visitEpoch = 0,
    this.onClaim,
    this.onQuery,
    this.onCopyJwt,
    this.onAccountTap,
    this.onClaimAll,
    this.onClaimAccountId,
    this.onThemeChanged,
    this.onOpenAppearance,
    this.onOpenSchedule,
    this.onOpenLanes,
  });

  final HomeController? controller;
  final HomeSnapshot? snapshot;
  final int visitEpoch;
  final HomeCredentialsCallback? onClaim;
  final HomeCredentialsCallback? onQuery;
  final VoidCallback? onCopyJwt;
  final VoidCallback? onAccountTap;
  final VoidCallback? onClaimAll;
  final ValueChanged<String>? onClaimAccountId;
  final ValueChanged<String>? onThemeChanged;
  final VoidCallback? onOpenAppearance;
  final VoidCallback? onOpenSchedule;
  final VoidCallback? onOpenLanes;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Timer? _ticker;
  DateTime _now = DateTime.now();
  String _checkedCoverPath = '';
  bool _checkedCoverExists = false;
  HomePhase _lastPhase = HomePhase.loading;
  int _motionEpoch = 0;

  bool _coverFileExists(String path) {
    if (path.isEmpty) return false;
    if (path == _checkedCoverPath) return _checkedCoverExists;
    _checkedCoverPath = path;
    _checkedCoverExists = File(path).existsSync();
    return _checkedCoverExists;
  }

  HomeSnapshot get _data =>
      widget.controller?.snapshot ??
      widget.snapshot ??
      const HomeSnapshot.empty();

  @override
  void initState() {
    super.initState();
    _lastPhase = _data.phase;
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
    if (oldWidget.visitEpoch != widget.visitEpoch) {
      _motionEpoch++;
    }
    if (_lastPhase == HomePhase.loading && _data.phase != HomePhase.loading) {
      _motionEpoch++;
    }
    _lastPhase = _data.phase;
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
    if (_lastPhase == HomePhase.loading && _data.phase != HomePhase.loading) {
      _motionEpoch++;
    }
    _lastPhase = _data.phase;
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
  }

  void _cycleTheme() {
    final next = LiziTheme.nextId(PaletteScope.of(context).id);
    widget.onThemeChanged?.call(next);
  }

  void _handlePaletteTap() {
    if (widget.onOpenAppearance != null) {
      widget.onOpenAppearance!();
      return;
    }
    _cycleTheme();
  }

  @override
  Widget build(BuildContext context) {
    final appearance = LiziAppearanceScope.maybeOf(context);
    final customPath = appearance?.customCoverPath ?? '';
    final coverOpacity = appearance?.coverOpacity ?? 0.75;
    final showAmbientCover =
        (appearance?.coverMode ?? CoverMode.defaultArt) ==
            CoverMode.customImage &&
        _coverFileExists(customPath);

    return Scaffold(
      body: ArchiveGridBackdrop(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (showAmbientCover)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: (MediaQuery.sizeOf(context).height * 0.48)
                    .clamp(360.0, 500.0),
                child: IgnorePointer(
                  child: _SeamlessAnimeTopBackdrop(
                    path: customPath,
                    opacity: coverOpacity,
                  ),
                ),
              ),
            SafeArea(
              bottom: false,
              child: ListenableBuilder(
                listenable: widget.controller ?? _silentListenable,
                builder: (context, _) {
                  final data = _data;
                  final busy = data.busy || data.phase == HomePhase.loading;
                  final activeLanes = widget.controller?.activeLaneCount ?? 0;
                  final queuedCount = widget.controller?.queuedIds.length ?? 0;
                  final dockPad = LiziTheme.dockClearance(context);

                  return Column(
                    children: [
                      LiziMasthead(
                        title: '栗子助手',
                        code: 'LIZI / DAILY ARCHIVE',
                        hasBackdrop: showAmbientCover,
                        actions: [
                          GestureDetector(
                            onLongPress: _cycleTheme,
                            child: PaperCircleButton(
                              tooltip: '主题与外观（长按速切配色）',
                              liveBlur: showAmbientCover,
                              onPressed: _handlePaletteTap,
                              child:
                                  const Icon(Icons.palette_outlined, size: 19),
                            ),
                          ),
                        ],
                      ),
                      if (data.busy)
                        const LinearProgressIndicator(minHeight: 2),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final maxW = constraints.maxWidth;
                            final availH = math.max(
                              0.0,
                              constraints.maxHeight - dockPad - 10,
                            );

                            // 大屏 / 折叠屏展开态 / 平板横竖屏：切换紧凑双栏控制台，绝不拉成稀疏竖条
                            if (maxW >= 680) {
                              final wideDial =
                                  (availH * 0.34).clamp(176.0, 232.0);
                              final wideBarH =
                                  (availH * 0.095).clamp(36.0, 64.0);
                              final hPad = ((maxW - 860) / 2).clamp(24.0, 72.0);
                              return SingleChildScrollView(
                                primary: false,
                                physics: const BouncingScrollPhysics(
                                  parent: AlwaysScrollableScrollPhysics(),
                                ),
                                padding: EdgeInsets.fromLTRB(
                                  hPad,
                                  12,
                                  hPad,
                                  dockPad,
                                ),
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(minHeight: availH),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      ArchiveStagger(
                                        index: 0,
                                        epoch: _motionEpoch,
                                        child: _TopEditorialQuote(
                                          hasBackdrop: showAmbientCover,
                                        ),
                                      ),
                                      const SizedBox(height: 20),
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Expanded(
                                            flex: 11,
                                            child: ArchiveStagger(
                                              index: 1,
                                              epoch: _motionEpoch,
                                              child: _CommandSanctuaryHero(
                                                data: data,
                                                busy: busy,
                                                now: _now,
                                                activeLanes: activeLanes,
                                                queuedCount: queuedCount,
                                                motionEpoch: _motionEpoch,
                                                hasBackdrop: showAmbientCover,
                                                backdropOpacity: coverOpacity,
                                                dialSize: wideDial,
                                                actionHeight: 50,
                                                summaryGap: 14,
                                                actionGap: 18,
                                                onClaimAll: widget.onClaimAll,
                                                onOpenAccounts: _onAccountChip,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 24),
                                          Expanded(
                                            flex: 12,
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                if (data.errorMessage != null &&
                                                    data.errorMessage!
                                                        .isNotEmpty)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                      bottom: 10,
                                                    ),
                                                    child: _InlineNotice(
                                                      message:
                                                          data.errorMessage!,
                                                    ),
                                                  ),
                                                if (data.loginError != null &&
                                                    data.loginError!.isNotEmpty)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                      bottom: 10,
                                                    ),
                                                    child: _InlineNotice(
                                                      message: data.loginError!,
                                                    ),
                                                  ),
                                                ArchiveStagger(
                                                  index: 2,
                                                  epoch: _motionEpoch,
                                                  child: _QuickControlRow(
                                                    scheduleEnabled:
                                                        data.scheduleEnabled,
                                                    scheduleSummary:
                                                        data.scheduleSummary,
                                                    claimLanes: data.claimLanes,
                                                    activeLanes: activeLanes,
                                                    verticalPadding: 16,
                                                    onOpenSchedule:
                                                        widget.onOpenSchedule,
                                                    onOpenLanes:
                                                        widget.onOpenLanes,
                                                  ),
                                                ),
                                                const SizedBox(height: 12),
                                                ArchiveStagger(
                                                  index: 3,
                                                  epoch: _motionEpoch,
                                                  child: _StatsAndRhythmCard(
                                                    lifetimeClaimed:
                                                        data.lifetimeClaimed,
                                                    okSessionCount:
                                                        data.okSessionCount,
                                                    successRate:
                                                        data.successRate,
                                                    streakDays: data.streakDays,
                                                    days: data.monthHeat,
                                                    motionEpoch: _motionEpoch,
                                                    barMaxHeight: wideBarH,
                                                    verticalPadding: 16,
                                                    liveStatus: busy
                                                        ? data.lastClaimStatus
                                                        : null,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }

                            // 手机竖屏（16:9 / 19.5:9 / 20.5:9 如 2712×1220 / 21:9）：
                            // 严格锁紧组件间距上限，把额外高度优先分配给表盘实体、节律柱与卡片呼吸感，
                            // 绝不用松散大留白硬撑高度。
                            final extra = (availH - 590.0).clamp(0.0, 260.0);
                            final dialSize =
                                (168.0 + extra * 0.34).clamp(164.0, 238.0);
                            final actionH =
                                (46.0 + extra * 0.036).clamp(46.0, 52.0);
                            final bentoPadV =
                                (13.0 + extra * 0.038).clamp(12.0, 20.0);
                            final barMaxH =
                                (28.0 + extra * 0.19).clamp(26.0, 68.0);
                            final statsPadV =
                                (13.0 + extra * 0.036).clamp(12.0, 19.0);
                            final heroTopGap =
                                (10.0 + extra * 0.065).clamp(8.0, 22.0);
                            final heroBotGap =
                                (14.0 + extra * 0.065).clamp(12.0, 24.0);
                            final summaryGap =
                                (12.0 + extra * 0.025).clamp(10.0, 17.0);
                            final actionGap =
                                (15.0 + extra * 0.030).clamp(13.0, 21.0);

                            return SingleChildScrollView(
                              primary: false,
                              physics: const BouncingScrollPhysics(
                                parent: AlwaysScrollableScrollPhysics(),
                              ),
                              padding: EdgeInsets.fromLTRB(
                                16,
                                8,
                                16,
                                dockPad,
                              ),
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: 520,
                                    minHeight: availH,
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      // 1. 轻小说扉页式开场：开放式「每日一言」题词（自定义背景时自动加柔雾底座保可读）
                                      ArchiveStagger(
                                        index: 0,
                                        epoch: _motionEpoch,
                                        child: _TopEditorialQuote(
                                          hasBackdrop: showAmbientCover,
                                        ),
                                      ),

                                      SizedBox(height: heroTopGap),

                                      // 2. 精密刻度环形总控仪 + 双胶囊主操作栏（随屏幕尺寸等比饱满放大）
                                      ArchiveStagger(
                                        index: 1,
                                        epoch: _motionEpoch,
                                        child: _CommandSanctuaryHero(
                                          data: data,
                                          busy: busy,
                                          now: _now,
                                          activeLanes: activeLanes,
                                          queuedCount: queuedCount,
                                          motionEpoch: _motionEpoch,
                                          hasBackdrop: showAmbientCover,
                                          backdropOpacity: coverOpacity,
                                          dialSize: dialSize,
                                          actionHeight: actionH,
                                          summaryGap: summaryGap,
                                          actionGap: actionGap,
                                          onClaimAll: widget.onClaimAll,
                                          onOpenAccounts: _onAccountChip,
                                        ),
                                      ),

                                      if (data.errorMessage != null &&
                                          data.errorMessage!.isNotEmpty)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(top: 10),
                                          child: _InlineNotice(
                                            message: data.errorMessage!,
                                          ),
                                        ),

                                      if (data.loginError != null &&
                                          data.loginError!.isNotEmpty)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(top: 8),
                                          child: _InlineNotice(
                                            message: data.loginError!,
                                          ),
                                        ),

                                      SizedBox(height: heroBotGap),

                                      // 3. 双列实控 Bento：自动定时 + 并发泳道（紧耦合下层控制舱）
                                      ArchiveStagger(
                                        index: 2,
                                        epoch: _motionEpoch,
                                        child: _QuickControlRow(
                                          scheduleEnabled: data.scheduleEnabled,
                                          scheduleSummary: data.scheduleSummary,
                                          claimLanes: data.claimLanes,
                                          activeLanes: activeLanes,
                                          verticalPadding: bentoPadV,
                                          onOpenSchedule: widget.onOpenSchedule,
                                          onOpenLanes: widget.onOpenLanes,
                                        ),
                                      ),

                                      const SizedBox(height: 12),

                                      // 4. 底部沉淀：一体化数据与近 7 日节律卡稳稳收尾
                                      ArchiveStagger(
                                        index: 3,
                                        epoch: _motionEpoch,
                                        child: _StatsAndRhythmCard(
                                          lifetimeClaimed: data.lifetimeClaimed,
                                          okSessionCount: data.okSessionCount,
                                          successRate: data.successRate,
                                          streakDays: data.streakDays,
                                          days: data.monthHeat,
                                          motionEpoch: _motionEpoch,
                                          barMaxHeight: barMaxH,
                                          verticalPadding: statsPadV,
                                          liveStatus: busy
                                              ? data.lastClaimStatus
                                              : null,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 顶部区域自定义氛围背景：限定在首页上部区域，由用户滑轨直控透明度，
/// 仅在底缘柔和渐隐融入纸面，彻底取消双重压暗。
class _SeamlessAnimeTopBackdrop extends StatelessWidget {
  const _SeamlessAnimeTopBackdrop({
    required this.path,
    required this.opacity,
  });

  final String path;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final decodeW = (MediaQuery.sizeOf(context).width * dpr)
        .round()
        .clamp(540, 960);
    final imgOpacity = opacity.clamp(0.20, 1.0);

    return Stack(
      fit: StackFit.expand,
      children: [
        Opacity(
          opacity: imgOpacity,
          child: Image.file(
            File(path),
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            cacheWidth: decodeW,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                surface.withValues(alpha: 0.0),
                surface.withValues(alpha: 0.0),
                surface.withValues(alpha: 0.62),
                surface,
              ],
              stops: const [0.0, 0.58, 0.84, 1.0],
            ),
          ),
        ),
      ],
    );
  }
}

/// 精密刻度环形总控仪 + 双胶囊主操作栏。
class _CommandSanctuaryHero extends StatefulWidget {
  const _CommandSanctuaryHero({
    required this.data,
    required this.busy,
    required this.now,
    required this.activeLanes,
    required this.queuedCount,
    this.motionEpoch = 0,
    this.hasBackdrop = false,
    this.backdropOpacity = 0.75,
    required this.dialSize,
    required this.actionHeight,
    this.summaryGap = 12.0,
    this.actionGap = 16.0,
    required this.onClaimAll,
    required this.onOpenAccounts,
  });

  final HomeSnapshot data;
  final bool busy;
  final DateTime now;
  final int activeLanes;
  final int queuedCount;
  final int motionEpoch;
  final bool hasBackdrop;
  final double backdropOpacity;
  final double dialSize;
  final double actionHeight;
  final double summaryGap;
  final double actionGap;
  final VoidCallback? onClaimAll;
  final VoidCallback onOpenAccounts;

  @override
  State<_CommandSanctuaryHero> createState() => _CommandSanctuaryHeroState();
}

class _CommandSanctuaryHeroState extends State<_CommandSanctuaryHero>
    with SingleTickerProviderStateMixin {
  late final AnimationController _orbit;
  final GlobalKey _dialKey = GlobalKey();
  bool _burst = false;

  @override
  void initState() {
    super.initState();
    _orbit = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
      animationBehavior: AnimationBehavior.preserve,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncOrbit();
  }

  void _syncOrbit() {
    final reduced = LiziMotion.reducedOf(context);
    if (widget.busy && !reduced) {
      if (!_orbit.isAnimating) _orbit.repeat();
    } else if (_orbit.isAnimating) {
      _orbit.stop();
      _orbit.value = 0;
    }
  }

  @override
  void didUpdateWidget(covariant _CommandSanctuaryHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncOrbit();
    final prevY = oldWidget.data.todayLimit;
    final prevX = oldWidget.data.todayDone;
    final wasDone =
        oldWidget.data.phase != HomePhase.empty && prevY > 0 && prevX >= prevY;
    final y = widget.data.todayLimit;
    final x = widget.data.todayDone;
    final nowDone = widget.data.phase != HomePhase.empty && y > 0 && x >= y;
    final completedNow = !wasDone &&
        nowDone &&
        (oldWidget.busy || widget.busy || oldWidget.data.phase == HomePhase.ready);
    if (completedNow && !_burst) {
      _burst = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _triggerDialConfetti();
      });
    }
    if (!nowDone) _burst = false;
  }

  void _triggerDialConfetti() {
    if (LiziMotion.reducedOf(context)) return;
    final box = _dialKey.currentContext?.findRenderObject() as RenderBox? ??
        context.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      LiziHaptics.medium(context);
      burstConfetti(
        context,
        box.localToGlobal(box.size.center(Offset.zero)),
      );
    }
  }

  @override
  void dispose() {
    _orbit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final data = widget.data;
    final isEmpty = data.phase == HomePhase.empty;
    final n = data.accountCount;
    final y = data.todayLimit > 0 ? data.todayLimit : math.max(n, 1) * 3;
    final x = data.todayDone.clamp(0, y);
    final done = !isEmpty && x >= y;
    final progress = isEmpty || y <= 0 ? 0.0 : (x / y).clamp(0.0, 1.0);

    var fullAccounts = 0;
    for (final f in data.accountFolios) {
      final lim = f.limit <= 0 ? 3 : f.limit;
      if (f.done >= lim) fullAccounts++;
    }
    final pendingAccounts = math.max(0, n - fullAccounts);

    final String statusBadge;
    final String summaryLine;
    if (isEmpty) {
      statusBadge = '未配置';
      summaryLine = '先到账号页添加邮箱与密码即可开始';
    } else if (widget.busy) {
      statusBadge = widget.activeLanes > 1
          ? '${widget.activeLanes} 路并发中'
          : '领取中';
      summaryLine = widget.queuedCount > 0
          ? '正在领取 ${widget.activeLanes} 个 · 排队 ${widget.queuedCount} 个'
          : '全部账号进度 $x / $y · 请保持前台或通知存活';
    } else if (done) {
      statusBadge = '今日已满';
      summaryLine = '$n 个账号全部完成 · 共计 $y 次';
    } else {
      final cool = _cooldownText(data.cooldownUntil, widget.now);
      statusBadge = cool != null ? '冷却中' : '就绪';
      summaryLine = cool ??
          '共 $n 个账号 · 待领 $pendingAccounts · 已满 $fullAccounts';
    }

    final dialSize = widget.dialSize;
    final countFont = (dialSize * 0.232).clamp(38.0, 50.0);
    final limitFont = (dialSize * 0.088).clamp(14.5, 18.5);
    final reduced = LiziMotion.reducedOf(context);

    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Column(
        children: [
          PressScale(
            scaleTo: 0.96,
            child: GestureDetector(
              key: _dialKey,
              onTap: () {
                if (done) {
                  _triggerDialConfetti();
                } else {
                  LiziHaptics.selection(context);
                }
              },
              child: SizedBox(
                width: dialSize,
                height: dialSize,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PreservedTweenBuilder(
                      key: ValueKey('dial-sweep-${widget.motionEpoch}'),
                      begin: reduced ? progress : 0.0,
                      end: progress,
                      duration: reduced
                          ? Duration.zero
                          : const Duration(milliseconds: 860),
                      curve: LiziMotion.settle,
                      builder: (context, val, _) {
                        return AnimatedBuilder(
                          animation: _orbit,
                          builder: (context, _) {
                            return CustomPaint(
                              size: Size.square(dialSize),
                              painter: _PrecisionDialPainter(
                                progress: val,
                                orbitPhase: widget.busy ? _orbit.value : -1.0,
                                primary: scheme.primary,
                                track: scheme.outlineVariant
                                    .withValues(alpha: widget.hasBackdrop ? 0.56 : 0.42),
                                tick: scheme.onSurfaceVariant
                                    .withValues(alpha: widget.hasBackdrop ? 0.44 : 0.28),
                                surfaceGlow:
                                    scheme.primary.withValues(alpha: 0.09),
                                lensBackdrop: widget.hasBackdrop
                                    ? scheme.surface.withValues(
                                        alpha: (widget.backdropOpacity * 0.58)
                                            .clamp(0.18, 0.56),
                                      )
                                    : null,
                              ),
                            );
                          },
                        );
                      },
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PreservedSwitcher(
                          duration: LiziMotion.enter,
                          scale: true,
                          slideBegin: const Offset(0, 0.14),
                          child: Container(
                            key: ValueKey(statusBadge),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: (done || widget.busy)
                                  ? scheme.primary.withValues(alpha: 0.14)
                                  : scheme.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              statusBadge,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: (done || widget.busy)
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (isEmpty)
                          Text(
                            '—',
                            style: TextStyle(
                              fontSize: countFont,
                              height: 1.05,
                              fontWeight: FontWeight.w300,
                              color: scheme.onSurfaceVariant,
                            ),
                          )
                        else
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              SmoothCount(
                                value: x,
                                style: TextStyle(
                                  fontSize: countFont,
                                  height: 1.0,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -1.4,
                                  color:
                                      done ? scheme.primary : scheme.onSurface,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              Text(
                                '/$y',
                                style: TextStyle(
                                  fontSize: limitFont,
                                  height: 1.0,
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onSurfaceVariant,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        const SizedBox(height: 5),
                        Text(
                          '今日已领',
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: 1.0,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(height: widget.summaryGap),
          Text(
            summaryLine,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              color: widget.hasBackdrop
                  ? scheme.onSurface.withValues(alpha: 0.78)
                  : scheme.onSurfaceVariant,
              shadows: widget.hasBackdrop
                  ? [
                      Shadow(
                        color: scheme.surface.withValues(alpha: 0.85),
                        blurRadius: 8,
                      ),
                    ]
                  : null,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          SizedBox(height: widget.actionGap),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: PressScale(
                  enabled: !widget.busy,
                  scaleTo: 0.97,
                  child: SizedBox(
                    height: widget.actionHeight,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        shape: const StadiumBorder(),
                        elevation: 0,
                      ),
                      onPressed: widget.busy
                          ? null
                          : () {
                              if (isEmpty) {
                                widget.onOpenAccounts();
                                return;
                              }
                              if (done && !reduced) {
                                _triggerDialConfetti();
                              }
                              widget.onClaimAll?.call();
                            },
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (widget.busy) ...[
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: scheme.onPrimary,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Text(
                            isEmpty
                                ? '去账号页添加'
                                : (widget.busy
                                    ? '并发领取中…'
                                    : (done
                                        ? '今日已领满'
                                        : '领取全部账号')),
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (!isEmpty) ...[
                const SizedBox(width: 10),
                PressScale(
                  scaleTo: 0.95,
                  child: MilkGlassSurface(
                    borderRadius:
                        BorderRadius.circular(widget.actionHeight / 2),
                    blurSigma: 18,
                    opacity: scheme.brightness == Brightness.dark ? 0.92 : 0.80,
                    showShadow: false,
                    liveBlur: widget.hasBackdrop,
                    child: InkWell(
                      borderRadius:
                          BorderRadius.circular(widget.actionHeight / 2),
                      onTap: widget.onOpenAccounts,
                      child: SizedBox(
                        height: widget.actionHeight,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 15),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.people_outline_rounded,
                                size: 17,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '$n 账号',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onSurface,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  static String? _cooldownText(DateTime? until, DateTime now) {
    if (until == null) return null;
    final remain = until.difference(now);
    if (remain <= Duration.zero) return '冷却结束 · 可以继续领取';
    final h = remain.inHours;
    final m = remain.inMinutes.remainder(60);
    final s = remain.inSeconds.remainder(60);
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return h > 0
        ? '冷却 ${h.toString().padLeft(2, '0')}:$mm:$ss'
        : '冷却 $mm:$ss';
  }
}

/// 双列实控 Bento：定时闹钟 + 并发泳道（直达修改，和首页功能强联动）。
class _QuickControlRow extends StatelessWidget {
  const _QuickControlRow({
    required this.scheduleEnabled,
    required this.scheduleSummary,
    required this.claimLanes,
    required this.activeLanes,
    this.verticalPadding = 13.0,
    this.onOpenSchedule,
    this.onOpenLanes,
  });

  final bool scheduleEnabled;
  final String scheduleSummary;
  final int claimLanes;
  final int activeLanes;
  final double verticalPadding;
  final VoidCallback? onOpenSchedule;
  final VoidCallback? onOpenLanes;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tier = claimLanes <= 4
        ? '静谧省电'
        : (claimLanes <= 12 ? '均衡并发' : '极速扫号');
    final cleanSched = scheduleSummary
        .replaceFirst('已开启 · ', '')
        .replaceFirst('每隔 ', '每 ');

    Widget wrapCard({required Widget child, VoidCallback? onTap}) {
      return Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: child),
      );
    }

    return Row(
      children: [
        Expanded(
          child: PressScale(
            enabled: onOpenSchedule != null,
            scaleTo: 0.965,
            child: wrapCard(
              onTap: onOpenSchedule,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  14,
                  verticalPadding,
                  12,
                  verticalPadding,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.alarm_rounded,
                          size: 16,
                          color: scheduleEnabled
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '自动定时',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: scheduleEnabled
                                ? scheme.primary
                                : scheme.outlineVariant,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      scheduleEnabled ? cleanSched : '未开启',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: scheme.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      scheduleEnabled ? '到点后台自动领' : '轻点设置定时',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: PressScale(
            enabled: onOpenLanes != null,
            scaleTo: 0.965,
            child: wrapCard(
              onTap: onOpenLanes,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  14,
                  verticalPadding,
                  12,
                  verticalPadding,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.tune_rounded,
                          size: 16,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '并发泳道',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const Spacer(),
                        _MiniLaneBars(lanes: claimLanes),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '$claimLanes 线程',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: scheme.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      activeLanes > 0 ? '运行中 $activeLanes 路' : tier,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: activeLanes > 0
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MiniLaneBars extends StatelessWidget {
  const _MiniLaneBars({required this.lanes});
  final int lanes;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final activeBars = lanes <= 3
        ? 1
        : (lanes <= 7 ? 2 : (lanes <= 14 ? 3 : 4));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 1; i <= 4; i++) ...[
          if (i > 1) const SizedBox(width: 2),
          AnimatedContainer(
            duration: LiziMotion.enter,
            curve: LiziMotion.settle,
            width: 3,
            height: 4.0 + i * 2.2,
            decoration: BoxDecoration(
              color: i <= activeBars
                  ? scheme.primary
                  : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
        ],
      ],
    );
  }
}

/// 一体化数据 + 近 7 日节律卡：精炼替代大片空白的 365 天日历。
class _StatsAndRhythmCard extends StatelessWidget {
  const _StatsAndRhythmCard({
    required this.lifetimeClaimed,
    required this.okSessionCount,
    required this.successRate,
    required this.streakDays,
    required this.days,
    this.motionEpoch = 0,
    this.barMaxHeight = 28.0,
    this.verticalPadding = 13.0,
    this.liveStatus,
  });

  final int lifetimeClaimed;
  final int okSessionCount;
  final double successRate;
  final int streakDays;
  final List<({DateTime day, int count})> days;
  final int motionEpoch;
  final double barMaxHeight;
  final double verticalPadding;
  final String? liveStatus;

  List<({DateTime day, int count})> _last7Days() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final map = <String, int>{};
    for (final d in days) {
      map['${d.day.year}-${d.day.month}-${d.day.day}'] = d.count;
    }
    return [
      for (var i = 6; i >= 0; i--)
        (() {
          final day = today.subtract(Duration(days: i));
          final c = map['${day.year}-${day.month}-${day.day}'] ?? 0;
          return (day: day, count: c);
        })(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rate = '${(successRate * 100).round()}%';
    final week = _last7Days();
    var maxC = 1;
    var weekTotal = 0;
    for (final d in week) {
      if (d.count > maxC) maxC = d.count;
      weekTotal += d.count;
    }
    const wkNames = ['一', '二', '三', '四', '五', '六', '日'];

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              verticalPadding + 1,
              16,
              verticalPadding,
            ),
            child: Row(
              children: [
                _StatMetric(
                  label: '累计领取',
                  value: '$lifetimeClaimed',
                  numericValue: lifetimeClaimed,
                ),
                _MetricRule(color: scheme.outlineVariant),
                _StatMetric(
                  label: '成功会话',
                  value: '$okSessionCount',
                  numericValue: okSessionCount,
                ),
                _MetricRule(color: scheme.outlineVariant),
                _StatMetric(label: '成功率', value: rate, accent: true),
                _MetricRule(color: scheme.outlineVariant),
                _StatMetric(
                  label: '连续天数',
                  value: '$streakDays',
                  numericValue: streakDays,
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
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              verticalPadding - 1,
              16,
              verticalPadding,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      liveStatus != null && liveStatus!.isNotEmpty
                          ? '实时状态'
                          : '近 7 日节律',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      liveStatus != null && liveStatus!.isNotEmpty
                          ? liveStatus!
                          : (weekTotal == 0
                              ? '本周待启'
                              : '近 7 日 $weekTotal 次会话'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: liveStatus != null && liveStatus!.isNotEmpty
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 11),
                Row(
                  children: [
                    for (var i = 0; i < week.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          children: [
                            SizedBox(
                              height: barMaxHeight,
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: PreservedTweenBuilder(
                                  key: ValueKey('bar-$motionEpoch-$i'),
                                  begin: LiziMotion.reducedOf(context)
                                      ? 1.0
                                      : 0.0,
                                  end: 1.0,
                                  duration: Duration(
                                    milliseconds: 460 + i * 55,
                                  ),
                                  curve: LiziMotion.springOut,
                                  builder: (context, rise, _) {
                                    final targetH = week[i].count > 0
                                        ? (10.0 +
                                                (week[i].count / maxC) *
                                                    (barMaxHeight - 10.0))
                                            .clamp(10.0, barMaxHeight)
                                        : 6.0;
                                    final h = 6.0 +
                                        (targetH - 6.0) * rise.clamp(0.0, 1.08);
                                    return Container(
                                      width: double.infinity,
                                      height: h.clamp(6.0, barMaxHeight),
                                      decoration: BoxDecoration(
                                        color: week[i].count > 0
                                            ? scheme.primary.withValues(
                                                alpha: 0.45 +
                                                    (week[i].count / maxC) *
                                                        0.55,
                                              )
                                            : scheme.surfaceContainerHighest,
                                        borderRadius: BorderRadius.circular(5),
                                        border: i == week.length - 1
                                            ? Border.all(
                                                color: scheme.primary
                                                    .withValues(alpha: 0.55),
                                                width: 1,
                                              )
                                            : null,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              i == week.length - 1
                                  ? '今'
                                  : wkNames[week[i].day.weekday - 1],
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: i == week.length - 1
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: i == week.length - 1
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    return Card(child: body);
  }
}

/// 顶部开放式「每日一言」扉页题词：保持无框通透，自定义顶部背景时附加轻柔字影保可读。
class _TopEditorialQuote extends StatefulWidget {
  const _TopEditorialQuote({this.hasBackdrop = false});

  final bool hasBackdrop;

  @override
  State<_TopEditorialQuote> createState() => _TopEditorialQuoteState();
}

class _TopEditorialQuoteState extends State<_TopEditorialQuote> {
  LiteratureQuote _quote = LiteratureQuote.randomLocal();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final q = await LiteratureQuote.fetch();
    if (!mounted) return;
    setState(() => _quote = q);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduced = LiziMotion.reducedOf(context);
    final now = DateTime.now();
    final weekday =
        const ['一', '二', '三', '四', '五', '六', '日'][now.weekday - 1];

    final activeFont = LiziAppearanceScope.maybeOf(context)?.fontFamily;
    final quoteFamily = activeFont == null ? 'serif' : null;
    final quoteFallback = activeFont == null
        ? const [
            'Noto Serif CJK SC',
            'Source Han Serif SC',
            'Songti SC',
            'serif',
          ]
        : null;
    final halo = widget.hasBackdrop
        ? <Shadow>[
            Shadow(
              color: scheme.surface.withValues(alpha: 0.82),
              blurRadius: 8,
            ),
          ]
        : null;
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
      child: PreservedSwitcher(
          duration: reduced
              ? Duration.zero
              : const Duration(milliseconds: 340),
          curve: LiziMotion.settle,
          slideBegin: const Offset(0, 0.18),
          alignment: Alignment.centerLeft,
          child: IntrinsicHeight(
            key: ValueKey(_quote.text),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 2.2,
                  margin: const EdgeInsets.only(top: 2, bottom: 2, right: 11),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _quote.text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: quoteFamily,
                          fontFamilyFallback: quoteFallback,
                          fontSize: 14,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                          shadows: halo,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _quote.credit,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: quoteFamily,
                                fontFamilyFallback: quoteFallback,
                                fontSize: 11,
                                color: widget.hasBackdrop
                                    ? scheme.onSurface.withValues(alpha: 0.78)
                                    : scheme.onSurfaceVariant,
                                shadows: halo,
                              ),
                            ),
                          ),
                          Text(
                            '${now.month}月${now.day}日 · 周$weekday',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10.5,
                              color: widget.hasBackdrop
                                  ? scheme.onSurface.withValues(alpha: 0.78)
                                  : scheme.onSurfaceVariant
                                      .withValues(alpha: 0.85),
                              shadows: halo,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        LiziHaptics.selection(context);
        setState(() => _quote = LiteratureQuote.randomLocal());
        unawaited(_load());
      },
      child: content,
    );
  }
}

/// 精密腕表级弧形总控表盘：48 枚极细外圈刻度 + 柔和光晕底 + 平滑莫奈主进度弧 + 领取中流光轨道。
class _PrecisionDialPainter extends CustomPainter {
  const _PrecisionDialPainter({
    required this.progress,
    required this.orbitPhase,
    required this.primary,
    required this.track,
    required this.tick,
    required this.surfaceGlow,
    this.lensBackdrop,
  });

  final double progress;
  final double orbitPhase;
  final Color primary;
  final Color track;
  final Color tick;
  final Color surfaceGlow;
  final Color? lensBackdrop;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final outerR = size.shortestSide / 2 - 2;
    final ringR = outerR - 12;

    // 自定义高清背景开启时，仅在表盘内圈铺一层柔和光学透镜底，保证 9/9 与状态标清晰不花眼，
    // 表盘外围背景图 100% 完整通透无遮挡。
    if (lensBackdrop != null) {
      canvas.drawCircle(
        c,
        ringR - 3,
        Paint()
          ..shader = RadialGradient(
            colors: [
              lensBackdrop!,
              lensBackdrop!.withValues(alpha: lensBackdrop!.a * 0.62),
              lensBackdrop!.withValues(alpha: 0.0),
            ],
            stops: const [0.0, 0.76, 1.0],
          ).createShader(Rect.fromCircle(center: c, radius: ringR - 3)),
      );
    }

    final pulse = orbitPhase >= 0
        ? (0.85 + 0.30 * math.sin(orbitPhase * math.pi * 2))
        : 1.0;
    canvas.drawCircle(
      c,
      ringR - 4,
      Paint()
        ..shader = RadialGradient(
          colors: [
            surfaceGlow.withValues(alpha: (surfaceGlow.a * pulse).clamp(0, 1)),
            surfaceGlow.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: ringR)),
    );

    const totalTicks = 48;
    for (var i = 0; i < totalTicks; i++) {
      final a = -math.pi / 2 + (i / totalTicks) * math.pi * 2;
      final major = i % 4 == 0;
      final len = major ? 6.5 : 3.4;
      final isFilled = (i / totalTicks) <= progress && progress > 0;
      final p = Paint()
        ..color = isFilled ? primary.withValues(alpha: 0.78) : tick
        ..strokeWidth = major ? 1.3 : 0.85
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(
          c.dx + math.cos(a) * (outerR - len),
          c.dy + math.sin(a) * (outerR - len),
        ),
        Offset(
          c.dx + math.cos(a) * outerR,
          c.dy + math.sin(a) * outerR,
        ),
        p,
      );
    }

    const stroke = 6.2;
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );

    if (progress > 0) {
      final sweep = math.pi * 2 * progress.clamp(0.0, 1.0);
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: ringR),
        -math.pi / 2,
        sweep,
        false,
        Paint()
          ..color = primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
      // 扫弧过程中在弧线前沿点亮柔和光珠，落定后自然隐去
      if (progress > 0.02 && progress < 0.995) {
        final tipAngle = -math.pi / 2 + sweep;
        final tip = Offset(
          c.dx + math.cos(tipAngle) * ringR,
          c.dy + math.sin(tipAngle) * ringR,
        );
        canvas.drawCircle(
          tip,
          stroke * 1.45,
          Paint()..color = primary.withValues(alpha: 0.28),
        );
        canvas.drawCircle(
          tip,
          stroke * 0.56,
          Paint()..color = Colors.white.withValues(alpha: 0.92),
        );
      }
    }

    // 并发领取进行中：沿表盘柔光旋转的彗尾弧（静止时 orbitPhase < 0，零开销）
    if (orbitPhase >= 0) {
      final start = -math.pi / 2 + orbitPhase * math.pi * 2;
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: ringR),
        start,
        math.pi * 0.52,
        false,
        Paint()
          ..color = primary.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke + 1.2
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_PrecisionDialPainter old) =>
      old.progress != progress ||
      old.orbitPhase != orbitPhase ||
      old.primary != primary ||
      old.track != track ||
      old.tick != tick ||
      old.lensBackdrop != lensBackdrop;
}

class _MetricRule extends StatelessWidget {
  const _MetricRule({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 0.7,
      height: 24,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: color.withValues(alpha: 0.55),
    );
  }
}

class _StatMetric extends StatelessWidget {
  const _StatMetric({
    required this.label,
    required this.value,
    this.numericValue,
    this.accent = false,
  });

  final String label;
  final String value;
  final int? numericValue;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final valueStyle = TextStyle(
      fontSize: 18.5,
      height: 1.1,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.5,
      color: accent ? scheme.primary : scheme.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (numericValue != null)
            SmoothCount(value: numericValue!, style: valueStyle)
          else
            Text(value, style: valueStyle),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              letterSpacing: 0.3,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineNotice extends StatelessWidget {
  const _InlineNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: scheme.onErrorContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                color: scheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
