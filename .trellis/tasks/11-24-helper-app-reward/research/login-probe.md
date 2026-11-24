# Research: 官方登录 HTTP 契约

- **Query**: 锁定 `https://mh.lizimh.net` 账密换 JWT 的 method/path/headers/body
- **Scope**: mixed（AOT 路径字符串 + 本机 HTTP 探针）
- **Date**: 2026-11-24

探针脚本：`.trellis/tasks/11-24-helper-app-reward/research/probe_login.py`  
凭据：环境变量 `LIZI_ACCOUNT` / `LIZI_PASSWORD`（本文件不写密码、不写完整 JWT）。

## Findings

### Working combo（observed）

| 项 | 值 |
|---|---|
| method | `POST` |
| path | `/app/api/user/login`（无尾斜杠） |
| URL | `https://mh.lizimh.net/app/api/user/login` |
| Content-Type | `application/json` |
| body 字段 | `email` + `pwd`（不是 `password` / `passwd` / `account`） |
| User-Agent | `Dart/3.5 (dart:io)` **必带** |
| authorization | 不需要（空头也可） |
| query `t=` | 不需要（带 unix 秒也可） |
| `lzsign` | 不需要（带假 lzsign 仍成功） |
| captcha | 本探针未出现（无 `captcha_id` / 滑块字段） |

成功响应（observed）：

- HTTP **200**
- JSON 顶层：`code`, `data`, `msg`
- `code` = **201**
- `msg` = `Success`
- JWT 路径：**`data.token`**（字符串，`eyJ` 开头，本样本长度 148）
- `data.id` = **2746230**（与 JWT payload `userId` 一致，HS512 `{userId}`）
- 同层其它键：`data.email`, `data.nickname`, `data.qq`, `data.group_id`, `data.group_name`, `data.vip_expire_at`, `data.likes`

Helper 抽取：`JSONObject.getJSONObject("data").getString("token")`，以 `eyJ` 校验。

### Matrix（probe_login.py）

矩阵：POST/GET × 两 path × json/form × 7 组字段 × `t` 开/关 × 空 authorization 开/关。  
遇到 JWT 即停。实际停在第 17 次。

| n | method | path | ct | fields | http | JSON code | keys | msg | 标签 |
|---|---|---|---|---|---|---|---|---|---|
| 16 | POST | `/app/api/user/login` | json 或后续同形态 | `email+password` 及矩阵前几组（`password` 字段名） | 400 | 400 | `code,data,msg` | 请求参数解析失败 | observed |
| 1 | POST | `/app/api/user/login` | `application/json` | **`email+pwd`**，无 `t`，无 auth | 200 | 201 | 见上，含 `data.token` | Success | observed |

矩阵在 JWT 出现后未再打完 GET/form/尾斜杠；下列为停表后的对照探针。

### Follow-up variants（observed）

| 变体 | HTTP | JSON code | msg / 其它 | JWT |
|---|---|---|---|---|
| POST json `email+password` | 400 | 400 | 请求参数解析失败 | 无 |
| POST json `account+pwd` | 400 | 400 | 请求参数解析失败 | 无 |
| POST form-urlencoded `email+pwd` | 400 | 400 | 请求参数解析失败 | 无 |
| POST json `email+pwd` + `?t=<unix>` | 200 | 201 | Success | `data.token` |
| POST json `email+pwd` + `authorization:` 空 | 200 | 201 | Success | `data.token` |
| POST json `email+pwd` + dummy `lzsign` query | 200 | 201 | Success | `data.token` |
| POST json `email+pwd` **无 User-Agent** | **403** | — | Cloudflare `error code: 1010`，body text/plain | 无 |
| POST `/app/api/user/login/`（尾斜杠） | **307** | — | `Location: /app/api/user/login`（相对路径） | 无（未自动跟） |
| GET `/app/api/user/login` 无 body | **404** | — | 空 body，`text/plain` | 无 |
| GET query `email+pwd` | 404 | — | 空 body | 无 |
| POST json `email` + 错误 `pwd` | 400 | 400 | **密码错误** | 无 |
| GET `/app/api/user/info` 无 auth | 401 | 401 | **无权限** | 无 |
| OPTIONS `/app/api/user/login` | 204 | — | `access-control-allow-methods: POST,GET,OPTIONS,DELETE,PUT` | 无 |

