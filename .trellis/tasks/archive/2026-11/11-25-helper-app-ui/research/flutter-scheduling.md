# Research: Flutter 辅助 App 每日领奖调度

- **Query**: Flutter Android（minSdk 24、target current、包名 `com.lizi.helper`）如何调度每日领奖；对照现有 Java `AlarmManager.setRepeating` 09:05 + `BootReceiver` + FGS `RewardService`；scheme B 默关、可设间隔或每日钟点；不改 HTTP；兼顾 Doze/OEM、精确闹钟权限、Flutter 3.50 / Dart 3.14。
- **Scope**: mixed（`work/helper-src` 现实现 + pub.dev / Android 官方文档）
- **Date**: 2026-11-25

## Findings

### Files Found

| File Path | Description |
|---|---|
| `work/helper-src/java/com/lizi/helper/MainActivity.java` | `scheduleDaily()`：`setRepeating(RTC_WAKEUP, 09:05, INTERVAL_DAY)` |
| `work/helper-src/java/com/lizi/helper/BootReceiver.java` | `BOOT_COMPLETED` 与闹钟 action 均 `startForegroundService(RewardService)` |
| `work/helper-src/java/com/lizi/helper/RewardService.java` | FGS `dataSync`；progress/query 循环；`sleepUntilCooldown` |
| `work/helper-src/java/com/lizi/helper/LoginClient.java` | POST `email`+`pwd`，UA `Dart/3.5 (dart:io)` |
| `work/helper-src/AndroidManifest.xml` | INTERNET / BOOT / POST_NOTIFICATIONS / FGS+dataSync；**无** `SCHEDULE_EXACT_ALARM` |
| `.trellis/spec/apk-analysis.md` | 登录/冷却/helper 边界契约 |
| `.trellis/tasks/archive/2026-11/11-24-helper-app-reward/research/login-probe.md` | 登录 HTTP observed |
| `.trellis/tasks/archive/2026-11/11-24-helper-app-reward/research/cooldown-probe.md` | 冷却 56–59s、期内 4006 |

### Current Java scheduling (observed)

`MainActivity.scheduleDaily()`（`MainActivity.java` 208–225 行）：

- `AlarmManager.setRepeating(RTC_WAKEUP, next 09:05, INTERVAL_DAY, pi)`
- `PendingIntent.getBroadcast(..., BootReceiver, FLAG_UPDATE_CURRENT | FLAG_IMMUTABLE)`，action `com.lizi.helper.ALARM`，requestCode `1001`
- 若 `FLAG_NO_CREATE` 已存在则直接 return（默认**开**、且无法改钟点）

`BootReceiver.onReceive` 不区分 `BOOT_COMPLETED` 与闹钟：一律起 `RewardService`（API 26+ `startForegroundService`）。

`RewardService`：

- `foregroundServiceType="dataSync"`，通知 channel `reward`
- `onStartCommand` → 后台线程 `ClaimTask` → `stopForeground` + `stopSelf`；`START_NOT_STICKY`
- 冷却：`Thread.sleep((cooldown_until - now + 1) * 1000)`，observed 服务端间隔约 56–59s；期内 query 顶层 `code=4006` 按剩余冷却重试，不当作风控停机（`apk-analysis.md` §7；`cooldown-probe.md`）
- 三次 query + 两段冷却 ≈ **2 分钟**（新号 0/3→3/3 已验收）
- HTTP **不得改**：login POST JSON `email`+`pwd`，UA 必须 `Dart/3.5 (dart:io)`；progress/query 只认 JWT；`transId=32hex_userId_millis`

Scheme B（本任务约束）：定时**默认 OFF**；用户可设「间隔」或「每日钟点」。与现实现「打开即 `scheduleDaily`、开机即领」不同。

### Package versions (pub.dev, fetched 2026-11-25)

