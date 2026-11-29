# 同 IP 多账号并发 query（2026-11-26）

用户自己的号。探针 UA `Dart/3.5 (dart:io)`。本文件不写密码、不写完整 JWT。

脚本：`research/probe_concurrency.py`。本轮实际用内联 Python 复跑（登录字段 `email`+`pwd`，邮箱补 `@qq.com`）。

## 登录（逐个，密码用户提供的统一口令）

| email（仅本地号段） | HTTP | code | msg | jwt | userId | 标签 |
|---|---|---|---|---|---|---|
| `test-e@example.com` | 400 | 400 | 用户不存在 | 无 | — | observed |
| `test-b@example.com` | 200 | 201 | Success | 148 | 27747xx | observed |
| `test-c@example.com` | 200 | 201 | Success | 148 | 27746xx | observed |
| `test-a@example.com` | 400 | 400 | 密码错误 | 无 | — | observed |
| `test-d@example.com` | 200 | 201 | Success | 148 | 27742xx | observed |

可用号 **3**。5 路并发本轮做不了。

## progress（3 号同时 GET，打 query 前）

三号均为 `code=201`，`completed_count=0` / `daily_limit=3`，`cooldown_until=0`。observed。

## 并发 query

`GET /app/api/ad/reward/query?transId=<uid>_<ms>&t=<unix>`，`authorization` = 各号 JWT。ThreadPool 同时发出。

| 阶梯 | 墙钟 | 各号顶层 code | 说明 | 标签 |
|---|---|---|---|---|
| 2 路 | 1174 ms | 200, 200 | 两号同时成功 | observed |
| 3 路（紧接 2 路后） | 2563 ms | 4006, 4006, 200 | 前两号刚打过，仍在单号冷却；第三号未打过所以 200。**不是同 IP 风控** | observed |
| 3 路（等到 `cooldown_until` 后再打） | 1185 ms | 200, 200, 200 | 三号同时成功；随后 progress 均为 `completed_count=2`，新冷却约 +66s | observed |

未出现 HTTP 429 / 403 / Cloudflare 拦截。未测 4+ 路（登录成功不足）。

## 结论

- **同 IP、3 个不同 JWT 同时 query：放行。** 客户端 `W=2`、`W=3` 有实测依据。
- 4006 仍是**单号冷却**，与是否并行无关。并行不会让同一号跳过冷却。
- 墙钟 ≈ 最慢那一路（约 0.9–1.2s 一次 query），明显短于串行两轮/三轮。
- **5 路未测**（本批只有 3 个号登上）。UI 选项 1/2/3 可保留；大于 3 仍 unknown。
- 登录失败的号不参与结论，也不入库。

## 对 claim-pool 的含义

- 默认仍建议 `W=1`（行为与现网一致）。
- 设置里开放 2、3 不再需要「未压测」免责；文案可改为「2/3 路已用本机三号同时 query 验证」。
- 实现前仍必须拆全局 `cfg` 与事件带 `accountId`（客户端串号问题与本次服务端结论独立）。
