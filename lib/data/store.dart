/// 本地 JSON 权威存储：账号列表 / 当前账号 / 定时 / 领取会话。
///
/// 文件：getApplicationSupportDirectory()/lizi_store.json，不入 git。
/// 首次 load() 时若读到旧版 Java cfg 的 account 键，迁移为一条账号并取消旧 09:05 闹钟。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models.dart';
import '../native/helper_channel.dart';

class Store {
  static const String fileName = 'lizi_store.json';
  static const int version = 1;
  static const int maxSessions = 2000;

  /// 历史遗留演示账号 ID（v1.1.0 及更早版本自动灌入；与 Android 端 RewardService 保持同步）。
  static const Set<String> _legacyDemoAccountIds = {
    'acc-demo-maple',
    'acc-demo-chest',
  };

  /// 历史遗留演示账号邮箱（小写比对；与 Android 端 RewardService 保持同步）。
  static const Set<String> _legacyDemoEmails = {
    'maple@lizi.demo',
    'chestnut@lizi.demo',
  };

  /// 历史遗留演示会话 ID 前缀。
  static const String _legacyDemoSessionPrefix = 'ses-demo-';

  /// 判断是否为历史遗留演示账号（按固定 ID 或保留伪域名邮箱匹配）。
  static bool isLegacyDemoAccount(Account account) {
    if (_legacyDemoAccountIds.contains(account.id)) return true;
    return _legacyDemoEmails.contains(account.email.trim().toLowerCase());
  }

  /// 判断是否为历史遗留演示会话（含演示前缀会话及归属演示账号的误领/失败记录）。
  static bool isLegacyDemoSession(
    Session session,
    Set<String> demoAccountIds,
  ) {
    if (session.id.startsWith(_legacyDemoSessionPrefix)) return true;
    return demoAccountIds.contains(session.accountId);
  }

  final HelperChannel channel;
  List<Account> accounts;
  List<Session> sessions;
  String? currentAccountId;
  ScheduleConfig schedule;
  /// 外观主题：12 套预设（含纯白/纯黑）+ custom。
  String themeId;
  /// 图片取色得到的自定义莫奈主色（ARGB）。
  int? customSeed;
  /// 明暗外观模式：system / light / dark。
  String themeMode;
  /// 字体风格：system / wenkai / round / fangsong / marker / serif / custom。
  String fontId;
  /// 用户导入的本地自定义字体路径。
  String customFontPath;
  /// 用户导入的本地自定义字体展示名。
  String customFontName;
  /// 首页背景模式：defaultArt / customImage / archiveOnly。
  String coverMode;
  /// 用户自选顶部背景在应用私有目录中的本地路径。
  String customCoverPath;
  /// 首页顶部背景不透明度（0.20 – 1.0，默认 0.75，用户可自由调节）。
  double coverOpacity;
  /// 低性能模式：关闭毛玻璃模糊与复杂图标弹簧动效。
  bool lowPerformance;
  /// 细腻触觉反馈开关。
  bool hapticsEnabled;
  String webdavUrl;
  String webdavUser;
  String webdavPassword;
  bool webdavAllowHttp;
  /// 同时领取条数，1–[maxLanes]，默认 1。
  int claimLanes;
  bool migrated = false;
  bool legacyAlarmCancelled = false;

  Store({HelperChannel? channel, this._file})
      : channel = channel ?? HelperChannel(),
        accounts = [],
        sessions = [],
        schedule = const ScheduleConfig(),
        themeId = 'mist',
        customSeed = null,
        themeMode = 'system',
        fontId = 'system',
        customFontPath = '',
        customFontName = '',
        coverMode = 'defaultArt',
        customCoverPath = '',
        coverOpacity = 0.75,
        lowPerformance = false,
        hapticsEnabled = true,
        webdavUrl = '',
        webdavUser = '',
        webdavPassword = '',
        webdavAllowHttp = false,
        claimLanes = 1;

  Account? get current {
    if (accounts.isEmpty) return null;
    for (final a in accounts) {
      if (a.id == currentAccountId) return a;
    }
    return accounts.first;
  }

  File? _file;
  Future<void> _saveChain = Future<void>.value();
  int _sessionGen = 0;
  int _heatGen = -1;
  DateTime? _heatNow;
  List<({DateTime day, int count})>? _heatYear;
  int _lifeGen = -1;
  int? _lifeClaimed;
  int _okGen = -1;
  int? _okCount;
  int _accStatsGen = -1;
  int _accStatsLen = -1;
  String _accStatsLastId = '';
  String _accStatsDay = '';
  Map<String, _AccountStat>? _accStats;

