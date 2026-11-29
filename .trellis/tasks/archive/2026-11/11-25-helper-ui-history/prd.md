# 领取历史与 14 天图表

## Goal

每次领取会话写入 store；历史页列表 + 最近 14 天每日成功次数图。

依赖：`11-25-helper-ui-core`（claim_loop 结束时写 session）。建议在 accounts 之后，session 带 `accountId`。

## Requirements

- R1 session 字段见父 `design.md`。
- R2 图表：最近 14 天，无数据空态。
- R3 列表可按账号筛选（若 accounts 已完成）。

## Acceptance Criteria

- [x] AC1 一次成功领取后历史有一条，图表该日 +1。
- [x] AC2 失败会话也记录 `ok=false` 与 codes。
