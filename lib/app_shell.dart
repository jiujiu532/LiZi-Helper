import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/store.dart';
import 'models.dart';
import 'native/helper_channel.dart';
import 'theme.dart';
import 'ui/accounts_page.dart';
import 'ui/history_page.dart';
import 'ui/home_page.dart';
import 'ui/widgets/paper_chrome.dart';
import 'ui/widgets/paper_dock.dart';
import 'ui/widgets/paper_icons.dart';
import 'ui/settings_page.dart';

/// 底栏壳：首页 / 账号 / 历史 / 设置。
/// 领奖走 Java Channel，本页只编排 Store 与 HomeController。
class AppShell extends StatefulWidget {
  const AppShell({super.key, this.appearance});

  final LiziAppearance? appearance;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _tabAccounts = 1;
  static const _tabSettings = 3;

  final Store _store = Store();
  final HomeController _home = HomeController(
    snapshot: const HomeSnapshot.loading(),
  );
  final _homeTabKey = GlobalKey();
  final _accountsTabKey = GlobalKey();
  final _historyTabKey = GlobalKey();
  final _settingsTabKey = GlobalKey();

  StreamSubscription<String>? _events;
  int _tab = 0;
  bool _settingsNested = false;
  final List<Account> _claimQueue = [];
  int _inflight = 0;

  bool get _poolBusy => _inflight > 0 || _claimQueue.isNotEmpty;

