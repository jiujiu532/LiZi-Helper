# Research: 领奖 HTTP 留 Java 还是迁 Dart

- **Query**: Flutter UI 后，登录/领奖循环继续走 `work/helper-src` Java（`LoginClient` / `RewardService`）还是 port 到 Dart `http`？推荐一条。
- **Scope**: mixed（现 Java 实现 + 登录/冷却契约 + Dart `http` 包约束）
- **Date**: 2026-11-25

## Findings

### Files Found

| File Path | Description |
|---|---|
| `work/helper-src/java/com/lizi/helper/LoginClient.java` | POST login；UA `Dart/3.5 (dart:io)`；`data.token`；captcha 探测停 |
| `work/helper-src/java/com/lizi/helper/RewardService.java` | progress/query、顶层 `code`、JWT `userId`、冷却 sleep、401 重登、FGS |
| `work/helper-src/java/com/lizi/helper/MainActivity.java` | SP `cfg`：`account`/`password`/`jwt`/`last_date`；UI 触发 claim/query |
| `.trellis/spec/apk-analysis.md` | 协议与 helper 边界 |
| `.trellis/tasks/archive/2026-11/11-24-helper-app-reward/research/login-probe.md` | 登录矩阵 observed |
| `.trellis/tasks/archive/2026-11/11-24-helper-app-reward/research/cooldown-probe.md` | 4006 / `cooldown_until` |
| `.trellis/tasks/archive/2026-11/11-24-helper-app-reward/design.md` | 模块边界：LoginClient 不领奖，RewardService 不登录 |

### Java HTTP surface (observed, must not change protocol)

登录（`LoginClient` + `login-probe.md`）：

- `POST https://mh.lizimh.net/app/api/user/login`
- JSON `{"email","pwd"}`（不是 `password`）
- Header `user-agent: Dart/3.5 (dart:io)` **必带**（无 UA → Cloudflare 1010 / HTTP 403）
- 成功：HTTP 200、顶层 `code=201`、`data.token` 以 `eyJ` 开头
- 错密：HTTP 400、`msg=密码错误`
- 尾斜杠 307；GET 404；form-urlencoded 400
- captcha 字段出现则提示不支持，不硬打

领奖（`RewardService` + `apk-analysis.md`）：

- `GET /app/api/ad/reward/progress?t=unix`
- `GET /app/api/ad/reward/query?transId=32hex_userId_millis&t=unix`
- 只认 `authorization` JWT；`transId` 第二段 = JWT payload JSON `userId`（禁止 `replaceAll("[^0-9]")`）
- query 的 `code` 在 JSON **顶层**
- 冷却：`progress.cooldown_until` unix 秒；期内 query `code=4006` 计数不变；到期 0 秒可下一发；helper `sleep (cu-now+1)s`
- 401：`LoginClient.refresh` 用 SP 账密重登一次
- 上限约 12 次 query；满则写 `last_date`

存储：`SharedPreferences("cfg")`，`allowBackup=false`。账密明文仅本应用。

进程：`ClaimTask` 在 **Service 工作线程** 上 `Thread.sleep` 约 2 分钟；FGS 通知「正在领取每日奖励」。

### Dart port would need

`http` 1.6.0（Dart `^3.4.0`，与 3.14 兼容）：`IOClient`/`HttpClient` 可设 UA。**必须**把 UA 固定为字面量 `Dart/3.5 (dart:io)`，即使 SDK 是 Dart 3.14——探针证明 Cloudflare 认该串；`dart:io` 默认 UA 会变成当前 SDK 版本，**会偏协议**。

还要复刻：顶层 `code`、JWT payload `userId`、`transId`、4006 重试、401 重登、不跟 307 尾斜杠、15s 超时、`instanceFollowRedirects=false`（Java 已关重定向）。

调度：若用 `android_alarm_manager_plus` isolate 或 WorkManager dispatcher，Dart HTTP 可在回调里跑，但仍需 FGS/`FlutterEngine` 保活 2 分钟 sleep，否则 Doze 会冻 isolate。plus 回调与 UI isolate **不共享内存**，SP/安全存储要在回调 isolate 再读。

