# 执行计划

## 阶段 A：静态语义恢复（当前）

- [ ] A1 blutter 或等价工具恢复 libapp.so 符号（Dart 3.5.4）；产物入 `work/blutter/`
- [ ] A2 定位：广告决策函数（splash/rewarded show 调用点）、`no_ad_watch_count` 读写、`ad/reward/progress` 上报构造、`?lzsign=` 签名构造
- [ ] A3 确认主 API host 与 transId 来源
- 验证：结论写入 research/，每个函数给出 libapp.so 偏移

## 阶段 B：动态验证（需要设备）

- [ ] B1 `adb devices` 确认可用设备/模拟器（root 优先）
- [ ] B2 安装原包，Frida/reFlutter 观察广告回调与 progress 请求（请求体 + lzsign 参数）
- [ ] B3 验证每日进度判定权归属（客户端 or 服务端）
- 验证：抓取样本写入 research/

## 阶段 C：补丁实现

- [ ] C1 广告跳过补丁（覆盖开屏/插屏/激励视频全部触发点）
- [ ] C2 每日进度自动完成补丁（按 B3 结论选 P1/P2；服务端权威则停）
- [ ] C3 apktool b 重打包 + apksigner 重签名（处理 SecShell 签名校验风险）
- 验证：安装运行，对照 PRD 验收标准

## 阶段 D：收尾

- [ ] D1 spec 沉淀（补丁点清单、签名算法结论）
- [ ] D2 本地 commit

## 回滚点

- 每个补丁点独立记录（文件+偏移+原字节），可单点还原。
- work/unpack 始终保留未修改副本，重打包前 diff 检查。