  /// 当前这条还在 _inflight 里时，看还有没有别的号在领或排队。
  bool get _moreInPool => _inflight > 1 || _claimQueue.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _bindClaimEvents();
    _bootstrap();
  }

  @override
  void dispose() {
    _events?.cancel();
    _home.dispose();
    super.dispose();
  }

  void _goTab(int i) {
    if (_tab == i) return;
    setState(() => _tab = i);
  }

  void _bindClaimEvents() {
    try {
      _events = _store.channel.claimEvents().listen(
        (line) {
          if (!mounted) return;
          _home.appendClaimLog(line);
          _refreshTodayTotals(heatmap: false);
        },
        onError: (_) {},
      );
    } catch (_) {
      // 测试/无引擎时 EventChannel 不可用
    }
  }

  Future<void> _bootstrap() async {
    try {
      await _store.load();
    } catch (e) {
      if (!mounted) return;
      _home.replace(
        HomeSnapshot(
          phase: HomePhase.error,
          errorMessage: '读取存储失败: $e',
        ),
      );
      return;
    }
    if (!mounted) return;

    if (_store.migrated) {
      _home.appendClaimLog('已从旧版配置迁移账号');
    }
    if (_store.legacyAlarmCancelled) {
      _home.appendClaimLog('已取消旧 09:05 闹钟');
    }
    widget.appearance?.apply(_store.themeId);
    for (final a in _store.accounts) {
      final p = _store.todayProgress(a.id);
      _home.liveToday[a.id] = p;
    }

    final acc = _store.current;
    if (acc == null) {
      _home.replace(_emptySnapshot());
      return;
    }

    _applyAccount(
      acc,
      phase: HomePhase.ready,
      busy: acc.jwt.startsWith('eyJ'),
    );

    if (acc.jwt.startsWith('eyJ')) {
      await _queryProgress(acc, auto: true);
    }
  }

  HomeSnapshot _emptySnapshot({HomePhase phase = HomePhase.empty, String? errorMessage}) {
    final t = _store.todayTotals(live: _home.liveToday);
    return HomeSnapshot(
      phase: phase,
      errorMessage: errorMessage,
      heatmapDays: _store.successCountsLastYear(),
      accountCount: _store.accounts.length,
      sessionCount: _store.sessions.length,
      streakDays: _store.successStreakDays(),
      lifetimeClaimed: _store.lifetimeClaimed,
      okSessionCount: _store.okSessionCount,
      successRate: _store.successRate,
      todayDone: t.$1,
      todayLimit: t.$2,
    );
  }

  void _refreshTodayTotals({bool heatmap = true}) {
    final t = _store.todayTotals(live: _home.liveToday);
    _home.replace(
      _home.snapshot.copyWith(
        todayDone: t.$1,
        todayLimit: t.$2,
        lifetimeClaimed: _store.lifetimeClaimed,
        okSessionCount: _store.okSessionCount,
        successRate: _store.successRate,
        accountCount: _store.accounts.length,
        sessionCount: _store.sessions.length,
        streakDays: _store.successStreakDays(),
        heatmapDays: heatmap
            ? _store.successCountsLastYear()
            : _home.snapshot.heatmapDays,
      ),
    );
  }

  void _dropFromPool(Iterable<String> ids) {
    final drop = ids.toSet();
    if (drop.isEmpty) return;
    _claimQueue.removeWhere((a) => drop.contains(a.id));
    for (final id in drop) {
      _home.endClaim(id);
      _home.liveToday.remove(id);
    }
  }

  void _applyAccount(
    Account acc, {
    required HomePhase phase,
    bool busy = false,
    String? errorMessage,
    String? loginError,
    int? completedCount,
    int? dailyLimit,
    DateTime? cooldownUntil,
    String? lastClaimStatus,
  }) {
    if (completedCount != null) {
      _home.setLiveToday(acc.id, completedCount, dailyLimit ?? 3);
    }
    final t = _store.todayTotals(live: _home.liveToday);
    _home.replace(
      HomeSnapshot(
        phase: phase,
        errorMessage: errorMessage,
        loginError: loginError,
        email: acc.email,
        accountLabel: acc.nickname.isNotEmpty
            ? acc.nickname
            : maskEmail(acc.email),
        userId: acc.userId,
        completedCount: completedCount,
        dailyLimit: dailyLimit,
        cooldownUntil: cooldownUntil ?? _home.snapshot.cooldownUntil,
        lastClaimStatus: lastClaimStatus ?? _home.snapshot.lastClaimStatus,
        jwtPrefix: jwtPrefix(acc.jwt),
        busy: busy,
        claimLogs: _home.snapshot.claimLogs,
        heatmapDays: _store.successCountsLastYear(),
        accountCount: _store.accounts.length,
        sessionCount: _store.sessions.length,
        streakDays: _store.successStreakDays(),
        lifetimeClaimed: _store.lifetimeClaimed,
        okSessionCount: _store.okSessionCount,
        successRate: _store.successRate,
        todayDone: t.$1,
        todayLimit: t.$2,
      ),
    );
  }

  Future<void> _onClaim(String email, String password) async {
    Account? acc = _store.current;
    if (acc == null) {
      final e = email.trim();
      if (e.isEmpty || password.isEmpty) {
        _toast('请填写账号和密码');
        return;
      }
      try {
        await _store.upsertByEmail(email: e, password: password);
      } catch (err) {
        _home.replace(
          _home.snapshot.copyWith(
            phase: HomePhase.error,
            errorMessage: '保存账号失败: $err',
          ),
        );
        return;
      }
      acc = _store.current;
      if (acc == null) return;
    } else if (password.isNotEmpty && password != acc.password) {
      await _store.updateCurrent(password: password);
      acc = _store.current ?? acc;
    }

    await _enqueueClaim(acc);
  }

  Future<void> _onQuery(String email, String password) async {
    final cur = _store.current;
    if (cur != null && _home.isClaiming(cur.id)) {
      _toast('这个号正在领取');
      return;
    }
    final acc = _store.current;
    final jwt = acc?.jwt ?? '';
    if (acc == null || !jwt.startsWith('eyJ')) {
      _home.replace(
        _home.snapshot.copyWith(
          loginError: '无有效令牌，请先到账号页添加或领取一次',
          phase: acc == null ? HomePhase.empty : HomePhase.ready,
        ),
      );
      return;
    }
    await _queryProgress(acc, auto: false);
  }

  Future<void> _onClaimAll() async {
    await _claimMany(List<Account>.from(_store.accounts));
  }

  String? _blockReason(Account acc) {
    if (acc.password.isEmpty) return '这个号没有保存密码，先去编辑';
    if (_store.todayFull(acc.id)) return '今日已领满，明天再来';
    return null;
  }

  bool _alreadyInPool(String id) {
    return _home.isClaiming(id) ||
        _home.isQueued(id) ||
        _claimQueue.any((a) => a.id == id);
  }

  Future<void> _claimMany(List<Account> list) async {
    if (list.isEmpty) {
      _toast('暂无账号');
      return;
    }
    final runnable = <Account>[];
    var skipped = 0;
    for (final acc in list) {
      if (_blockReason(acc) != null || _alreadyInPool(acc.id)) {
        skipped++;
      } else {
        runnable.add(acc);
      }
    }
    if (runnable.isEmpty) {
      _toast(skipped == 1 ? (_blockReason(list.first) ?? '没有可领的号') : '这些号今天都领过了');
      return;
    }
    if (skipped > 0) {
      _toast('跳过 $skipped 个已满、在领或不可领的号');
    }
    var queued = 0;
    for (final acc in runnable) {
      final w = Store.clampLanes(_store.claimLanes);
      if (_inflight >= w) {
        _home.enqueue(acc.id);
        _claimQueue.add(acc);
        queued++;
      } else {
        unawaited(_startLane(acc));
      }
    }
    if (queued > 0) {
      _toast('已经有 ${Store.clampLanes(_store.claimLanes)} 条线程在领，其余排队');
    }
    if (mounted) setState(() {});
  }

  Future<void> _enqueueClaim(Account acc) async {
    final block = _blockReason(acc);
    if (block != null) {
      _toast(block);
      return;
    }
    if (_alreadyInPool(acc.id)) {
      _toast('这个号已经在领或排队');
      return;
    }
    final w = Store.clampLanes(_store.claimLanes);
    if (_inflight >= w) {
      _home.enqueue(acc.id);
      _claimQueue.add(acc);
      _toast('已经有 $w 条线程在领，请稍候');
      if (mounted) setState(() {});
      return;
    }
    unawaited(_startLane(acc));
  }

  Future<void> _startLane(Account acc) async {
    _inflight++;
    _home.beginClaim(acc.id);
    if (mounted) setState(() {});
    try {
      await _runClaim(acc);
    } finally {
      _inflight = _inflight > 0 ? _inflight - 1 : 0;
      _home.endClaim(acc.id);
      _pumpQueue();
      if (mounted) {
        setState(() {});
        _refreshTodayTotals();
        if (!_poolBusy && _home.snapshot.busy) {
          _home.replace(_home.snapshot.copyWith(busy: false));
        }
      }
    }
  }

  void _pumpQueue() {
    final w = Store.clampLanes(_store.claimLanes);
    while (_inflight < w && _claimQueue.isNotEmpty) {
      final next = _claimQueue.removeAt(0);
      _home.dequeue(next.id);
      if (_store.accounts.every((a) => a.id != next.id)) {
        continue;
      }
      unawaited(_startLane(next));
    }
  }

  Future<void> _runClaim(Account acc) async {
    if (_store.accounts.every((a) => a.id != acc.id)) return;
    final logAt = _home.snapshot.claimLogs.length;
    final started = DateTime.now();
    final solo = _home.claimingIds.length <= 1;
    if (solo) {
      await _store.setCurrent(acc.id);
    }
    final seed = _store.todayProgress(acc.id);
    _home.setLiveToday(acc.id, seed.$1, seed.$2);
    if (solo) {
      _applyAccount(
        acc,
        phase: HomePhase.ready,
        busy: true,
        loginError: null,
        lastClaimStatus: '领取中…',
      );
    } else {
      _home.replace(_home.snapshot.copyWith(busy: true));
    }
    _home.appendClaimLog('[${acc.id}] 开始领取 ${maskEmail(acc.email)}');
    _toast('开始领取 ${maskEmail(acc.email)}');

    try {
      final r = await _store.channel.loginAndClaim(
        acc.email,
        acc.password,
        jwt: acc.jwt,
        accountId: acc.id,
        bindCfg: solo,
      );
      if (_store.accounts.every((a) => a.id != acc.id)) return;
      final jwt = (r['jwt'] as String?) ?? acc.jwt;
      final userId = '${r['userId'] ?? acc.userId}';
      final status = '${r['finalStatus'] ?? ''}';
      await _store.mergeAccountToken(
        id: acc.id,
        jwt: jwt,
        userId: userId,
      );

      final parsed = parseCountStatus(status);
      final newLogs = _home.snapshot.claimLogs.skip(logAt).where(
            (e) => e.accountId == null || e.accountId == acc.id,
          );
      final codes = parseCodes(newLogs.map((e) => e.message));
      final ok = sessionOk(status, parsed.$1, parsed.$2);
      final fromCount = seed.$1;

      await _store.addSession(
        Session(
          id: '',
          accountId: acc.id,
          startedAt: started,
          endedAt: DateTime.now(),
          ok: ok,
          fromCount: fromCount,
          toCount: parsed.$1,
          dailyLimit: parsed.$2,
          codes: codes,
        ),
      );
      if (parsed.$2 > 0) {
        _home.setLiveToday(acc.id, parsed.$1, parsed.$2);
      }

      if (!mounted) return;
      final latest = _store.accounts.firstWhere(
        (a) => a.id == acc.id,
        orElse: () => acc.copyWith(jwt: jwt, userId: userId),
      );
      final stillBusy = _moreInPool;
      if (_store.current?.id == acc.id) {
        _applyAccount(
          latest,
          phase: HomePhase.ready,
          busy: stillBusy,
          completedCount: parsed.$2 > 0 ? parsed.$1 : null,
          dailyLimit: parsed.$2 > 0 ? parsed.$2 : null,
          lastClaimStatus: status.isEmpty ? '领取结束' : status,
          loginError: null,
        );
      } else {
        _home.replace(_home.snapshot.copyWith(busy: stillBusy));
      }
    } on HelperException catch (e) {
      if (_store.accounts.every((a) => a.id != acc.id)) return;
      if (!mounted) return;
      final stillBusy = _moreInPool;
      if (_store.current?.id == acc.id) {
        if (e.code == 'LOGIN_FAILED' || e.code == 'REFRESH_FAILED') {
          _applyAccount(
            acc,
            phase: HomePhase.ready,
            busy: stillBusy,
            loginError: e.message,
            lastClaimStatus: '登录失败',
          );
        } else {
          _applyAccount(
            acc,
            phase: HomePhase.error,
            busy: stillBusy,
            errorMessage: e.message,
            lastClaimStatus: e.message,
          );
        }
      } else {
        _home.replace(_home.snapshot.copyWith(busy: stillBusy));
      }
      await _store.addSession(
        Session(
          id: '',
          accountId: acc.id,
          startedAt: started,
          endedAt: DateTime.now(),
          ok: false,
          codes: parseCodes(
            _home.snapshot.claimLogs
                .skip(logAt)
                .where((e) => e.accountId == null || e.accountId == acc.id)
                .map((e) => e.message),
          ),
        ),
      );
    } catch (e) {
      if (_store.accounts.every((a) => a.id != acc.id)) return;
      if (!mounted) return;
      final stillBusy = _moreInPool;
      if (_store.current?.id == acc.id) {
        _applyAccount(
          acc,
          phase: HomePhase.error,
          busy: stillBusy,
          errorMessage: '$e',
        );
      } else {
        _home.replace(_home.snapshot.copyWith(busy: stillBusy));
      }
      await _store.addSession(
        Session(
          id: '',
          accountId: acc.id,
          startedAt: started,
          endedAt: DateTime.now(),
          ok: false,
          codes: parseCodes(
            _home.snapshot.claimLogs
                .skip(logAt)
                .where((e) => e.accountId == null || e.accountId == acc.id)
                .map((e) => e.message),
          ),
        ),
      );
    }
  }

  Future<void> _queryProgress(Account acc, {required bool auto}) async {
    final jwt = acc.jwt;
    if (!jwt.startsWith('eyJ')) return;
    final showOnHome = _store.current?.id == acc.id;
    if (showOnHome) {
      _home.replace(
        _home.snapshot.copyWith(
          busy: true,
          phase: HomePhase.ready,
          loginError: null,
        ),
      );
    }
    try {
      final r = await _store.channel.queryProgress(
        jwt,
        email: acc.email,
        pwd: acc.password,
        accountId: acc.id,
        bindCfg: _home.claimingIds.isEmpty,
      );
      if (!mounted) return;
      _applyQueryResult(r, acc);
    } on HelperException catch (e) {
      if (!mounted || !showOnHome) return;
      if (e.code == 'LOGIN_FAILED' || e.code == 'REFRESH_FAILED') {
        _home.replace(
          _home.snapshot.copyWith(
            busy: _poolBusy,
            loginError: e.message,
            phase: HomePhase.ready,
          ),
        );
        return;
      }
      if (_isCooldownError(e)) {
        _home.replace(
          _home.snapshot.copyWith(
            busy: _poolBusy,
            phase: HomePhase.ready,
            lastClaimStatus: '冷却中（4006）',
          ),
        );
        return;
      }
      _home.replace(
        _home.snapshot.copyWith(
          busy: _poolBusy,
          phase: HomePhase.ready,
          lastClaimStatus: e.message,
        ),
      );
    } catch (e) {
      if (!mounted || !showOnHome) return;
      _home.replace(
        _home.snapshot.copyWith(
          busy: _poolBusy,
          phase: HomePhase.ready,
          lastClaimStatus: '$e',
        ),
      );
    }
  }

  void _applyQueryResult(Map<String, Object?> r, Account queried) {
    final stillThere = _store.accounts.any((a) => a.id == queried.id);
    if (!stillThere) return;
    final code = toInt(r['code']);
    final completed = toInt(r['completedCount']);
    final limit = toInt(r['dailyLimit']);
    final until = cooldownFrom(r['cooldownUntil']);
    final newJwt = r['jwt'] as String?;
    if (newJwt != null && newJwt.startsWith('eyJ')) {
      unawaited(_store.mergeAccountToken(id: queried.id, jwt: newJwt));
    }

    if (completed != null) {
      _home.setLiveToday(queried.id, completed, limit ?? 3);
    }
    _refreshTodayTotals();
    final showOnHome = _store.current?.id == queried.id;
    if (!showOnHome) {
      _home.replace(_home.snapshot.copyWith(busy: _poolBusy));
      return;
    }
    final acc = _store.accounts.firstWhere(
      (a) => a.id == queried.id,
      orElse: () => queried,
    );
    if (code == 4006) {
      _home.replace(
        _home.snapshot.copyWith(
          busy: _poolBusy,
          phase: HomePhase.ready,
          completedCount: completed,
          dailyLimit: limit,
          cooldownUntil: until,
          lastClaimStatus: '冷却中（4006）',
          jwtPrefix: jwtPrefix(newJwt ?? acc.jwt),
        ),
      );
      return;
    }

    final t = _store.todayTotals(live: _home.liveToday);
    _home.replace(
      _home.snapshot.copyWith(
        busy: _poolBusy,
        phase: HomePhase.ready,
        errorMessage: null,
        loginError: null,
        completedCount: completed,
        dailyLimit: limit,
        cooldownUntil: until,
        lastClaimStatus: (completed != null && limit != null)
            ? '$completed/$limit'
            : _home.snapshot.lastClaimStatus,
        jwtPrefix: jwtPrefix(newJwt ?? acc.jwt),
        email: acc.email,
        userId: acc.userId,
        accountLabel: acc.nickname.isNotEmpty ? acc.nickname : maskEmail(acc.email),
        todayDone: t.$1,
        todayLimit: t.$2,
        lifetimeClaimed: _store.lifetimeClaimed,
        okSessionCount: _store.okSessionCount,
        successRate: _store.successRate,
        accountCount: _store.accounts.length,
      ),
    );
  }

  Future<void> _onCopyJwt() async {
    final jwt = _store.current?.jwt ?? '';
    final text = jwt.isNotEmpty ? jwt : (_home.snapshot.jwtPrefix ?? '');
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
  }

  void _toast(String msg) {
    if (!mounted) return;
    showPaperToast(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    final hideDock = _tab == _tabSettings && _settingsNested;
    return Scaffold(
      extendBody: true,
      body: Stack(
        children: [
          IndexedStack(
            index: _tab,
            sizing: StackFit.expand,
            children: [
              TickerMode(
                enabled: _tab == 0 || _poolBusy,
                child: HomePage(
                key: _homeTabKey,
                controller: _home,
                onClaim: _onClaim,
                onQuery: _onQuery,
                onCopyJwt: _onCopyJwt,
                onAccountTap: () => _goTab(_tabAccounts),
                onClaimAll: _onClaimAll,
                onThemeChanged: (id) {
                  unawaited(_store.setThemeId(id));
                  widget.appearance?.apply(id);
                },
              ),
              ),
              TickerMode(
                enabled: _tab == 1 || _poolBusy,
                child: AccountsPage(
                key: _accountsTabKey,
                store: _store,
                controller: _home,
                claiming: _poolBusy,
                onRemoved: _dropFromPool,
                onClaimMany: (list) {
                  unawaited(_claimMany(list));
                },
                onCurrentChanged: (acc) {
                  if (acc.id.isEmpty) {
                    _home.replace(_emptySnapshot());
                    return;
                  }
                  _applyAccount(
                    acc,
                    phase: HomePhase.ready,
                    busy: _poolBusy,
                  );
                  if (acc.jwt.startsWith('eyJ') && !_home.isClaiming(acc.id)) {
                    unawaited(_queryProgress(acc, auto: false));
                  }
                },
                onClaimAccount: (acc) {
                  unawaited(_enqueueClaim(acc));
                },
              ),
              ),
              TickerMode(
                enabled: _tab == 2,
                child: HistoryPage(
                key: _historyTabKey,
                store: _store,
                controller: _home,
              ),
              ),
              TickerMode(
                enabled: _tab == 3,
                child: SettingsPage(
                key: _settingsTabKey,
                store: _store,
                channel: _store.channel,
                onNestingChanged: (nested) {
                  if (!mounted) return;
                  if (_settingsNested == nested) return;
                  setState(() => _settingsNested = nested);
                },
              ),
              ),
            ],
          ),
          if (!hideDock)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: PaperDock(
                selectedIndex: _tab,
                onSelected: _goTab,
                items: const [
                  PaperDockItem(glyph: PaperGlyph.home, label: '首页'),
                  PaperDockItem(glyph: PaperGlyph.account, label: '账号'),
                  PaperDockItem(glyph: PaperGlyph.history, label: '历史'),
                  PaperDockItem(glyph: PaperGlyph.settings, label: '设置'),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

int? toInt(Object? v) => (v as num?)?.toInt();

DateTime? cooldownFrom(Object? v) {
  final seconds = (v as num?)?.toInt();
  if (seconds == null || seconds <= 0) return null;
  return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
}

String? jwtPrefix(String jwt) {
  if (jwt.isEmpty) return null;
  const n = 16;
  return jwt.length <= n ? jwt : jwt.substring(0, n);
}

bool _isCooldownError(HelperException e) {
  return e.message.contains('4006') || e.code.contains('4006');
}

/// 从 `3/3` 这类摘要解析 (toCount, dailyLimit)
(int, int) parseCountStatus(String status) {
  final m = RegExp(r'(\d+)\s*/\s*(\d+)').firstMatch(status);
  if (m == null) return (0, 0);
  return (int.parse(m.group(1)!), int.parse(m.group(2)!));
}

bool sessionOk(String status, int toCount, int dailyLimit) {
  if (status.contains('已完成')) return true;
  if (dailyLimit > 0 && toCount >= dailyLimit) return true;
  return false;
}

List<int> parseCodes(Iterable<String> lines) {
  final re = RegExp(r'\b(200|201|400|401|4006)\b');
  final out = <int>[];
  for (final line in lines) {
    for (final m in re.allMatches(line)) {
      out.add(int.parse(m.group(1)!));
    }
  }
  return out;
}