| Package | Latest fetched | SDK constraint | Notes |
|---|---|---|---|
| `android_alarm_manager_plus` | **5.1.2** | Flutter `>=3.12.0`，Dart `>=3.1.0 <4.0.0` | 与 Flutter 3.50 / Dart 3.14 **兼容** |
| `workmanager` | **0.10.10** | Flutter `>=3.38.0`，Dart `>=3.5.0 <4.0.0` | 与 3.50 / 3.14 **兼容** |
| `flutter_local_notifications` | **23.0.4**（pub API JSON，2026-11-23） | Flutter `>=3.44.0`，Dart `^3.12.0` | Dart 3.14 满足 `^3.12`；若本机 Flutter **低于 3.44** 则不能用 23.x。另一快照页曾显示稳定版 22.3.3 + 预发 23.0.0-dev.5，选型前以 `flutter pub outdated` 为准 |
| `permission_handler` | **13.0.2** | （用于 `SCHEDULE_EXACT_ALARM`，plus 插件**不**自带权限流） | plus README 明确要求另插件 |
| `http` | **1.6.0** | Dart `^3.4.0` | 仅在 Dart 重写 HTTP 时需要 |

来源：

- https://pub.dev/packages/android_alarm_manager_plus
- https://pub.dev/api/packages/android_alarm_manager_plus
- https://pub.dev/packages/workmanager
- https://pub.dev/api/packages/workmanager
- https://pub.dev/api/packages/flutter_local_notifications
- https://pub.dev/packages/permission_handler
- https://pub.dev/api/packages/http

### 1. Scheduler comparison

#### A. `android_alarm_manager_plus` 5.1.2

作用：把 `AlarmManager` 接到 **独立 Dart isolate** 回调（`@pragma('vm:entry-point')` 顶层/静态函数），主 isolate 不必活着。

API（https://pub.dev/documentation/android_alarm_manager_plus/latest/android_alarm_manager_plus/AndroidAlarmManager-class.html）：

- `oneShot` / `oneShotAt`：`exact`、`allowWhileIdle`、`wakeup`、`rescheduleOnReboot`、`alarmClock`
- `periodic`：`exact: true` → 原生 `AlarmManager.setRepeating`；`exact: false`（默认）→ `setInexactRepeating`
- targetSdk ≥ 31 且 `exact=true`：调度前必须已有 `SCHEDULE_EXACT_ALARM`，否则抛异常、闹钟不设（插件文档原文）
- 插件**不**实现精确闹钟权限 UI；README 指向 `permission_handler` + Android 12/14 行为
- FAQ：系统文档写明关机/重启会清闹钟；插件提供 `rescheduleOnReboot`。Force-stop 后系统**不会**再响。OEM 杀后台见 https://dontkillmyapp.com/
- 构建要求（README）：Java 17、Kotlin 2.2.0、AGP ≥ 8.12.1、Gradle ≥ 8.13 —— 与现有 helper 的 javac 8 + d8 手工链**不是同一套**；只在 Flutter 工程里用

与本任务：

- 「每日钟点」→ `oneShotAt(nextClock, exact: true, allowWhileIdle: true, wakeup: true, rescheduleOnReboot: true)`，回调里再排下一天（比 `periodic`+`setRepeating` 更贴 API 19+「repeating 皆 inexact」）。
- 「间隔」若 ≥ 数十分钟可用 `periodic`；**不能**用它做 60s 冷却（Doze + repeating inexact）。
- 回调跑在 **AlarmManager isolate**：不能直接碰 Flutter UI；HTTP 若用 Dart 必须在回调里自建 client 并钉死 UA。现有 Java `RewardService` **不会**自动在该 isolate 执行，除非回调里 `MethodChannel`/启动 Service。

#### B. `workmanager` 0.10.10（AndroidX WorkManager）

官方定位：数据同步、上传、清理；**非**精确时刻。

约束（https://developer.android.com/reference/androidx/work/PeriodicWorkRequest 、https://developer.android.com/develop/background-work/background-tasks/persistent/getting-started/define-work 、https://docs.page/fluttercommunity/flutter_workmanager）：