响应头共性（成功/业务错误 JSON）：`content-type: application/json; charset=utf-8`，`server: cloudflare`。

### lzsign / captcha

| 项 | 结论 | 标签 |
|---|---|---|
| 登录是否要求 `lzsign` | **否**。无签名成功；假 lzsign 仍 `code=201` | observed |
| 登录是否要求 captcha | **本账号本次未要求**。成功与「密码错误」均无 `captcha_id`/`captcha_type` | observed |
| AOT 仍有 captcha 字符串 | `captcha_id` / `captcha_type` / `captcha-image-` / `captcha-drag-handle` 存在于 `work/libapp-strings.txt` | observed（静态） |
| 何时弹 captcha | unknown（可能注册、失败次数、风控） | unknown |

### Error codes（observed）

| HTTP | JSON `code` | `msg` | 含义 |
|---|---|---|---|
| 200 | 201 | Success | 登录成功，JWT 在 `data.token` |
| 400 | 400 | 请求参数解析失败 | body 不是 JSON，或字段名不是 `email`+`pwd` |
| 400 | 400 | 密码错误 | 字段对、密码错 |
| 401 | 401 | 无权限 | `/user/info` 无 JWT（错误形态对照） |
| 403 | — | Cloudflare 1010 | 缺 Dart UA（或被当 bot） |
| 404 | — | 空 | GET 打 login（CORS Allow 虽含 GET，业务仍 404） |
| 307 | — | Location 去尾斜杠 | 不要用 `/login/` |

邮箱不存在是否同一 400，本轮未测 → unknown。

### Files Found

| File Path | Description |
|---|---|
| `.trellis/tasks/11-24-helper-app-reward/research/probe_login.py` | 矩阵探针 |
| `work/libapp-strings.txt` | AOT：`app/api/user/login`、`email`、`pwd` 邻接 `new_pwd`/`old_pwd` |
| `work/auto_reward.py` | 奖励侧 host/UA/JWT payload 已验收 |
| `.trellis/tasks/11-24-apk-ad-skip/research/dynamic-experiments.md` | JWT HS512 `{userId}`、host `mh.lizimh.net` |

### Code Patterns

奖励接口（已确认，对照用）：`GET` + header `authorization: <JWT>` + `user-agent: Dart/3.5 (dart:io)`，lzsign 非必须。  
登录不同：**必须 POST JSON**，密码键是 **`pwd`**。

AOT 静态旁证（inferred，非本探针）：`new_pwd`/`old_pwd` 与改密字段同名风格，登录用 `pwd` 与之一致。

### Related Specs

- `.trellis/tasks/11-24-helper-app-reward/design.md` — 登录契约待探针；本文件即锁定结果
- `.trellis/tasks/11-24-helper-app-reward/prd.md` — R1 账密换 JWT

## Caveats / Not Found

- 矩阵按「见到 `eyJ` 即停」，GET/form 由 follow-up 补全，不是 112 格全表。
- urllib 默认不跟随 POST 的 307；尾斜杠未验证自动跳转后是否仍成功（inferred：应 POST 到无斜杠 URL）。
- Cloudflare 对非 Dart UA 返回 1010；其它 UA 是否放行 unknown。
- 验证码触发条件 unknown；实现侧需能识别响应里出现 `captcha_id` 时不要当普通密码错误。
- MITM 历史 dump（`work/mitm-flows*`）**没有** `/app/api/user/login` 样本；契约以本探针为准。
- 未把密码或完整 JWT 写入本文件。userId **2746230** 可记录。