### Keep Java via MethodChannel — what exists

`RewardService.claim` / `queryOnly` / `LoginClient.login` 已是静态入口，不依赖 `MainActivity` 布局。Flutter 只替换 UI：

- `loginAndClaim(email, pwd)`
- `claimNow()`
- `queryProgress()`
- `schedule*` / `cancel`（见 `flutter-scheduling.md`）

Java 继续写同一 `cfg` SP。Flutter 可用 `shared_preferences` 读状态，但键必须对齐 `cfg` / `account` / `password` / `jwt` / `last_date`（默认 Flutter 插件前缀 `flutter.` 会**写到另一文件**，需自定义或只走 channel）。

覆盖安装：现包名 `com.lizi.helper`；若 Flutter 工程继续该 applicationId，SP 可保留。Java 源仍在 `work/helper-src` 时，需把同样 `.java` 拷进 Flutter `android/app/src/main/java/com/lizi/helper/` 或 module 依赖——当前无 Flutter 工程，这是落地路径而非已存在结构。

### Comparison

| 维度 | 留 Java `LoginClient`+`RewardService` | Port 到 Dart `http` |
|---|---|---|
| HTTP 契约 | 已验收字节级（UA、顶层 code、userId、冷却） | 须逐项复测；默认 UA 会破坏登录 |
| 冷却 2 min | 已在 FGS 线程 sleep | 须另起 FGS 或前台 isolate，工作量重复 |
| 401 重登 | `refresh(ctx)` 已写 SP | 要在 Dart 再实现同一 SP/安全存储 |
| Flutter 定时插件 | 回调 isolate **调不到** Java 静态方法，除非回调 `startService` 或 channel（后台无 UI engine 时 channel 需单独注册） | 与 plus/WorkManager Dart 回调同语言 |
| 测试面 | 11-24 新号 0/3→3/3 已过 | 新号额度/冷却须再验一遍 |
| 包体积/工程 | Flutter embedding + 保留 4 个 Java 类 | 可删 Java HTTP；调度仍可能要 Java Alarm/FGS |
| 风险 | UI/SP 键前缀不一致导致「以为没登录」 | 静默改 UA、跟重定向、读 `data.code` |

`design.md` 边界：LoginClient 不领奖、RewardService 不解析错密。Port 时仍应保持同一切分，避免 Flutter widget 里塞 query 循环。

### Related Specs

- `.trellis/spec/apk-analysis.md` §6–9
- 归档 `11-24-helper-app-reward`（协议冻结）

## Recommendation

**保留 Java `LoginClient` / `RewardService`，Flutter 只做 UI + 定时配置，经 MethodChannel（及闹钟）启动现有 FGS。**

依据（observed，非风格偏好）：

1. 协议已验收且本任务约束「Must not change HTTP」；Java 是该契约的唯一实现。
2. 2 分钟冷却循环已经绑在 `RewardService` FGS 上；Dart 重写仍要同等前台服务，省不掉原生层。
3. 定时插件若选 plus，回调里 `startForegroundService(RewardService)` 即可复用 claim，不必在 isolate 重写 HTTP。
4. Dart `http` 可用，但 UA 必须继续伪装 `Dart/3.5 (dart:io)`；漏改即 Cloudflare 1010。把已过验收的客户端换成「同协议另一实现」会扩大回归面。

Dart 重写的合理触发（当前**未**满足）：Java FGS 在 target 34+ 被系统拒绝且无法用 exact-alarm 豁免启动；或彻底去掉 Service、改用短请求+多次 exact alarm（与 56s 冷却、精确权限、OEM 相冲突，见 `flutter-scheduling.md`）。

## Caveats / Not Found

- 无现成 Flutter `android/` 工程，channel 方法表尚未编码。
- `shared_preferences` 默认文件名与 `cfg` 不同：未实测混用。
- 未测从 `android_alarm_manager_plus` isolate `startForegroundService` 是否仍落在 FGS 后台启动豁免内（取决于该 isolate 是否由 exact alarm 唤醒）。
- 凭据与完整 JWT 不在本文。
