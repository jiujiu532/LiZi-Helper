# 设计：栗子助手账密登录 + 稳定领奖

## 架构

独立 Android 应用 `com.lizi.helper`（覆盖现有 helper），纯 Java 8、无 Flutter、无第三方 SDK。

```
UI (MainActivity)
  ├─ 账号/密码 → LoginClient.login() → JWT
  ├─ SharedPreferences cfg：account, password, jwt
  └─ RewardService.claim(jwt)
        ├─ GET /app/api/ad/reward/progress
        └─ GET /app/api/ad/reward/query?transId=32hex_userId_ms&t=sec
```

不读原包私有目录。网络直连 `https://mh.lizimh.net`。

## 边界

| 模块 | 职责 | 不做什么 |
|---|---|---|
| `LoginClient` | 登录探针契约的唯一实现：请求/响应解析、JWT 抽取 | 不领奖 |
| `RewardService` | progress/query 循环、冷却、日志 | 不登录；不解析错误密码 |
| `MainActivity` | 输入、状态文本、触发登录/领奖 | 不写 HTTP 细节 |
| `BootReceiver` | 开机/闹钟起 Service | 不改协议 |

## 登录契约（待探针锁定）

静态已知：

- Path：`GET 或 POST https://mh.lizimh.net/app/api/user/login`（方法 unknown）
- 邻接：`register`、`info`、`v2/user/code/*`、`captcha_id`
- 成功后 JWT 形态已 observed：HS512，payload `{userId}`，App 存 `flutter.auth`

探针（实现第一步，写入 `research/login-probe.md`）：

1. 对 `POST`/`GET` × JSON body `{account,password}` / `{email,password}` / `{username,password}` / form 做最小矩阵，对照真实账号。
2. 记录请求是否需要 `lzsign`、`t`、自定义头。奖励接口已证明无 lzsign 也可 200，**不假设**登录同样。
3. 若响应要求 captcha：记下字段与图片 URL，再加最小验证码步骤；未出现则 MVP 不含验证码 UI。

JWT 抽取：响应 JSON 中常见键 `token` / `data.token` / `data.auth` / 顶层字符串；以 `eyJ` 开头为准。随后 `GET /app/api/user/info` 带 `authorization` 校验。

## 领奖契约（已验收，必须对齐）

见 `11-24-apk-ad-skip/research/dynamic-experiments.md` 实验 5 与 `work/auto_reward.py`。

现有 helper 缺陷（必须修）：

1. `jnum`/`jstr` 对 query 响应 `{"code":200}` unwrap 后没有 `data` 时虽回顶层，但 progress 的 `code` 若被误读到 data 内会错；query 的 `code` 在顶层，`unwrap` 无 data 时 OK。进度循环里 `long code = jnum(r, "code")` 若 query 成功带 data 对象会读不到顶层 code → 用未 unwrap 的顶层 `code`。
2. `userId(jwt)` 剥除非数字，改为解析 payload JSON 的 `userId`。
3. transId 时间用 `System.currentTimeMillis()`。
4. 冷却：`cooldown_until` 为 unix 秒；期内 query 为 `code=4006`（计数不变），到期 0 秒即可下一发（observed 2026-11-25）。helper 只 sleep `(cu-now+1)*1000`；冷却已过不加 30–60s 随机等待；4006 按剩余冷却重试。

## 存储

`SharedPreferences("cfg")`：

- `account`、`password`、`jwt`、`last_date`

权限：仅本应用。不 backup。

JWT 401/过期：用保存的账密静默 `LoginClient.login()` 一次，失败则停并提示。

## 构建

沿用现有：javac `--release 8`、d8 min-api 24、aapt/zipalign/apksigner（`D:\APP\Work\Android-Tools`）。匿名内部类规避 d8 NPE：继续具名静态类或 Activity 实现 listener。

产物：`work/helper-build/lizi-helper.apk`。

## 验证

MuMu `127.0.0.1:7555` 安装 helper（可不装原包）。用用户提供的测试账号登录 → 看 progress。若当日已满，AC2 以「今日已完成 x/y」为准，不强制再造 0/3 账号（可在 notes 标明）。

## 回滚

覆盖安装旧 `lizi-helper.apk`；SP 清数据。不改原包故无需还原漫画 App。