  /// 当应用从后台切回前台时，重读磁盘（同步后台定时领取 FGS 写入的新会话与令牌）。
  Future<bool> reloadFromDisk() async {
    await _saveChain.catchError((_) {});
    final f = await _storeFile();
    if (!await f.exists()) return false;
    try {
      final raw = jsonDecode(await f.readAsString());
      if (raw is Map) {
        _applyMap(raw.cast<String, Object?>());
        _purgeLegacyDemoData();
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<File> _storeFile() async {
    if (_file != null) return _file!;
    final dir = await getApplicationSupportDirectory();
    _file = File('${dir.path}${Platform.pathSeparator}$fileName');
    return _file!;
  }

  Future<void> load() async {
    final f = await _storeFile();
    if (await f.exists()) {
      try {
        final raw = jsonDecode(await f.readAsString());
        if (raw is Map) {
          final map = raw.cast<String, Object?>();
          final hadPreviewKey = map.containsKey('preview');
          _applyMap(map);
          final purged = _purgeLegacyDemoData();
          if (purged || hadPreviewKey) {
            await save();
          }
          return;
        }
      } catch (_) {
        // 损坏文件：当作空库重建
      }
    }
    _resetState();
    await _migrateLegacyCfg();
    _purgeLegacyDemoData();
    await save();
  }

  void _resetState() {
    accounts = [];
    sessions = [];
    currentAccountId = null;
    schedule = const ScheduleConfig();
    themeId = 'mist';
    customSeed = null;
    themeMode = 'system';
    fontId = 'system';
    customFontPath = '';
    customFontName = '';
    coverMode = 'defaultArt';
    customCoverPath = '';
    coverOpacity = 0.75;
    lowPerformance = false;
    hapticsEnabled = true;
    webdavUrl = '';
    webdavUser = '';
    webdavPassword = '';
    webdavAllowHttp = false;
    claimLanes = 1;
    migrated = false;
    legacyAlarmCancelled = false;
    bumpSessionStats();
  }

  /// 静默剔除历史遗留演示账号与演示会话，并修正失效的当前账号指针。
  /// 返回值表示内存状态是否发生变更（供启动加载时决定是否回写磁盘）。
  bool _purgeLegacyDemoData() {
    final demoIds = <String>{..._legacyDemoAccountIds};
    for (final a in accounts) {
      if (isLegacyDemoAccount(a) && a.id.isNotEmpty) {
        demoIds.add(a.id);
      }
    }
    final prevAccounts = accounts.length;
    final prevSessions = sessions.length;
    final prevCurrent = currentAccountId;

    accounts.removeWhere(isLegacyDemoAccount);
    sessions.removeWhere((s) => isLegacyDemoSession(s, demoIds));

    if (currentAccountId != null &&
        accounts.every((a) => a.id != currentAccountId)) {
      currentAccountId = accounts.isEmpty ? null : accounts.first.id;
    } else if (currentAccountId == null && accounts.isNotEmpty) {
      currentAccountId = accounts.first.id;
    }

    final changed = accounts.length != prevAccounts ||
        sessions.length != prevSessions ||
        currentAccountId != prevCurrent;
    if (changed) {
      bumpSessionStats();
    }
    return changed;
  }

  void _applyMap(Map<String, Object?> j) {
    final list = j['accounts'];
    accounts = [
      if (list is List)
        for (final a in list)
          if (a is Map) Account.fromJson(a.cast<String, Object?>()),
    ];
    final sess = j['sessions'];
    sessions = [
      if (sess is List)
        for (final s in sess)
          if (s is Map) Session.fromJson(s.cast<String, Object?>()),
    ];
    final cur = j['currentAccountId'];
    currentAccountId = cur is String && cur.isNotEmpty ? cur : null;
    if (currentAccountId == null && accounts.isNotEmpty) {
      currentAccountId = accounts.first.id;
    }
    schedule = ScheduleConfig.fromJson(
      (j['schedule'] as Map?)?.cast<String, Object?>(),
    );
    themeId = normalizeThemeId(j['themeId'] as String?);
    final rawSeed = j['customSeed'];
    customSeed = rawSeed is int ? rawSeed : null;
    themeMode = normalizeThemeMode(j['themeMode'] as String?);
    fontId = normalizeFontId(j['fontId'] as String?);
    customFontPath = (j['customFontPath'] as String?) ?? '';
    customFontName = (j['customFontName'] as String?) ?? '';
    coverMode = normalizeCoverMode(j['coverMode'] as String?);
    customCoverPath = (j['customCoverPath'] as String?) ?? '';
    coverOpacity = clampCoverOpacity(j['coverOpacity'] ?? j['coverClarity']);
    lowPerformance = j['lowPerformance'] == true;
    hapticsEnabled = j['hapticsEnabled'] != false;
    webdavUrl = (j['webdavUrl'] as String?) ?? '';
    webdavUser = (j['webdavUser'] as String?) ?? '';
    webdavPassword = (j['webdavPassword'] as String?) ?? '';
    webdavAllowHttp = j['webdavAllowHttp'] == true;
    claimLanes = clampLanes(j['claimLanes']);
    bumpSessionStats();
  }

  /// 会话列表改过之后调用，热力图 / 累计次数下次重算。
  void bumpSessionStats() {
    _sessionGen++;
  }

  /// 测试用：预热缓存。
  void touchSessionStats() {
    bumpSessionStats();
  }

  static const int maxLanes = 20;

  static int clampLanes(Object? raw) {
    final n = raw is int
        ? raw
        : raw is num
            ? raw.toInt()
            : 1;
    if (n < 1) return 1;
    if (n > maxLanes) return maxLanes;
    return n;
  }

  static String lanesLabel(int w) {
    final n = clampLanes(w);
    return '$n 线程';
  }

  String get scheduleHubLabel {
    if (!schedule.enabled) return '已关闭';
    if (schedule.mode == 'interval') {
      return '已开启 · 每隔 ${schedule.intervalMinutes} 分钟';
    }
    final h = schedule.hour.toString().padLeft(2, '0');
    final m = schedule.minute.toString().padLeft(2, '0');
    return '已开启 · $h:$m';
  }

  String get backupHubLabel {
    final n = accounts.length;
    final accountsPart = n == 0 ? '暂无账号' : '$n 个账号';
    if (webdavUrl.trim().isEmpty) return accountsPart;
    return '$accountsPart · WebDAV';
  }

  Future<void> setClaimLanes(int w) async {
    claimLanes = clampLanes(w);
    await save();
  }

  static const themeIds = [
    'mist',
    'sea',
    'iris',
    'rouge',
    'wheat',
    'graphite',
    'sakura',
    'sky',
    'jade',
    'amber_tea',
    'pure_white',
    'pure_black',
    'custom',
  ];

  static const coverModes = ['defaultArt', 'customImage', 'archiveOnly'];
  static const themeModes = ['system', 'light', 'dark'];
  static const fontIds = [
    'system',
    'wenkai',
    'round',
    'fangsong',
    'marker',
    'serif',
    'custom',
  ];

  static String normalizeFontId(String? raw) {
    final id = (raw ?? '').trim();
    return fontIds.contains(id) ? id : 'system';
  }

  static String normalizeThemeId(String? raw) {
    final id = (raw ?? '').trim();
    switch (id) {
      case 'paper':
      case 'forest':
      case 'mist':
        return 'mist';
      case 'sea':
        return 'sea';
      case 'iris':
        return 'iris';
      case 'rose':
      case 'rouge':
        return 'rouge';
      case 'amber':
      case 'wheat':
        return 'wheat';
      case 'zinc':
      case 'graphite':
        return 'graphite';
      case 'sakura':
        return 'sakura';
      case 'sky':
        return 'sky';
      case 'jade':
        return 'jade';
      case 'amber_tea':
        return 'amber_tea';
      case 'white':
      case 'pure_white':
        return 'pure_white';
      case 'black':
      case 'pure_black':
        return 'pure_black';
      case 'custom':
        return 'custom';
      default:
        return 'mist';
    }
  }

  static String normalizeCoverMode(String? raw) {
    final m = (raw ?? '').trim();
    return coverModes.contains(m) ? m : 'defaultArt';
  }

  static double clampCoverOpacity(Object? raw) {
    final v = raw is num ? raw.toDouble() : 0.75;
    return v.clamp(0.20, 1.0);
  }

  static String normalizeThemeMode(String? raw) {
    final m = (raw ?? '').trim();
    return themeModes.contains(m) ? m : 'system';
  }

  String get appearanceHubLabel {
    final name = switch (themeId) {
      'mist' => '雾松',
      'sea' => '浅海',
      'iris' => '鸢尾',
      'rouge' => '胭脂',
      'wheat' => '麦穗',
      'graphite' => '石墨',
      'sakura' => '樱吹',
      'sky' => '晴岚',
      'jade' => '翠竹',
      'amber_tea' => '琥珀',
      'pure_white' => '纯白',
      'pure_black' => '纯黑',
      'custom' => '图片取色',
      _ => '雾松',
    };
    final fontTag = switch (fontId) {
      'wenkai' => '霞鹜文楷',
      'round' => '寒蝉圆体',
      'fangsong' => '朱雀仿宋',
      'marker' => '霞鹜漫黑',
      'serif' => '系统衬线',
      'custom' => customFontName.trim().isNotEmpty
          ? customFontName.trim()
          : '本地字体',
      _ => null,
    };
    if (fontTag != null) return '$name · $fontTag';
    final modeTag = switch (themeMode) {
      'light' => '浅色',
      'dark' => '深色',
      _ => lowPerformance ? '轻量模式' : '莫奈玻璃',
    };
    return '$name · $modeTag';
  }

  Future<void> setThemeId(String id) async {
    themeId = normalizeThemeId(id);
    await save();
  }

  Future<void> setAppearance({
    String? themeId,
    int? customSeed,
    bool clearCustomSeed = false,
    String? themeMode,
    String? fontId,
    String? customFontPath,
    String? customFontName,
    String? coverMode,
    String? customCoverPath,
    double? coverOpacity,
    bool? lowPerformance,
    bool? hapticsEnabled,
  }) async {
    if (themeId != null) this.themeId = normalizeThemeId(themeId);
    if (clearCustomSeed) {
      this.customSeed = null;
    } else if (customSeed != null) {
      this.customSeed = customSeed;
    }
    if (themeMode != null) this.themeMode = normalizeThemeMode(themeMode);
    if (fontId != null) this.fontId = normalizeFontId(fontId);
    if (customFontPath != null) this.customFontPath = customFontPath;
    if (customFontName != null) this.customFontName = customFontName;
    if (coverMode != null) this.coverMode = normalizeCoverMode(coverMode);
    if (customCoverPath != null) this.customCoverPath = customCoverPath;
    if (coverOpacity != null) {
      this.coverOpacity = clampCoverOpacity(coverOpacity);
    }
    if (lowPerformance != null) this.lowPerformance = lowPerformance;
    if (hapticsEnabled != null) this.hapticsEnabled = hapticsEnabled;
    await save();
  }

  Future<void> setWebDav({
    String? url,
    String? user,
    String? password,
    bool? allowHttp,
  }) async {
    if (url != null) webdavUrl = url.trim();
    if (user != null) webdavUser = user.trim();
    if (password != null) webdavPassword = password;
    if (allowHttp != null) webdavAllowHttp = allowHttp;
    await save();
  }

  Future<void> _migrateLegacyCfg() async {
    try {
      final cfg = await channel.readLegacyCfg();
      final email = (cfg['account'] ?? '') as String;
      if (email.isEmpty) return;
      final jwt = (cfg['jwt'] ?? '') as String;
      final pwd = (cfg['password'] ?? '') as String;
      final acc = Account(
        id: _newId('acc'),
        email: email,
        password: pwd,
        jwt: jwt,
        userId: '',
        nickname: email,
      );
      if (isLegacyDemoAccount(acc)) return;
      accounts.add(acc);
      currentAccountId = accounts.first.id;
      migrated = true;
      legacyAlarmCancelled = await channel.cancelLegacyAlarm();
    } on HelperException {
      // 非 Android / channel 未就绪：跳过迁移
    } catch (_) {
      // 非 Android / 测试环境无原生通道时跳过迁移
    }
  }

  Future<void> save() {
    // 吞掉前序写入失败，防止单次 I/O 异常永久毒化整条持久化链
    _saveChain = _saveChain.catchError((_) {}).then((_) => _writeAtomic());
    return _saveChain;
  }

  void _trimSessions() {
    if (sessions.length <= maxSessions) return;
    sessions.sort((a, b) => a.startedAt.compareTo(b.startedAt));
    sessions = sessions.sublist(sessions.length - maxSessions);
  }

  Future<void> _writeAtomic() async {
    final f = await _storeFile();
    final tmp = File('${f.path}.tmp');
    // 落盘使用紧凑 JSON（较缩进格式减少约 35% 临时大字符串分配与磁盘占用），exportJson 仍保留缩进供备份查看
    await tmp.writeAsString(
      jsonEncode(toJson()),
      encoding: utf8,
    );
    if (await f.exists()) {
      try {
        await f.delete();
      } catch (_) {}
    }
    await tmp.rename(f.path);
  }

  Map<String, Object?> toJson() => {
        'version': version,
        'currentAccountId': currentAccountId ?? '',
        'schedule': schedule.toJson(),
        'themeId': themeId,
        'customSeed': customSeed,
        'themeMode': themeMode,
        'fontId': fontId,
        'customFontPath': customFontPath,
        'customFontName': customFontName,
        'coverMode': coverMode,
        'customCoverPath': customCoverPath,
        'coverOpacity': coverOpacity,
        'lowPerformance': lowPerformance,
        'hapticsEnabled': hapticsEnabled,
        'webdavUrl': webdavUrl,
        'webdavUser': webdavUser,
        'webdavPassword': webdavPassword,
        'webdavAllowHttp': webdavAllowHttp,
        'claimLanes': claimLanes,
        'accounts': [for (final a in accounts) a.toJson()],
        'sessions': [for (final s in sessions) s.toJson()],
      };

  String exportJson() =>
      const JsonEncoder.withIndent('  ').convert(toJson());

  /// 同 email 覆盖密码/jwt/userId；session 按 id 去重追加。
  Future<void> importJson(String raw) async {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('JSON 根必须是对象');
    }
    final incoming = decoded.cast<String, Object?>();
    final incomingDemoIds = <String>{..._legacyDemoAccountIds};
    final list = incoming['accounts'];
    if (list is List) {
      for (final item in list) {
        if (item is! Map) continue;
        final a = Account.fromJson(item.cast<String, Object?>());
        if (isLegacyDemoAccount(a)) {
          if (a.id.isNotEmpty) incomingDemoIds.add(a.id);
          continue;
        }
        if (a.email.trim().isEmpty) continue;
        final idx = accounts.indexWhere(
          (x) => x.email.toLowerCase() == a.email.toLowerCase(),
        );
        if (idx >= 0) {
          final old = accounts[idx];
          accounts[idx] = old.copyWith(
            password: a.password,
            jwt: a.jwt,
            userId: a.userId,
            nickname: a.nickname.isEmpty ? old.nickname : a.nickname,
            group: a.group,
          );
        } else {
          accounts.add(a.id.isEmpty ? a.copyWith() : a);
          if (a.id.isEmpty) {
            accounts[accounts.length - 1] = Account(
              id: _newId('acc'),
              email: a.email,
              password: a.password,
              jwt: a.jwt,
              userId: a.userId,
              nickname: a.nickname,
              group: a.group,
            );
          }
        }
      }
    }
    final sess = incoming['sessions'];
    if (sess is List) {
      final existing = {for (final s in sessions) s.id};
      for (final item in sess) {
        if (item is! Map) continue;
        final s = Session.fromJson(item.cast<String, Object?>());
        if (isLegacyDemoSession(s, incomingDemoIds)) continue;
        if (s.id.isEmpty || existing.contains(s.id)) continue;
        sessions.add(s);
        existing.add(s.id);
      }
    }
    final sch = incoming['schedule'];
    if (sch is Map) {
      schedule = ScheduleConfig.fromJson(sch.cast<String, Object?>());
    }
    if (incoming['themeId'] is String) {
      themeId = normalizeThemeId(incoming['themeId'] as String);
    }
    if (incoming['themeMode'] is String) {
      themeMode = normalizeThemeMode(incoming['themeMode'] as String);
    }
    if (incoming['webdavUrl'] is String) {
      webdavUrl = incoming['webdavUrl'] as String;
    }
    if (incoming['webdavUser'] is String) {
      webdavUser = incoming['webdavUser'] as String;
    }
    if (incoming['webdavPassword'] is String) {
      webdavPassword = incoming['webdavPassword'] as String;
    }
    if (incoming.containsKey('webdavAllowHttp')) {
      webdavAllowHttp = incoming['webdavAllowHttp'] == true;
    }
    if (incoming.containsKey('claimLanes')) {
      claimLanes = clampLanes(incoming['claimLanes']);
    }
    _purgeLegacyDemoData();
    _trimSessions();
    if (currentAccountId == null ||
        accounts.every((a) => a.id != currentAccountId)) {
      currentAccountId = accounts.isEmpty ? null : accounts.first.id;
    }
    bumpSessionStats();
    await save();
  }

  Future<void> upsertByEmail({
    required String email,
    required String password,
    String? jwt,
    String? userId,
    String? nickname,
  }) async {
    final trimmed = email.trim();
    final idx = accounts.indexWhere(
      (a) => a.email.toLowerCase() == trimmed.toLowerCase(),
    );
    if (idx >= 0) {
      final old = accounts[idx];
      accounts[idx] = old.copyWith(
        password: password,
        jwt: jwt,
        userId: userId,
        nickname: nickname,
      );
      currentAccountId = old.id;
    } else {
      final acc = Account(
        id: _newId('acc'),
        email: trimmed,
        password: password,
        jwt: jwt ?? '',
        userId: userId ?? '',
        nickname: nickname ?? trimmed,
      );
      accounts.add(acc);
      currentAccountId = acc.id;
    }
    await save();
  }

  Future<Account> addAccount({
    required String email,
    required String password,
    String nickname = '',
    String group = '',
  }) async {
    final trimmed = email.trim();
    final existing = accounts.indexWhere(
      (a) => a.email.toLowerCase() == trimmed.toLowerCase(),
    );
    if (existing >= 0) {
      throw StateError('该邮箱已存在');
    }
    final acc = Account(
      id: _newId('acc'),
      email: trimmed,
      password: password,
      nickname: nickname.isEmpty ? trimmed : nickname,
      group: group.trim(),
    );
    accounts.add(acc);
    currentAccountId ??= acc.id;
    await save();
    return acc;
  }

  Future<void> updateAccount(Account next) async {
    final idx = accounts.indexWhere((a) => a.id == next.id);
    if (idx < 0) return;
    accounts[idx] = next;
    await save();
  }

  /// 只改令牌/用户 id，不覆盖领取期间改过的密码、昵称、分组。
  Future<void> mergeAccountToken({
    required String id,
    String? jwt,
    String? userId,
  }) async {
    final idx = accounts.indexWhere((a) => a.id == id);
    if (idx < 0) return;
    final old = accounts[idx];
    accounts[idx] = old.copyWith(
      jwt: jwt,
      userId: userId,
    );
    await save();
  }

  Future<void> deleteAccount(String id) async {
    await deleteAccounts([id]);
  }

  Future<void> deleteAccounts(Iterable<String> ids) async {
    final drop = ids.toSet();
    if (drop.isEmpty) return;
    accounts.removeWhere((a) => drop.contains(a.id));
    if (currentAccountId != null && drop.contains(currentAccountId)) {
      currentAccountId = accounts.isEmpty ? null : accounts.first.id;
    }
    await save();
  }

  Future<void> setAccountsGroup(Iterable<String> ids, String group) async {
    final want = ids.toSet();
    if (want.isEmpty) return;
    final label = group.trim();
    var changed = false;
    for (var i = 0; i < accounts.length; i++) {
      final a = accounts[i];
      if (!want.contains(a.id)) continue;
      if (a.group == label) continue;
      accounts[i] = a.copyWith(group: label);
      changed = true;
    }
    if (changed) await save();
  }

  Map<String, _AccountStat> _indexForDay(String dayKey) {
    final curLen = sessions.length;
    final curLast = curLen == 0 ? '' : sessions.last.id;
    if (_accStats != null &&
        _accStatsGen == _sessionGen &&
        _accStatsLen == curLen &&
        _accStatsLastId == curLast &&
        _accStatsDay == dayKey) {
      return _accStats!;
    }
    final perAccTotal = <String, int>{};
    final perAccOk = <String, int>{};
    final perAccDayPeak = <String, Map<String, int>>{};
    final perAccTodayLatest = <String, Session>{};

    for (final s in sessions) {
      final id = s.accountId;
      perAccTotal[id] = (perAccTotal[id] ?? 0) + 1;
      if (!s.ok) continue;
      perAccOk[id] = (perAccOk[id] ?? 0) + 1;
      final dk = _dayKey(s.startedAt.toLocal());
      final dayMap = perAccDayPeak.putIfAbsent(id, () => <String, int>{});
      final prev = dayMap[dk] ?? 0;
      if (s.toCount > prev) {
        dayMap[dk] = s.toCount;
      } else {
        dayMap.putIfAbsent(dk, () => 0);
      }
      if (dk == dayKey) {
        final cur = perAccTodayLatest[id];
        if (cur == null || s.startedAt.isAfter(cur.startedAt)) {
          perAccTodayLatest[id] = s;
        }
      }
    }

    final out = <String, _AccountStat>{};
    for (final id in perAccTotal.keys) {
      var claimed = 0;
      final dayMap = perAccDayPeak[id];
      if (dayMap != null) {
        for (final v in dayMap.values) {
          claimed += v > 0 ? v : 1;
        }
      }
      out[id] = _AccountStat(
        totalSessions: perAccTotal[id] ?? 0,
        okSessions: perAccOk[id] ?? 0,
        claimedTotal: claimed,
        todayLatestOk: perAccTodayLatest[id],
      );
    }
    _accStats = out;
    _accStatsGen = _sessionGen;
    _accStatsLen = curLen;
    _accStatsLastId = curLast;
    _accStatsDay = dayKey;
    return out;
  }

  /// 该号今天最近一次成功会话是否已刷满。没有今日成功会话则否。
  bool todayFull(String accountId, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final key = _dayKey(DateTime(today.year, today.month, today.day));
    final latest = _indexForDay(key)[accountId]?.todayLatestOk;
    if (latest == null) return false;
    return latest.dailyLimit > 0 && latest.toCount >= latest.dailyLimit;
  }

  /// 该号今天最近一次成功会话的已领/上限。没有则 (0, 3)。
  (int, int) todayProgress(String accountId, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final key = _dayKey(DateTime(today.year, today.month, today.day));
    final latest = _indexForDay(key)[accountId]?.todayLatestOk;
    if (latest == null) return (0, 3);
    final y = latest.dailyLimit > 0 ? latest.dailyLimit : 3;
    return (latest.toCount.clamp(0, y), y);
  }

  int claimedCountFor(String accountId) {
    final today = DateTime.now();
    final key = _dayKey(DateTime(today.year, today.month, today.day));
    return _indexForDay(key)[accountId]?.claimedTotal ?? 0;
  }

  /// 当天该号领到的次数。toCount 是服务端当日累计，同号多次会话只取最大累计，
  /// 避免 fromCount=0 时把 1/3 + 2/3 + 3/3 加成 6。
  static int claimedOnDay(Iterable<Session> sessions, String? accountId, String dayKey) {
    final byAccount = <String, int>{};
    for (final s in sessions) {
      if (!s.ok) continue;
      if (accountId != null && s.accountId != accountId) continue;
      if (_dayKey(s.startedAt.toLocal()) != dayKey) continue;
      final prev = byAccount[s.accountId] ?? 0;
      final peak = s.toCount > prev ? s.toCount : prev;
      byAccount[s.accountId] = peak;
    }
    var n = 0;
    for (final v in byAccount.values) {
      n += v > 0 ? v : 1;
    }
    return n;
  }

  double successRateFor(String accountId) {
    final today = DateTime.now();
    final key = _dayKey(DateTime(today.year, today.month, today.day));
    final stat = _indexForDay(key)[accountId];
    if (stat == null || stat.totalSessions == 0) return 0;
    return stat.okSessions / stat.totalSessions;
  }

  /// 全部账号今日已领 / 上限。每号默认 3 次，可被 [live] 覆盖（领取过程中）。
  (int, int) todayTotals({
    Map<String, (int, int)> live = const {},
    DateTime? now,
  }) {
    if (accounts.isEmpty) return (0, 0);
    var done = 0;
    var limit = 0;
    for (final a in accounts) {
      final p = live[a.id] ?? todayProgress(a.id, now: now);
      final y = p.$2 > 0 ? p.$2 : 3;
      done += p.$1.clamp(0, y);
      limit += y;
    }
    return (done, limit);
  }

  double get successRate {
    if (sessions.isEmpty) return 0;
    return okSessionCount / sessions.length;
  }

  Future<void> setCurrent(String id) async {
    if (accounts.any((a) => a.id == id)) {
      currentAccountId = id;
      await save();
    }
  }

  Future<void> updateCurrent({
    String? jwt,
    String? userId,
    String? nickname,
    String? password,
  }) async {
    final c = current;
    if (c == null) return;
    final idx = accounts.indexWhere((a) => a.id == c.id);
    if (idx < 0) return;
    accounts[idx] = c.copyWith(
      jwt: jwt,
      userId: userId,
      nickname: nickname,
      password: password,
    );
    await save();
  }

  Future<void> setSchedule(ScheduleConfig next) async {
    final minutes = next.intervalMinutes < ScheduleConfig.minIntervalMinutes
        ? ScheduleConfig.minIntervalMinutes
        : next.intervalMinutes;
    schedule = ScheduleConfig(
      enabled: next.enabled,
      mode: next.mode == 'interval' ? 'interval' : 'daily',
      hour: next.hour.clamp(0, 23),
      minute: next.minute.clamp(0, 59),
      intervalMinutes: minutes,
    );
    await save();
  }

  Future<Session> addSession(Session session) async {
    final withId = session.id.isEmpty
        ? Session(
            id: _newId('ses'),
            accountId: session.accountId,
            startedAt: session.startedAt,
            endedAt: session.endedAt,
            ok: session.ok,
            fromCount: session.fromCount,
            toCount: session.toCount,
            dailyLimit: session.dailyLimit,
            codes: session.codes,
          )
        : session;
    sessions.add(withId);
    _trimSessions();
    bumpSessionStats();
    await save();
    return withId;
  }

  /// 清空全部会话记录（首页/历史页的「清理」圆钮）。
  Future<void> clearSessions() async {
    sessions.clear();
    bumpSessionStats();
    await save();
  }

  /// 近 365 个自然日（含今天）每天成功会话数，按日期升序。
  List<({DateTime day, int count})> successCountsLastYear({DateTime? now}) {
    final today = now ?? DateTime.now();
    final end = DateTime(today.year, today.month, today.day);
    if (_heatYear != null &&
        _heatGen == _sessionGen &&
        _heatNow != null &&
        _heatNow!.year == end.year &&
        _heatNow!.month == end.month &&
        _heatNow!.day == end.day) {
      return _heatYear!;
    }
    final start = end.subtract(const Duration(days: 364));
    final n = end.difference(start).inDays + 1;
    final map = <String, int>{};
    for (var i = 0; i < n; i++) {
      map[_dayKey(start.add(Duration(days: i)))] = 0;
    }
    for (final s in sessions) {
      if (!s.ok) continue;
      final k = _dayKey(s.startedAt.toLocal());
      if (map.containsKey(k)) map[k] = map[k]! + 1;
    }
    final out = [
      for (var i = 0; i < n; i++)
        (
          day: start.add(Duration(days: i)),
          count: map[_dayKey(start.add(Duration(days: i)))] ?? 0,
        ),
    ];
    _heatYear = out;
    _heatGen = _sessionGen;
    _heatNow = end;
    return out;
  }

  /// 指定自然月每天成功会话数，按日期升序。默认本月。
  List<({DateTime day, int count})> successCountsForMonth({DateTime? month}) {
    final now = month ?? DateTime.now();
    final first = DateTime(now.year, now.month, 1);
    final next = (now.month == 12)
        ? DateTime(now.year + 1, 1, 1)
        : DateTime(now.year, now.month + 1, 1);
    final days = next.difference(first).inDays;
    final map = <String, int>{};
    for (var i = 0; i < days; i++) {
      map[_dayKey(first.add(Duration(days: i)))] = 0;
    }
    for (final s in sessions) {
      if (!s.ok) continue;
      final k = _dayKey(s.startedAt.toLocal());
      if (map.containsKey(k)) map[k] = map[k]! + 1;
    }
    return [
      for (var i = 0; i < days; i++)
        (
          day: first.add(Duration(days: i)),
          count: map[_dayKey(first.add(Duration(days: i)))] ?? 0,
        ),
    ];
  }

  /// 累计到账次数：按账号、按自然日取当日最大 toCount 再加总。
  int get lifetimeClaimed {
    if (_lifeGen == _sessionGen && _lifeClaimed != null) return _lifeClaimed!;
    final days = <String, int>{};
    for (final s in sessions) {
      if (!s.ok) continue;
      final key = '${s.accountId}|${_dayKey(s.startedAt.toLocal())}';
      final prev = days[key] ?? 0;
      final peak = s.toCount > prev ? s.toCount : prev;
      days[key] = peak;
    }
    var n = 0;
    for (final v in days.values) {
      n += v > 0 ? v : 1;
    }
    _lifeGen = _sessionGen;
    _lifeClaimed = n;
    return n;
  }

  int get okSessionCount {
    if (_okGen == _sessionGen && _okCount != null) return _okCount!;
    var n = 0;
    for (final s in sessions) {
      if (s.ok) n++;
    }
    _okGen = _sessionGen;
    _okCount = n;
    return n;
  }

  /// 截至今天连续成功领取的自然日数。今天没有成功则从昨天往回数。
  int successStreakDays({DateTime? now}) {
    final today = now ?? DateTime.now();
    final days = <String>{};
    for (final s in sessions) {
      if (!s.ok) continue;
      days.add(_dayKey(s.startedAt.toLocal()));
    }
    var cursor = DateTime(today.year, today.month, today.day);
    if (!days.contains(_dayKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var n = 0;
    while (days.contains(_dayKey(cursor))) {
      n++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return n;
  }

  /// 最近 14 个自然日（含今天）每天成功会话数，按日期升序。
  List<({DateTime day, int count})> successCountsLast14Days({DateTime? now}) {
    final today = now ?? DateTime.now();
    final start = DateTime(today.year, today.month, today.day)
        .subtract(const Duration(days: 13));
    final map = <String, int>{};
    for (var i = 0; i < 14; i++) {
      final d = start.add(Duration(days: i));
      map[_dayKey(d)] = 0;
    }
    for (final s in sessions) {
      if (!s.ok) continue;
      final k = _dayKey(s.startedAt.toLocal());
      if (map.containsKey(k)) map[k] = map[k]! + 1;
    }
    return [
      for (var i = 0; i < 14; i++)
        (
          day: start.add(Duration(days: i)),
          count: map[_dayKey(start.add(Duration(days: i)))] ?? 0,
        ),
    ];
  }

  static String _dayKey(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  String _newId(String prefix) {
    final v = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final r = (DateTime.now().microsecondsSinceEpoch * 31 +
            accounts.length +
            sessions.length)
        .toRadixString(36);
    return '$prefix-$v-$r';
  }
}

class _AccountStat {
  const _AccountStat({
    required this.totalSessions,
    required this.okSessions,
    required this.claimedTotal,
    required this.todayLatestOk,
  });

  final int totalSessions;
  final int okSessions;
  final int claimedTotal;
  final Session? todayLatestOk;
}
