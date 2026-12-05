/// 本地数据模型：账号、会话、定时配置。
/// 存储契约见 11-25-helper-app-ui/design.md（lizi_store.json）。
library;

/// 单个账号（密码仍落盘，仅本应用私有存储，design.md D4）
class Account {
  final String id;
  final String email;
  final String password;
  final String jwt;
  final String userId;
  final String nickname;
  /// 本地标签。空串表示未分组，不进领奖协议。
  final String group;

  const Account({
    required this.id,
    required this.email,
    required this.password,
    this.jwt = '',
    this.userId = '',
    this.nickname = '',
    this.group = '',
  });

  String get groupLabel {
    final g = group.trim();
    return g.isEmpty ? '未分组' : g;
  }

  Account copyWith({
    String? email,
    String? jwt,
    String? userId,
    String? nickname,
    String? password,
    String? group,
  }) {
    return Account(
      id: id,
      email: email ?? this.email,
      password: password ?? this.password,
      jwt: jwt ?? this.jwt,
      userId: userId ?? this.userId,
      nickname: nickname ?? this.nickname,
      group: group ?? this.group,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'email': email,
        'password': password,
        'jwt': jwt,
        'userId': userId,
        'nickname': nickname,
        'group': group,
      };

  static Account fromJson(Map<String, Object?> j) => Account(
        id: (j['id'] ?? '') as String,
        email: (j['email'] ?? '') as String,
        password: (j['password'] ?? '') as String,
        jwt: (j['jwt'] ?? '') as String,
        userId: (j['userId'] ?? '') as String,
        nickname: (j['nickname'] ?? '') as String,
        group: (j['group'] ?? '') as String,
      );
}

/// 定时配置（方案 B）。本子任务只持有模型；注册闹钟在 schedule 子任务。
/// enabled=false 是覆盖安装后的默认（旧 09:05 闹钟由 cancelLegacyAlarm 取消）。
class ScheduleConfig {
  final bool enabled;
  final String mode; // "daily" | "interval"
  final int hour;
  final int minute;
  final int intervalMinutes; // 下限 30

  static const int minIntervalMinutes = 30;

  const ScheduleConfig({
    this.enabled = false,
    this.mode = 'daily',
    this.hour = 9,
    this.minute = 5,
    this.intervalMinutes = ScheduleConfig.minIntervalMinutes,
  });

  Map<String, Object?> toJson() => {
        'enabled': enabled,
        'mode': mode,
        'hour': hour,
        'minute': minute,
        'intervalMinutes': intervalMinutes,
      };

  static ScheduleConfig fromJson(Map<String, Object?>? j) {
    if (j == null) return const ScheduleConfig();
    final m = j['intervalMinutes'];
    final int interval = m is int ? m : ScheduleConfig.minIntervalMinutes;
    return ScheduleConfig(
      enabled: j['enabled'] == true,
      mode: (j['mode'] ?? 'daily') as String,
      hour: (j['hour'] is int) ? j['hour'] as int : 9,
      minute: (j['minute'] is int) ? j['minute'] as int : 5,
      intervalMinutes: interval < ScheduleConfig.minIntervalMinutes
          ? ScheduleConfig.minIntervalMinutes
          : interval,
    );
  }
}

/// 一次领取会话（history 子任务消费；core 先落模型占位字段）
class Session {
  final String id;
  final String accountId;
  final DateTime startedAt;
  final DateTime? endedAt;
  final bool ok;
  final int fromCount;
  final int toCount;
  final int dailyLimit;
  final List<int> codes;

  const Session({
    required this.id,
    required this.accountId,
    required this.startedAt,
    this.endedAt,
    this.ok = false,
    this.fromCount = 0,
    this.toCount = 0,
    this.dailyLimit = 0,
    this.codes = const [],
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'accountId': accountId,
        'startedAt': startedAt.toIso8601String(),
        'endedAt': endedAt?.toIso8601String(),
        'ok': ok,
        'fromCount': fromCount,
        'toCount': toCount,
        'dailyLimit': dailyLimit,
        'codes': codes,
      };

  static Session fromJson(Map<String, Object?> j) => Session(
        id: (j['id'] ?? '') as String,
        accountId: (j['accountId'] ?? '') as String,
        startedAt: DateTime.tryParse((j['startedAt'] ?? '') as String) ??
            DateTime.fromMillisecondsSinceEpoch(0),
        endedAt: DateTime.tryParse((j['endedAt'] ?? '') as String),
        ok: j['ok'] == true,
        fromCount: (j['fromCount'] is int) ? j['fromCount'] as int : 0,
        toCount: (j['toCount'] is int) ? j['toCount'] as int : 0,
        dailyLimit: (j['dailyLimit'] is int) ? j['dailyLimit'] as int : 0,
        codes: [
          if (j['codes'] is List)
            for (final c in (j['codes'] as List))
              if (c is int) c,
        ],
      );
}
