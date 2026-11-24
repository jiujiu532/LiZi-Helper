# 技术设计：广告跳过与每日激励自动完成

## 目标架构认知

- 应用为 Flutter（Dart AOT in `libapp.so`）+ Java 层 SecShell+Dex2C 加固。
- 广告聚合：TopOn/AnyThink（anythink_flutter 插件），二级源 KSAd/GDT/Sigmob/BeiZi/SDM。
- 每日激励：本地 `no_ad_watch_count/date` + 服务端 `app/api/ad/reward/query|progress`（`transId`）。
- 请求签名 `?lzsign=`（候选密钥串见 research/aot-strings.md）。

## 路线选择

**主路线：Dart AOT 语义恢复 → 定位广告决策函数 → 客户端补丁。**

理由：广告展示/跳过决策、每日进度上报触发都在 Dart 层；Java 壳（SecShell+Dex2C）只保护少量宿主胶水代码，脱壳收益低。

分支：
1. **静态**：blutter（Dart snapshot hash 匹配对应 SDK 3.5.4）恢复 libapp.so 类/函数符号 → 定位 `showRewardedVideo` 调用点、`no_ad_watch_count` 读写点、`ad/reward/progress` 上报点。
2. **动态**（需 root 设备/模拟器 + frida-server + reFlutter 或 hook libapp.so）：观察广告回调流与 progress 请求体，验证静态结论。
3. **补丁形态**：直接改 `libapp.so` 内机器码风险高；优先评估改 Dart 侧判定（如把本地免广告判定恒真）的等长字节补丁，或 Frida 常驻方案（若赛会允许动态注入）。

## 每日进度自动完成候选路径

- P1（客户端先行）：`no_ad_watch_count/date` 本地判定改为"今日已满"→ 绕过展示；但服务端 progress 校验 `transId` 是否为权威待验证。
- P2（模拟上报）：伪造/重放 `ad/reward/progress` 请求（需 lzsign 签名算法）。
- 若服务端为权威（transId 由广告 SDK 回调签发），按 apk-reverse 门控停手并说明。

## 风险

- libapp.so 补丁破坏 Dart snapshot 完整性校验（Flutter 本身不校验 AOT hash，风险低）。
- 壳的签名校验：重打包后需确认 SecShell 是否校验原始签名（`com.lizi.m` 组件疑似相关）；若校验则需处理签名一致性。
- 广告 SDK 反作弊（KSAd/GDT 服务端 reward 校验）。

## 验证方式

重打包 → adb 安装 → 真机/模拟器运行：开屏跳过、章节免广告解锁、任务中心进度表现。
