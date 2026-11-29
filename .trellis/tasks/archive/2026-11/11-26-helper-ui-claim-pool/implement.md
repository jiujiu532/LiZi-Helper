# 执行：helper-ui-claim-pool

实现目录：`D:\Python\LiZi\lizi_helper`。Trellis 文档不进 helper git。

## 顺序

1. `Store.claimLanes`：默认 1，夹在 1..3；`toJson` / `_applyMap` / `importJson` 带上。
2. `HomeController`：`claimingIds` 集合；`appendClaimLog` 用事件里的账号 id 更新 `liveToday`。
3. Java：`loginAndClaim` 增加 `accountId`、可选 `bindCfg`。401 用本次 email/pwd 登录，不读全局 cfg。`say` 前缀 `[accountId] `。UA / HTTP 字段不改。
4. Dart Channel：转发新参数；解析带前缀的事件。
5. `AppShell` 领取池：最多 W 路并行，其余排队；去掉全局 `_claiming` 锁死全部礼物钮。
6. 设置 Nested「同时领取」+ `LaneRack`（`design.md`）。
7. 账号页：只禁用自己正在领的号；池满 toast。
8. `flutter analyze` + `flutter test`；helper 仓库本地 commit，不 push，不提交 Trellis。

## 禁止

- 协议字段、UA。
- UI 文案「线程」。
- W>3。
- 提交账密 / 完整 JWT / lizi_store.json。
