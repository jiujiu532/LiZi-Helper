# Research: 现有 Java helper 契约清单

- **Query**: Flutter 重写必须对齐的入口、存储、HTTP、定时、可替换面
- **Scope**: `work/helper-src` 只读盘点（2026-11-25）
- **Date**: 2026-11-25

包名 `com.lizi.helper`，标签「栗子助手」，versionName 1.0 / versionCode 1。无 XML layout，UI 全在 `MainActivity` 代码里。

## 类与入口

| 类 | 职责 | 入口 |
|---|---|---|
| `MainActivity` | 登录 UI、每日闹钟、打开即领 | `onCreate`、`onClick`；内部 `LoginThenClaim` / `LoginThenQuery` |
| `LoginClient` | 账密 → JWT | `login(email,pwd)`、`refresh(ctx)` |
| `RewardService` | 前台服务 + 静态领奖 | `onStartCommand`、`claim`、`queryOnly`、`parseJwtUserId` |
| `BootReceiver` | 开机 + 闹钟 | `onReceive` 无条件 `startForegroundService(RewardService)` |

内部类是为了规避 d8 对匿名 `this$0` 的 NPE，Flutter 重写后可丢。

## SharedPreferences `cfg`（MODE_PRIVATE）

| 键 | 含义 |
|---|---|
| `jwt` | 登录 JWT |
| `account` | 邮箱 |
| `password` | 明文密码 |
| `last_date` | `yyyy-MM-dd`，`markDone` 写入，**从未读取** |

覆盖安装必须能读到这份 `cfg`。Flutter 默认 `FlutterSharedPreferences` **不是** 这个文件，需要 Android 侧一次性迁移。

## HTTP（不得改）

Host `https://mh.lizimh.net`。超时 15s。JSON **顶层** `code` 为准。

### POST `/app/api/user/login`

- Header：`Content-Type: application/json`，`user-agent: Dart/3.5 (dart:io)`（缺 UA → CF 1010）
- Body：`{"email","pwd"}`，不是 `password`
- 成功：`code` 201 或 200，`data.token` 以 `eyJ` 开头；`data.id` 或 JWT payload `userId`
- 验证码：`captcha_id` / `captcha_type` → 提示不支持
- `authorization` 请求头：登录不需要；领奖用 **裸 JWT**（无 `Bearer`）

### GET `/app/api/ad/reward/progress?t=<unix_sec>`

- Header：`authorization: <jwt>`，同一 UA
- 成功顶层 `code` 200/201；`data.completed_count` / `daily_limit` / `reward_date` / `cooldown_until`（unix 秒）
- 401 → `LoginClient.refresh` 再试
- `reward_date != today` → 不领，提示稍后

### GET `/app/api/ad/reward/query?transId=<enc>&t=<unix_sec>`

- `transId` = `32hex_userId_millis`
- 最多 12 次；200 后等到 `cooldown_until+1s`
- `4006`：冷却中，重读 progress，**同一槽位重试**，不当作风控
- 其它非 200：停

## 定时 / 前台

- `AlarmManager.setRepeating` 下一 09:05，`INTERVAL_DAY`，PendingIntent requestCode 1001，action `com.lizi.helper.ALARM`
- 无 `SCHEDULE_EXACT_ALARM`（inexact）
- FGS type `dataSync`，通知 channel `reward`
- 打开 App：已有 jwt 或账密则立刻 `LoginThenClaim`

## 可丢 vs 必须保留行为

**必须保留**：HTTP 契约、顶层 code、transId、SP 键名（迁移）、包名、INTERNET/BOOT/FGS/通知权限、同一 keystore 才能覆盖安装。

**可替换**：四个 Java 文件、手写 LinearLayout、`build_helper.py` 的 javac/d8 链、写而不读的 `last_date` 语义。
