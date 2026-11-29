# Flutter 工程与单账号领奖

## Goal

在 `work/lizi_helper/` 建 Flutter 3.50 Android 工程（包名 `com.lizi.helper`），拷入已验收的 Java `LoginClient`/`RewardService`，经 Channel 给 Material 3 首页做单账号手动领取，并迁移 Java `cfg`。

依赖：无。后续 child 都依赖本任务的 store 与 MethodChannel。

## Requirements

- R1 `flutter create`，applicationId `com.lizi.helper`，minSdk 24，签名指向现有 `work/lizi-test.keystore`。
- R2 拷贝 Java 领奖类进 Flutter `android/`，Channel 对齐 `research/java-inventory.md`；禁止 Dart 另写 HTTP。
- R3 首次启动迁移 `SharedPreferences("cfg")` 为一条账号。
- R4 首页：进度、冷却、登录表单、立即领取、查询进度；完整 JWT 不大字展示。
- R5 `flutter analyze` 无 error；能 `flutter build apk`。

## Acceptance Criteria

- [x] AC1 覆盖安装后旧账密可查进度（JWT 有效或自动重登）。
- [x] AC2 错误密码展示服务端 msg。
- [x] AC3 当前账号能领满或显示今日已完成 x/y。
- [x] AC4 产物可安装 APK 到 `lizi_helper/build/app/outputs/apk/release/app-release.apk`（原 helper-build 死链已删）。

## Out of Scope

定时、多账号、历史图、JSON 导入导出（后续 child）。

## Notes

父设计：`.trellis/tasks/11-25-helper-app-ui/design.md`。
