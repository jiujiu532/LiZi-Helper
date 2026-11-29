# 执行计划：helper Flutter 范围 C

## 顺序（同一工程，禁止并行改 lib）

1. [ ] **core** — `flutter create` 于 `work/lizi_helper`，applicationId `com.lizi.helper`，minSdk 24，签名 keystore。把 `LoginClient`/`RewardService` 拷进 `android/`，MethodChannel + EventChannel，单账号 store，迁移 `cfg`，Material 3 首页手动领取/查询。**不**用 Dart `http` 重写协议。
2. [ ] **schedule** — 方案 B 默认关；Kotlin 精确闹钟；开机恢复；取消 PI 1001；到点 FGS 跑 claim。
3. [ ] **accounts** — 多账号 CRUD、当前账号、串行领取全部。
4. [ ] **history** — 会话写入 + 14 天图。
5. [ ] **io** — JSON 导入导出（文件选择器）。
6. [ ] **父任务集成验收** AC1–AC9。

## 校验

```text
flutter analyze
flutter test
flutter build apk --release
adb devices
adb install -r work/helper-build/lizi-helper.apk
adb logcat -s LiziHelper:I
```

协议对照：归档 `11-24-helper-app-reward/research/login-probe.md` 与 `cooldown-probe.md`。

## 风险文件

- `work/lizi_helper/lib/**`
- `work/lizi_helper/android/**`
- 不改 `栗子漫画.apk.1`、不改原包解包。

禁止提交：账号、密码、完整 JWT、导出的 JSON、`key.properties`、keystore。

## 回滚

删 `work/lizi_helper`；重装旧 Java APK。

## 并行（仅规划期 / 非改 lib）

- 已完成：Java 清单、定时结论、Dart vs Java。
- start 之后：每次只 `start` **一个 child**，派一个 `trellis-implement`。不要四个 implement 同时写。

## start 前

- [x] 父 `prd.md` / `design.md` / `implement.md`
- [ ] 子任务目录与各自 PRD
- [ ] 父 `implement.jsonl` / `check.jsonl` 非空
- [ ] 用户批准本规划摘要