- Periodic **最短 15 分钟**（`MIN_PERIODIC_INTERVAL_MILLIS`）
- 周期是最小间隔，实际受 Doze/约束推迟；flex 窗口在周期末尾
- Android 上杀进程后 one-off/periodic **仍可跑**（相对 iOS）
- periodic 的 `initialDelay` 只是 hint，首次可能落在第一周期内任意点；要「某时刻一次再重复」文档建议 one-off + 回调里再注册
- 不提供 `SCHEDULE_EXACT_ALARM` / 每日 09:05 保证

与本任务：

- 不适合 scheme B「每天 HH:mm」
- 不适合 60s 冷却（远低于 15 min）
- 可作为「用户选 ≥15 min 宽松轮询」的 inexact 后端，不能替代领奖循环

#### C. 原生 `AlarmManager` + platform channel（保留 Java 组件）

现有路径已验收领奖；缺：默关、可取消、可改钟点/间隔、精确闹钟权限、开机只在**用户已开启定时**时重注册（当前开机**无条件领一次**）。

对照 Android 文档 https://developer.android.com/develop/background-work/services/alarms （Last updated 2026-10-28）：

- API 19+ **所有 repeating 都是 inexact**（含 `setRepeating`）
- 精确：`setExact` / `setExactAndAllowWhileIdle` / `setAlarmClock`（资源更重）
- target 12+ 精确闹钟需要「闹钟和提醒」特殊访问：`SCHEDULE_EXACT_ALARM`；target 13+ 可选 `USE_EXACT_ALARM`
- `USE_EXACT_ALARM`：安装即授予，面向日历/闹钟类；Play 政策收紧。本 helper **不是**闹钟钟表应用，文档路径是 `SCHEDULE_EXACT_ALARM` + `canScheduleExactAlarms()` + `ACTION_REQUEST_SCHEDULE_EXACT_ALARM`
- Android 14：新装且 target 13+ 时 `SCHEDULE_EXACT_ALARM` **默认拒绝**（https://developer.android.com/about/versions/14/changes/schedule-exact-alarms）
- 重启清闹钟：`RECEIVE_BOOT_COMPLETED` + 在 `BOOT_COMPLETED` 里**重新 set**（现 `BootReceiver` 只 startService，**没有**重设 Calendar 闹钟）
- Doze：普通 alarm 推迟到维护窗口；`setAndAllowWhileIdle` / `setExactAndAllowWhileIdle` 可在 idle 触发（https://developer.android.com/training/monitoring-device-state/doze-standby）
- 后台启动 FGS（target 12+）：默认禁止，豁免含 **exact alarm 触发用户请求的动作**、以及 `BOOT_COMPLETED`（https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start ，2026-11-16）。现「inexact `setRepeating` → startForegroundService」在 target 31+ 上**不在**「exact alarm」豁免里，存在 `ForegroundServiceStartNotAllowedException` 风险（本 helper 当前 manifest 未写 targetSdk；Flutter 默认 target current 会踩上）

Flutter 侧：`MethodChannel` 暴露 `scheduleDailyClock` / `scheduleInterval` / `cancel` / `claimNow` / `queryProgress`；Java 继续 `RewardService.claim`。

#### D. `flutter_local_notifications` scheduled

`AndroidScheduleMode`（https://pub.dev/documentation/flutter_local_notifications/latest/flutter_local_notifications/AndroidScheduleMode.html）：

| 值 | 含义 |
|---|---|
| `alarmClock` | 精确 + idle；要 `SCHEDULE_EXACT_ALARM` |
| `exact` | 精确，idle 时可能不跑 |
| `exactAllowWhileIdle` | 精确 + idle |
| `inexact` / `inexactAllowWhileIdle` | 大约时刻 |

