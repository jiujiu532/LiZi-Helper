# 辅助 App Flutter 美化（范围 C）

## Goal

用 Flutter 重写独立助手 `com.lizi.helper`：成熟安卓 App 观感、可配置定时（方案 B）、多账号、领取历史与图表、本地 JSON 导入导出。登录与每日广告奖励协议与已验收 Java helper 完全一致。

用户价值：领奖链路已通；这一版把「能看、能管多个号、能设点、能备份、能看历史」一次做完。

## Background（已确认）

- 前任务 `11-24-helper-app-reward` 已归档：账密换 JWT、新号 0/3→3/3、冷却期内 query `code=4006`、到期 0 秒可打。
- 现实现：`work/helper-src/` Java 8，产物 `work/helper-build/lizi-helper.apk`。
- 协议不得改：见 `.trellis/spec/apk-analysis.md` 与 `research/java-inventory.md`。
- 存储现状：单文件 `SharedPreferences("cfg")` 键 `account` / `password` / `jwt` / `last_date`。
- 现定时：每天 09:05 inexact Alarm + BootReceiver + FGS。用户选定方案 **B**：默认关。
- 用户选定 MVP **C**（2026-11-25）：单账号美化不够，本任务包含多账号、历史图、本地 JSON。
- 环境：Flutter 3.50.1 / Dart 3.14 / Android SDK 36。
- 约束：不改原包；不 root；账密与完整 JWT 不入库；不 push；不 Docker。

## Requirements

- R1 覆盖安装：`applicationId`/`package` 仍 `com.lizi.helper`；同一 `work/lizi-test.keystore` 签名。升级后读取旧 `cfg` 迁成默认账号，并**取消** Java 留下的 09:05 闹钟（方案 B 默认关）。
- R2 登录与领奖：继续用 Java `LoginClient` / `RewardService`（拷进 Flutter `android/`）。Flutter 只传账密/JWT 并收进度事件。协议字段不得改。出现 captcha 提示不支持。
- R3 主界面（Material 3）：当前账号（邮箱可打码）、userId、今日 x/y、冷却剩余、上次结果；「立即领取」「查询进度」；加载/空/错误态。完整 JWT 不大字常驻（可复制前缀）。
- R4 定时（方案 B）：默认关。可开「每天 HH:MM」或「每隔 N 分钟」（N 下限 30）。开机恢复。无精确闹钟权限则降级并提示。到点用前台任务跑完领奖循环（约 2 分钟），不把循环交给 15min WorkManager。
- R5 多账号：可增删改账号；列表切换当前账号；密码仍只存本应用私有存储。定时触发时**按列表顺序逐个领取**（各号冷却独立）；主界面「立即领取」只打当前账号。
- R6 历史与图表：每次领取会话落本地（时间、账号 id、起止进度、每次 query code、成功/失败）。主界面或历史页展示按日成功次数柱状/折线（最近 14 天）。无数据时空态。
- R7 本地 JSON：导出/导入账号列表（含密码，导出前警告）与历史记录；文件由用户选路径；导入合并策略：同 email 覆盖 token/密码，历史按 id 去重追加。JSON **不**进 git。
- R8 构建：Flutter 工程在 `work/lizi_helper/`（gitignore）。`flutter build apk` 输出复制到 `work/helper-build/lizi-helper.apk`。logcat 标签 `LiziHelper`。

## Acceptance Criteria

- [ ] AC1 覆盖安装：旧 `cfg` 账密成为账号列表中的一条；打开无需重输即可查进度；09:05 不再自动跑，除非用户新开定时。
- [ ] AC2 错误密码：界面展示服务端 `msg`，该账号无新 token。
- [ ] AC3 当前账号能领到当日上限或「今日已完成 x/y」；4006 等待、到期即打下发。
- [ ] AC4 两个以上账号保存后，定时（或调试用的「领取全部」）按顺序领；切换当前账号后主界面进度对应该号。
- [ ] AC5 完成至少一次领取后历史列表有记录，图表有对应日期的柱/点。
- [ ] AC6 导出 JSON 再清空数据再导入：账号与历史恢复；仓库 `git status` 无账密/完整 JWT/该 JSON。
- [ ] AC7 定时默认关；打开每天时刻后至少能验证一次触发（模拟器改时间或临时短延迟调试开关，调试开关不进正式默认）。
- [ ] AC8 主界面为 Material 3 产品页（进度卡、账号切换、主题跟随系统），不是 LinearLayout 堆按钮。
- [ ] AC9 产物 `work/helper-build/lizi-helper.apk` 可安装；任务文档入库。

## Out of Scope

- 改原包、去广告画面、Frida、MITM。
- 注册 / 验证码打码。
- 云同步、加固、上架。
- Windows/iOS 桌面端。
- 服务端权威以外的「加速冷却」。

## Key Decisions

- D1 Flutter 3.50 官方 Android 工程，`work/lizi_helper/`，minSdk 24，包名 `com.lizi.helper`。
- D2 定时方案 B，默认关；每日钟点用精确闹钟唤醒已有 Java `RewardService` FGS；冷却仍在 Service 内 sleep（`research/flutter-scheduling.md`）。
- D3 协议：保留已验收的 Java `LoginClient` / `RewardService`，Flutter 经 MethodChannel 调用；不另写 Dart HTTP（`research/keep-java-vs-dart.md`）。UA 必须仍是字面量 `Dart/3.5 (dart:io)`。
- D4 密码仍落盘，仅本应用；多账号文件加密不做（赛用辅助，KISS）。
- D5 覆盖安装取消旧 09:05 PendingIntent requestCode 1001。
- D6 定时/一键全部：账号顺序串行领取；手动主按钮只领当前号。
- D7 图表用 `fl_chart`；历史只存本地。
- D8 JSON 导入导出走系统文件选择器；格式在 `design.md` 冻结。
- D9 父任务只做集成验收；实现按子任务顺序：core → schedule → accounts → history → io。
- D10 多账号名单与历史存在 Flutter 本地 JSON；每次领取把**当前号**的 email/pwd/jwt 交给 Java。Java `cfg` 仅作覆盖安装迁移源与 Java 侧重登备份，不是多账号权威存储。

## Risks / Deferred

- 精确闹钟权限与 MuMu 后台。验收：设置后至少触发一次 + UI 写明限制。
- 多账号串行领取总时长 ≈ 账号数 × 2 分钟，FGS 必须撑住。
- Flutter 默认 SharedPreferences 不是 Java `cfg`，必须写一次性迁移。
- 子任务依赖链：后四个都依赖 core 的存储与领奖 API，不能真正并行改同一 `lib/`。

## Task map（parent / children）

| 子任务 | 可独立验收 |
|---|---|
| `helper-ui-core` | Flutter 工程、拷入 Java 领奖、Channel、单账号 UI、迁移 `cfg`、手动领奖 |
| `helper-ui-schedule` | 方案 B 定时 + 开机恢复 + 取消旧 09:05 |
| `helper-ui-accounts` | 多账号 CRUD、切换、串行领取全部 |
| `helper-ui-history` | 会话落库 + 14 天图 |
| `helper-ui-io` | JSON 导入导出 |

交叉验收：父任务 AC1–AC9 在全部 child 完成后跑一遍。
