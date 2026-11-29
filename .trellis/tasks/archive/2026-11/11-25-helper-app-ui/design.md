# 设计：栗子助手 Flutter（范围 C）

## 架构

调研（`research/keep-java-vs-dart.md`、`research/flutter-scheduling.md`）后：**HTTP 与 2 分钟冷却循环留在已验收的 Java FGS**；Flutter 只做 UI、多账号/历史/JSON、定时配置。

```
work/lizi_helper/                    # Flutter 3.50，gitignore
  lib/
    ui/                              # Material 3 首页 / 账号 / 历史 / 定时 / 设置
    data/store.dart                  # 多账号 + 历史 + schedule JSON（权威）
    native/helper_channel.dart       # MethodChannel + EventChannel
  android/app/src/main/java/com/lizi/helper/
    LoginClient.java                 # 从 work/helper-src 拷入，协议冻结
    RewardService.java
    BootReceiver.java
    HelperPlugin.java                # Channel：loginAndClaim / query / schedule* / cancel
    CfgMigrator.java                 # 读旧 cfg → 交给 Dart
```

覆盖包名 `com.lizi.helper`。签名 `work/lizi-test.keystore`（不入库）。

## 边界

| 模块 | 做 | 不做 |
|---|---|---|
| `LoginClient` | 登录、401 重登 | 不领奖、不画 UI |
| `RewardService` | progress/query、冷却 sleep、FGS | 不解析错密、不管多账号列表 |
| `HelperPlugin` | Channel 参数进 Java、事件回 Dart | 不发明 HTTP 字段 |
| `store` | 账号列表、历史、日程 | 不直接打网 |
| UI | 展示与操作 | 不写 URL |

## 协议（禁止发明）

见 `research/java-inventory.md` 与 spec。Java 实现已验收，Channel 只转发：

- UA 字面量 `Dart/3.5 (dart:io)`（即便 Flutter 是 Dart 3.14）
- 登录 `email`+`pwd`；领奖 `authorization` 裸 JWT
- `transId=32hex_userId_millis`；query 顶层 `code`；4006 等待

## Channel 合同

- `loginAndClaim(email, pwd)` → 登录并 claim 该号
- `claimNow(email, pwd, jwt)` → 有 jwt 则直接 claim，401 用账密 refresh
- `queryProgress(jwt)` → 只查 progress
- `scheduleDaily(hour, minute)` / `scheduleInterval(minutes)` / `cancelSchedule()`
- EventChannel `claimEvents`：进度文案、code、completed/daily_limit，供 UI 与历史落库

`shared_preferences` 默认文件带 `flutter.` 前缀，**禁止**当 `cfg` 用。多账号权威在 Dart JSON；Java `cfg` 只在迁移和 Java 侧重登时写「当前正在打的那一个号」。

## 本地数据（Dart）

`lizi_store.json`：

```json
{
  "version": 1,
  "currentAccountId": "uuid",
  "schedule": { "enabled": false, "mode": "daily|interval", "hour": 9, "minute": 5, "intervalMinutes": 30 },
  "accounts": [
    { "id": "uuid", "email": "", "password": "", "jwt": "", "userId": "", "nickname": "" }
  ],
  "sessions": [
    { "id": "uuid", "accountId": "", "startedAt": "iso", "endedAt": "iso",
      "ok": true, "fromCount": 0, "toCount": 3, "dailyLimit": 3, "codes": [200, 4006, 200] }
  ]
}
```

导入/导出即此文件。同 email 覆盖密码/jwt；session id 去重。

迁移：首次启动读 Java `cfg`，有 `account` 则插入一条；**cancel PendingIntent 1001**（方案 B 默认关，覆盖安装不得再 09:05）。

## 定时（方案 B）

依据 `research/flutter-scheduling.md`：

- 默认不注册任何 alarm/work。
- 每日钟点：`setExactAndAllowWhileIdle` 一次性，跑完再排下一天。权限用 `SCHEDULE_EXACT_ALARM`（**不用** `USE_EXACT_ALARM`，本 App 不是时钟应用）。Android 14 默认拒绝，须引导设置页；拒绝则 inexact 并提示。
- 间隔：下限 **30 分钟**（WorkManager 最短 15 分钟；冷却循环禁止用 alarm 做 60s 周期）。
- 唤醒必须能从**精确闹钟**起 FGS（target 12+ 后台起 FGS 豁免）。inexact repeating 在 Flutter 默认 target 下可能 `ForegroundServiceStartNotAllowedException`。
- `BOOT_COMPLETED`：**仅当** `schedule.enabled` 时重注册闹钟，**不要**开机无条件 claim。
- 60s 冷却继续在 `RewardService` 线程 `sleep`，不要拆成多次 alarm。

## 多账号

名单在 Dart。手动「立即领取」只把当前号交给 Java。定时 / 「领取全部」：Dart 按列表串行 `claimNow`，等 EventChannel 结束再下一个（总时长 ≈ 账号数 × 2 分钟，FGS 或每次短寿 FGS）。

## UI

工具型 Material 3，不是落地页。强调色偏琥珀/栗，跟随系统深浅色。完整 JWT 不大字常驻。

## 构建

```text
cd work/lizi_helper
flutter build apk --release
copy build/app/outputs/flutter-apk/app-release.apk ..\helper-build\lizi-helper.apk
```

Java 源以 Flutter `android/` 为准；`work/helper-src` 仅对照，避免两份长期分叉（core 落地时拷一次）。

## 回滚

覆盖安装旧 Java APK；可删 Flutter store 文件。

## 子任务依赖

`core` 无依赖。其余依赖 core 的 Channel 与 store。不可四路同时改同一 `lib/` 与 `android/`。
