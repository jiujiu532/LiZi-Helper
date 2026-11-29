/// Dart ↔ Java 桥封装。
///
/// MethodChannel "lizi/helper"：
/// - loginAndClaim(email, pwd, jwt) → {ok, jwt, userId, email, finalStatus}
/// - queryProgress(jwt, email, pwd, accountId, bindCfg) → {ok, code, completedCount, dailyLimit, rewardDate, cooldownUntil, jwt}
/// - readLegacyCfg() → {account, password, jwt, last_date}
/// - cancelLegacyAlarm() → bool（是否确实取消了一个旧 09:05 PendingIntent）
/// - scheduleDaily(hour, minute) / scheduleInterval(minutes) / cancelSchedule()
/// - canScheduleExact / openExactAlarmSettings
///
/// EventChannel "lizi/claimEvents"：RewardService 状态行文本（主线程推送）。
///
/// 协议本体在 Java（LoginClient / RewardService，协议冻结）；本层只转发并转异常。
library;

import 'package:flutter/services.dart';

/// 领奖/查询失败的本地异常（message 为服务端 msg 或本地错误描述）
class HelperException implements Exception {
  final String code;
  final String message;
  HelperException(this.code, this.message);

  @override
  String toString() => 'HelperException($code): $message';
}

class HelperChannel {
  static const MethodChannel _method = MethodChannel('lizi/helper');
  static const EventChannel _events = EventChannel('lizi/claimEvents');

  /// 登录（必要时）并跑完整领奖循环（含服务端冷却等待，约 2 分钟）。
  /// [jwt] 可传已有 token 直接领；空串则强制账密登录。
  /// [bindCfg] 为 false 时 Java 不写全局 cfg，401 只用本次 email/pwd。
  Future<Map<String, Object?>> loginAndClaim(
    String email,
    String pwd, {
    String jwt = '',
    String accountId = '',
    bool bindCfg = true,
  }) async {
    try {
      final r = await _method
          .invokeMethod<Map<Object?, Object?>>('loginAndClaim', {
        'email': email,
        'pwd': pwd,
        'jwt': jwt,
        'accountId': accountId,
        'bindCfg': bindCfg,
      });
      return _stringKeyMap(r);
    } on PlatformException catch (e) {
      throw HelperException(e.code, e.message ?? '领奖失败');
    }
  }

  /// 只查一次 progress。401 时用本次 [email]/[pwd] 重登，不读别人的全局 cfg。
  /// [bindCfg] 为 false 时重登成功也不覆盖当前号 cfg。
  Future<Map<String, Object?>> queryProgress(
    String jwt, {
    String email = '',
    String pwd = '',
    String accountId = '',
    bool bindCfg = true,
  }) async {
    try {
      final r = await _method.invokeMethod<Map<Object?, Object?>>(
        'queryProgress',
        {
          'jwt': jwt,
          'email': email,
          'pwd': pwd,
          'accountId': accountId,
          'bindCfg': bindCfg,
        },
      );
      return _stringKeyMap(r);
    } on PlatformException catch (e) {
      throw HelperException(e.code, e.message ?? '查询失败');
    }
  }

  /// 读旧版 Java cfg（SharedPreferences "cfg"），用于覆盖安装一次性迁移。
  Future<Map<String, Object?>> readLegacyCfg() async {
    try {
      final r = await _method.invokeMethod<Map<Object?, Object?>>('readLegacyCfg');
      return _stringKeyMap(r);
    } on PlatformException catch (e) {
      throw HelperException(e.code, e.message ?? '读取旧配置失败');
    }
  }

  /// 取消旧版 09:05 闹钟（PendingIntent requestCode 1001）。返回是否确实存在过。
  Future<bool> cancelLegacyAlarm() async {
    try {
      return await _method.invokeMethod<bool>('cancelLegacyAlarm') ?? false;
    } on PlatformException catch (e) {
      throw HelperException(e.code, e.message ?? '取消旧闹钟失败');
    }
  }

  /// 每天 HH:MM 精确闹钟（一次性，Java 响后自己排下一天）。
  Future<Map<String, Object?>> scheduleDaily(int hour, int minute) async {
    try {
      final r = await _method.invokeMethod<Map<Object?, Object?>>(
        'scheduleDaily',
        {'hour': hour, 'minute': minute},
      );
      return _stringKeyMap(r);
    } on PlatformException catch (e) {
      throw HelperException(e.code, e.message ?? '设置每日定时失败');
    }
  }

  /// 每隔 N 分钟（N≥30）。
  Future<Map<String, Object?>> scheduleInterval(int minutes) async {
    try {
      final r = await _method.invokeMethod<Map<Object?, Object?>>(
        'scheduleInterval',
        {'minutes': minutes},
      );
      return _stringKeyMap(r);
    } on PlatformException catch (e) {
      throw HelperException(e.code, e.message ?? '设置间隔定时失败');
    }
  }

  Future<bool> cancelSchedule() async {
    try {
      return _asBool(await _method.invokeMethod<Object?>('cancelSchedule'));
    } on PlatformException catch (e) {
      throw HelperException(e.code, e.message ?? '取消定时失败');
    }
  }

  Future<bool> canScheduleExact() async {
    try {
      return _asBool(await _method.invokeMethod<Object?>('canScheduleExact'));
    } on PlatformException catch (e) {
      throw HelperException(e.code, e.message ?? '查询精确闹钟权限失败');
    }
  }

  Future<void> openExactAlarmSettings() async {
    try {
      await _method.invokeMethod<void>('openExactAlarmSettings');
    } on PlatformException catch (e) {
      throw HelperException(e.code, e.message ?? '打开精确闹钟设置失败');
    }
  }

  /// RewardService 状态行流（冷却、上报次数、最终结果等）。
  Stream<String> claimEvents() =>
      _events.receiveBroadcastStream().map((e) => e is String ? e : e.toString());

  static Map<String, Object?> _stringKeyMap(Map<Object?, Object?>? m) {
    if (m == null) return {};
    return m.map((k, v) => MapEntry(k.toString(), v));
  }

  static bool _asBool(Object? v) {
    if (v == true) return true;
    if (v is Map) {
      final ok = v['ok'];
      return ok == true || ok == 1;
    }
    return false;
  }
}
