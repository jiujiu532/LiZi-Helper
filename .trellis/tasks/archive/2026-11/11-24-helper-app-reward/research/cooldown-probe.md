# 服务端冷却最短间隔（2026-11-25）

账号仅作标识，不写密码、不写完整 JWT。探针走 `GET /app/api/ad/reward/query` + `progress`，UA `Dart/3.5 (dart:io)`。

| 项 | 值 | 标签 |
|---|---|---|
| email | `test-a@example.com` | observed |
| userId | `27540xx` | observed |
| 起始进度 | `completed_count=0` / `daily_limit=3` | observed |
| Q1 | HTTP 200 / `code=200` → 1/3，`cooldown_until` ≈ now+59s | observed |
| 冷却内立刻 Q2 | 一次 SSL EOF；重试 HTTP 400 / `code=4006`，计数仍 1 | observed |
| `cd_in≈2s` 再 Q | 仍 `code=4006`，计数仍 1 | observed |
| `cd_in<=0` 立刻 Q | HTTP 200 / `code=200` → 2/3，新冷却 ≈56s | observed |
| 2/3 后立刻 Q3 | `code=4006`，计数仍 2 | observed |
| 再等到 `cd_in=0` 打第 3 发 | HTTP 200 / `code=200` → 3/3，`remaining_count=0`，`minutes=30`，新 `cd_in≈59s` | observed |

## 结论

- 冷却是**服务端硬拦**，不是客户端写死 60s。期内 query 返回顶层 `code=4006`，`completed_count` 不变。
- `progress.cooldown_until`（unix 秒）到期后 **0 秒即可下一发**；不必再加 30–60s 随机等待。
- 服务端给出的间隔约 **56–59s**（本轮三次成功后的冷却分别为 ~59 / ~56 / ~59）。
- helper 原先 `cu-now+2` 缓冲可用；query 后固定 3s、以及冷却已过后的 30–60s `Random` sleep 只会拖慢，可去掉。
- 提前打到 4006 时应按剩余冷却重试，不应当作风控停机。

理论最快：3 次 query + 2 段服务端冷却 ≈ **2 分钟内**（与 11-24 新号验收同量级，但去掉客户端额外等待后更贴服务端下限）。
