# 辅助 App：账密换 JWT 并稳定领取每日广告奖励

## Goal

在非 root 真机上，用户打开独立辅助 App「栗子助手」，输入漫画账号和密码即可登录拿到 JWT，并自动把当日广告任务刷到 `daily_limit`（通常 3/3）。不改原包、不依赖 adb/root 读 SharedPreferences。

用户价值：赛方要求非 root 环境自动领奖；原包 SecShell 无法 apktool 注入，因此领奖必须落在外部 helper。

## Background（已确认）

- 原任务 `11-24-apk-ad-skip`：C2 脚本 `work/auto_reward.py` 已验收伪造 `GET /app/api/ad/reward/query` 可计数；query **只认** `Authorization` JWT + transId 第二段=`userId`；lzsign 对该端点未生效。
- 原包 C1/C3 注入失败（壳校验 APK 结构，不校验签名值）。本任务不继续改原包。
- 现有 helper：`work/helper-src/` 包名 `com.lizi.helper`，已能粘贴 JWT 后走 progress/query；**没有**账密登录。产物 `work/helper-build/lizi-helper.apk`。
- AOT 字符串（`work/libapp-strings.txt`，observed）：`app/api/user/login`、`app/api/user/register`、`app/api/user/info`、`app/api/v2/user/code/{reg,verify,refound}`、`captcha_id` / `captcha_type`。登录请求体字段名与是否强制验证码 = **unknown**，实现第一步必须探针，禁止臆造字段。
- 主 API host：`https://mh.lizimh.net`。UA 可继续用 `Dart/3.5 (dart:io)`。
- 约束：不部署 Docker；不 push 远程；不全局安装软件（复用现有 javac/d8/apksigner 工具链）。

## Requirements

- R1 登录：辅助 App 提供账号、密码输入；调用官方登录接口换 JWT；失败给出可读错误（账号错 / 需验证码 / 网络失败）。
- R2 持久化：登录成功后保存 JWT（及账号，便于重登）；下次打开若 JWT 仍有效则直接领奖，无需再输密码。密码是否落盘见 Key Decisions。
- R3 领奖：登录后或打开 App 时自动跑与 `auto_reward.py` 等价的逻辑：查 `progress` → 等到 `cooldown_until` → 伪造 `query` 直到 `completed_count >= daily_limit` 或异常停。
- R4 非 root：全程只用 helper 自己的网络与本地存储；禁止 su、禁止读 `com.hbsclj.uth` 私有目录。
- R5 可构建：在现有 Windows 工具链下能打出可安装 APK，安装到 MuMu `127.0.0.1:7555` 验证。
- R6 可观测：界面或 logcat 标签 `LiziHelper` 显示登录结果、每次 query 的 code、最终进度 x/y。

## Acceptance Criteria

- [x] AC1 用账密（不粘贴 JWT）能登录，界面出现已保存的 JWT 前缀或 userId。
- [x] AC2 同一进程内登录成功后自动领奖；进度接口显示达到当日上限（或今日已满的明确提示）。新号 0/3→3/3 约 2 分钟（三次 query + 两次 60s 冷却），服务端 progress `completed_count=3`。
- [x] AC3 杀掉 App 再打开：不重新输入密码（JWT 未过期时）仍能查进度并在未满时继续领。
- [x] AC4 错误密码：HTTP 400 / `msg=密码错误`，无 token（observed）。App 展示 `登录失败: ` + 服务端 msg。
- [x] AC5 设备未 root、未装原包也能完成 AC1–AC2（只需网络）。真机验收为模拟器上手动输入账密，helper 不读原包私有目录。
- [x] AC6 产物：`work/helper-build/lizi-helper.apk`（`work/` gitignore，本地留存）。任务文档入库 commit。

## Out of Scope

- 修改 / 重打包原包 `com.hbsclj.uth`、广告画面跳过、Frida、MITM 常驻。
- 注册新账号、短信验证码注册、找回密码（`code/reg` 等仅当登录探针证明必须时再升范围）。
- 多账号切换 UI、云同步、加固 helper。
- 在原漫画 App 内自动弹出/跳过广告。

## Key Decisions

- D1 密码落盘：保存账号 + 密码到 helper 私有 SharedPreferences（明文，仅本应用可读），JWT 失效时自动重登。权衡：丢手机有账密风险，但赛用辅助、且「打开即领」需要静默重登。
- D2 登录契约 **已锁定（observed）**：`POST /app/api/user/login` JSON `email`+`pwd`，JWT=`data.token`，成功 `code=201`；无 lzsign；本次无 captcha。出现 `captcha_id` 时提示不支持，不硬打。
- D3 领奖协议对齐已验收的 C2：不发明 progress 伪造；query 失败即停。
- D4 继续包名 `com.lizi.helper`、覆盖安装现有 helper。

## Risks / Deferred

- 登录可能强制 captcha 或设备指纹；探针后若无法用纯 HTTP 完成，在 research 记录并降级为「账密 + 一次验证码」。
- `RewardService.userId()` 用 `replaceAll("[^0-9]","")` 解析 JWT，可能误伤；实现时改为 JSON `userId` 字段。
- query 响应 `code` 在顶层，现有 `jnum` 会 unwrap 到 `data` 导致读错；必须修。
- transId 毫秒戳现用 `epochSec()*1000`，应改为 `currentTimeMillis`。
