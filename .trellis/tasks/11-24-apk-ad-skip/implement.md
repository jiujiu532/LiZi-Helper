# 执行计划

## 阶段 A：静态语义恢复（当前）

- [x] A1 blutter 路线已放弃（无 MSVC，用户暂缓安装）；改走 REA MCP 直接分析 libapp.so
- [x] A2 定位：lzsign-analyst / ad-logic-analyst 已完成（research/lzsign-analysis.md、research/ad-logic.md）
- [x] A3 主 API host 确认：**mh.lizimh.net**（tcpdump 实验 4，见 research/dynamic-experiments.md）；transId 来源待 progress 请求样本
- 验证：结论写入 research/，每个函数给出 libapp.so 偏移

## 阶段 B：动态验证（需要设备）

- [x] B1 adb 已确认：MuMu `127.0.0.1:7555`（Android 12 / x86_64 / root 可用）；frida-server 17.27.4 已在 `/data/local/tmp`（与本机 frida 17.27.4 对齐，未常驻）
- [x] B2 原包已安装 + 登录；Frida attach 被 SecShell 原生反调试拦截（spawn/attach 均静默死亡），hook-ad.js 暂不可用 → 改走 tcpdump 被动抓包（实验 4）
- [x] B3 已证：**任务进度与章节解锁均为服务端权威**（P1 本地计数改写对照实验，见 research/dynamic-experiments.md 实验 2）
- [x] B4 MITM 通道打通（CA bind mount + iptables DNAT，见实验 4/5）；**C2 路线定案 = 伪造 /app/api/ad/reward/query（服务端只认 JWT，见实验 5 决定性结果）**
- [x] C2 自动完成脚本 `work/auto_reward.py` 已验证（设备自动取 JWT + cooldown 判断；今日 3/3 已满未触发伪造路径的完整回跑，明日重置后可复测）
- 验证：抓取样本写入 research/

## 阶段 C：补丁实现

- [ ] C1 广告跳过补丁（覆盖开屏/插屏/激励视频全部触发点）+ **可选增强：启动时自动发 3 发伪造上报（用户已确认为赛方要求，做进 App）** ← trellis-implement 子代理进行中（补丁点定位：MethodChannel 拦截优先，禁碰 SecShell/Dex2C/libapp.so）
- [ ] C2 每日进度自动完成：**已完成并最终验收**——伪造 /app/api/ad/reward/query 上报，实测新账号 0/3→3/3 约 40 秒，App 任务中心显示「今日任务已完成」3/3、全天畅读生效（截图 work/ui_r5.png，实验 5）。脚本 work/auto_reward.py
- [ ] C3 apktool b 重打包 + apksigner 重签名（处理 SecShell 签名校验风险）← trellis-research 子代理进行中（工具链检查 + keystore + repack 脚本 + 壳签名校验静态分析）
- 验证：安装运行，对照 PRD 验收标准

## 阶段 D：收尾

- [ ] D1 spec 沉淀（补丁点清单、签名算法结论）
- [ ] D2 本地 commit

## 回滚点

- 每个补丁点独立记录（文件+偏移+原字节），可单点还原。
- work/unpack 始终保留未修改副本，重打包前 diff 检查。