插件调度的是**通知**，不是 2 分钟 HTTP 循环。可：到点弹通知 → 用户点 → 进 App 领奖；或通知 receiver 里再起 Service（仍要 FGS 后台启动规则）。**不能**单独替代 `RewardService`。版本：23.x 要求 Flutter `>=3.44`。

### 2. Exact vs inexact；开机；60s 循环要不要 FGS

| 需求 | Exact? | 合适 API |
|---|---|---|
| scheme B 默关 | n/a | 不注册任何 alarm/work |
| 每日钟点（用户可见「九点领」） | 若要对齐钟点：exact + while-idle；否则 inexact 可偏 1h（Android 12+ inexact 文档：无省电限制时约 1 小时内） | `setExactAndAllowWhileIdle` 一次性 + 回调/Service 结束时排下一天；或 plus `oneShotAt` |
| 用户自定义间隔（如 6h） | 通常 inexact 足够 | `setAndAllowWhileIdle` 或 WorkManager periodic（≥15 min） |
| query 之间 56–59s 冷却 | **不要**用 AlarmManager/WorkManager 做周期 | 进程内 `sleepUntilCooldown`（已 observed） |
| 开机恢复 | alarm 默认丢 | `BOOT_COMPLETED` **重注册**用户保存的钟点/间隔；仅当用户已打开定时 |

60s 冷却循环：

- 整段领奖 ≈ 2 分钟网络 + sleep，必须有**活进程**和网络。Doze 下普通后台线程会被挂起。
- 现 FGS `dataSync` + 可见通知覆盖这段窗口；做完 `stopSelf`。
- 不适合：每 60s 设一次 alarm（配额/精确权限/OEM）；WorkManager 15 min 下限。
- target 12+：从**精确闹钟**或用户可见状态启动 FGS 才在豁免列表；若只用 inexact repeating，后台 `startForegroundService` 可能失败。
- Android 14+ FGS 必须匹配类型权限；现已有 `FOREGROUND_SERVICE_DATA_SYNC`。`dataSync` 超时窗口（Android 15 起有类型超时）相对 2 分钟足够；本调研未逐条展开 15 的 timeout 数值。
- MuMu / 非 root 真机：模拟器 Doze 弱、真机 OEM 强；plus FAQ 指向 dontkillmyapp。scheme B 默关可减少「未授权精确闹钟 / 被 OEM 杀」的默认失败面。

权限清单（相对现 manifest 增量）：

- 精确每日钟点：`SCHEDULE_EXACT_ALARM`（不要用 `USE_EXACT_ALARM`，除非产品定义为闹钟应用）
- 通知：已有 `POST_NOTIFICATIONS`（API 33 仍要运行时请求）
- 开机：已有 `RECEIVE_BOOT_COMPLETED`
- 可选：用户主动「忽略电池优化」—— Doze 文档写明豁免列表部分放宽，**不是**领奖协议的一部分

### 3. 架构（调度层）

与 HTTP 实现解耦（HTTP 取舍见 `keep-java-vs-dart.md`）。

**调度层 observed 更贴合的组合：**

```
Flutter UI（scheme B：开关默认关，钟点或间隔）
    MethodChannel
        Java AlarmManager
            开启且选「每日 HH:mm」:
                若 canScheduleExactAlarms()
                    setExactAndAllowWhileIdle(RTC_WAKEUP, next)
                else
                    引导 ACTION_REQUEST_SCHEDULE_EXACT_ALARM
                    或降级 setAndAllowWhileIdle / setWindow
            开启且选「间隔」且 ≥15min:
                setAndAllowWhileIdle 一次性 + 结束时再排
                或 WorkManager periodic（inexact）
            关闭: cancel PendingIntent
        BootReceiver
            仅当 SP 中 timer_enabled=true 时重注册（不要开机无条件 claim）
        RewardService FGS
            仅负责已验收的 claim 循环（含 60s sleep）
```

