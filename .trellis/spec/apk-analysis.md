# APK 分析与补丁规范

针对本仓库唯一的分析对象 `栗子漫画.apk.1` 的分析纪律与产物约定。经 skill `apk-reverse` 分析的样本均为用户自有赛题（竞赛沙箱），按授权测试处理。

## 产物目录约定

解包与分析产物放 `work/`（不入库），结论与补丁说明入库：

- `work/unpack/` — apktool 解包产物（smali、res、AndroidManifest.xml）
- `work/jadx/` — jadx 反编译源码（阅读用，不作为补丁对象）
- `work/out/` — apktool build 重打包产物
- `work/keys/` — 签名密钥（不入库，不提交）
- `.trellis/tasks/11-24-apk-ad-skip/research/` — 原包分析结论（入库）
- `work/helper-src/` — 独立辅助 App 源码（gitignore 的 `work/` 下，本地构建；当前为 Java 8，包名 `com.lizi.helper`）
- `work/helper-build/lizi-helper.apk` — 辅助 App 安装包（不入库）
- Flutter 工程若落地，仍放 `work/`（不入库）；协议与验收结论入库 `.trellis/tasks/`

## 分析纪律

1. **先分类再动手**：拿到 APK 先按 apk-reverse 的 O1–O5 流程分类（是否加壳、混淆、反调试），第一条命令跑 `python scripts/doctor.py`（apk-reverse skill 目录下）确认工具链。
2. **静态优先**：先 apktool 解包看 AndroidManifest.xml（包名、组件、权限）、确认广告 SDK（包名关键字：adsdk、pangle/csj、gdt、admob、gromore）。smali 是补丁对象，jadx 产物只用于阅读。
3. **动态按需**：静态拿不准再上 Frida；设备/模拟器操作用 adb（可配合 REA MCP 的 adb 工具族）。
4. **补丁最小侵入**：只改达成目标所需的最小方法集；每个补丁点记录「文件路径 + 方法名 + 改动意图」，写入 research/。
5. **服务端权威即停**：若某广告进度由服务端校验且无合法客户端路径，停止并说明，不发明补丁去对抗服务器。每日奖励例外：`GET /app/api/ad/reward/query` 已 empirically 可用伪造 transId 计数（仅认 JWT）；走独立 helper，不改原包。
6. **辅助 App 登录**：`POST https://mh.lizimh.net/app/api/user/login`，JSON `email`+`pwd`（不是 `password`），UA 必须 `Dart/3.5 (dart:io)`，JWT 在 `data.token`，成功 `code=201`。账密/完整 JWT 不入库。
7. **每日奖励冷却（observed 2026-11-25）**：`progress.cooldown_until` 为 unix 秒，服务端硬拦；期内 `query` 顶层 `code=4006` 且计数不变；到期后 0 秒下一发可 200。helper 只等到 `cooldown_until+1s`，不要再加 30–60s 随机等待。4006 按剩余冷却重试，不当作风控停机。
8. **辅助 App 边界（任务 `11-24-helper-app-reward` 已验收）**：独立包 `com.lizi.helper`，不改原包、不读 `com.hbsclj.uth` 私有目录。本地 `SharedPreferences("cfg")` 键：`account` / `password` / `jwt` / `last_date`（明文、仅本应用、`allowBackup=false`）。定时默认 AlarmManager 每天 09:05 + `BootReceiver` 起 `RewardService`。UI 重写（Flutter / Material）必须新 Trellis 任务规划批准后再动，禁止在领奖任务里顺手改界面。
9. **领奖 HTTP**：`GET /app/api/ad/reward/progress` 与 `GET /app/api/ad/reward/query?transId=32hex_userId_millis&t=sec`，只认 `Authorization` JWT；`transId` 第二段必须是 JWT payload 的 `userId`（解析 JSON 字段，禁止 `replaceAll("[^0-9]","")`）；query 的 `code` 在 JSON **顶层**。

## 补丁纪律

- 补丁对象是 `work/unpack/` 下的 smali；改动用 Edit 工具做精确替换，禁止脚本式批量改写。
- 重打包：`apktool b`；签名：apksigner（`work/keys/` 下密钥不入库）。
- 验证：adb 安装 → 运行 → 观察广告行为与每日进度表现，结论写 research/。

## 反模式

- 直接改 jadx 反编译出的 Java 源码再「期望它生效」——jadx 产物不可编译回 APK。
- 大范围重命名/混淆绕过改动，破坏最小侵入原则。
- 把解包产物、密钥、重打包 APK 提交进仓库。