`android_alarm_manager_plus` 可替代「Java AlarmManager + Dart 回调」，但仍要在回调里 **start `RewardService` 或跑同等 HTTP**；不能省 FGS（2 分钟 sleep）。

`flutter_local_notifications` 只适合「提醒用户打开 App」，不满足无人值守 3/3。

WorkManager 不承担每日钟点与冷却。

### 4. Flutter 3.50 / Dart 3.14 兼容结论

| 依赖 | 结论 |
|---|---|
| `android_alarm_manager_plus: ^5.1.2` | 约束宽于 3.12 / 3.1，可用 |
| `workmanager: ^0.10.10` | 要求 Flutter ≥3.38，3.50 满足 |
| `flutter_local_notifications: ^23.0.4` | 要求 Flutter ≥3.44 **且** Dart ^3.12；Dart 3.14 OK；若 SDK 实际 <3.44 改钉 22.x |
| `permission_handler: ^13.0.2` | 精确闹钟设置页跳转 |
| 纯 MethodChannel、零 plus 插件 | 无 pub 约束；复用 `work/helper-src` |

## External References

- [Schedule alarms](https://developer.android.com/develop/background-work/services/alarms) — inexact/exact/repeating/boot/Doze
- [Schedule exact alarms denied by default (Android 14)](https://developer.android.com/about/versions/14/changes/schedule-exact-alarms)
- [Doze and App Standby](https://developer.android.com/training/monitoring-device-state/doze-standby)
- [Restrictions on starting a FGS from the background](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start)
- [Define work requests / PeriodicWorkRequest](https://developer.android.com/develop/background-work/background-tasks/persistent/getting-started/define-work)
- [android_alarm_manager_plus 5.1.2](https://pub.dev/packages/android_alarm_manager_plus)
- [oneShotAt / periodic API](https://pub.dev/documentation/android_alarm_manager_plus/latest/android_alarm_manager_plus/AndroidAlarmManager-class.html)
- [workmanager 0.10.10](https://pub.dev/packages/workmanager) / [docs.page matrix](https://docs.page/fluttercommunity/flutter_workmanager)
- [AndroidScheduleMode](https://pub.dev/documentation/flutter_local_notifications/latest/flutter_local_notifications/AndroidScheduleMode.html)
- [dontkillmyapp](https://dontkillmyapp.com/) — OEM（plus README 引用）

### Related Specs

- `.trellis/spec/apk-analysis.md` — 登录 UA、冷却、helper 边界、定时「默认 09:05」为**旧任务**描述，本任务 scheme B 覆盖为默关
- 归档 `11-24-helper-app-reward` design/prd/login-probe/cooldown-probe — HTTP 与领奖循环不得改

## Caveats / Not Found

- 仓库内**尚无** Flutter helper 工程（`pubspec.yaml` 仅 blutter 工具链）；包版本来自 pub.dev，不是本机 `flutter pub get` 解析结果。
- 现 helper `AndroidManifest` **未声明** `targetSdkVersion`；Flutter 默认 target current 后，精确闹钟与后台 FGS 限制会比当前手工 APK **更严**。
- `setRepeating` 在 API 19+ 已是 inexact：现 09:05 在真机 Doze/OEM 上本就可能偏 synch 窗口；MuMu 上观察到的准时不能外推。
- 未在本机跑 `adb dumpsys alarm` / Doze 实验；精确闹钟授权流、OEM 白名单为文档结论。
- Android 15 `dataSync` FGS 超时上限未在本次逐页摘录；2 分钟循环按现有类型足够，若系统杀 FGS 需另测。
- Context7 `docs /fluttercommunity/...` 在 Windows 上被解析成盘符路径导致 404；包文档改走 pub.dev / developer.android.com。
- `flutter_local_notifications` 稳定版号两源不一致（API 23.0.4 vs 页面 22.3.3）；落地前查 pub.dev 当前 latest。
- 未评 Play 上架；`USE_EXACT_ALARM` 政策仅作文档引用。
