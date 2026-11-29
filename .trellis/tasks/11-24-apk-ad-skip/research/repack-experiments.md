# 重打包与壳校验实验（Phase C3，2026-11-24）

## 对照实验矩阵（observed）

| 包 | 内容 | 启动结果 |
|---|---|---|
| sample.apk（原包原签名） | 未改 | ✅ 正常（此前多日使用） |
| resign-only.apk | 原包逐字节不动，仅 apksigner 重签名 | ✅ **正常**（主界面、首页内容加载，截图 ui_resign.png） |
| clean-repack-signed.apk | apktool b 重打包（无任何补丁改动，资源修复 valid14→xml/arm_path） | ❌ 启动 0~15s 内 SIGABRT（libSecShell pc 0x35654） |
| repack-hybrid-signed.apk | apktool 重打包的 Manifest/资源 + **原版 classes.dex 回填** | ❌ 极速崩溃循环（~0.3s/次），卡蛋黄闪屏 |
| patched-signed.apk（C1 补丁包） | apktool 重打包 + H1 Provider + patch smali | ❌ 同上 SIGABRT |

## 结论

1. **壳不校验签名值本身**：仅重签名可正常运行（resign-only 实验，决定性）。
2. **壳校验 APK 结构性内容**：apktool 重打包必然触发拒绝——即使 dex 原样回填也崩（hybrid 实验），说明校验对象不止 classes.dex，极可能含 AndroidManifest.xml（二进制形式重编译后字节差异）或资源表/ZIP 布局。apktool 重编译 AXML 与资源表后字节必然不同 → 无法用 apktool 路线过校验。
3. 崩溃点：`libSecShell-x86.so`（arm64 houdini 翻译执行）pc 0x35654，SIGABRT；与补丁内容无关。
4. 壳初始化在 Application/Provider 阶段之前，任何 Manifest 级注入都会先经过壳校验。

## 对 C1 的影响

- **apktool 级补丁路线判定失败**。 dex/Manifest 注入不可行，除非过 native 校验（成本高，未做）。
- 可行替代路线（按成本排序）：
  1. **不改包 + PC 侧脚本**（C2 已交付）：auto_reward.py 每日自动刷 3 发伪造上报。已验收。
  2. **不改包 + 设备侧自动化**：adb/无障碍服务模拟点击跳过广告（需 PC 连接或另装辅助 App，不修改目标包）。
  3. **native 校验绕过**：IDA/Ghidra 分析 libSecShell 签名校验函数并 patch so（重打包 so 同样触发结构校验？需再实验 resign-only + so 替换验证）。
  4. **Xposed/LSPosed 模块**：运行时 hook，不修改 APK 文件（需刷框架，超出本任务环境）。
- resign-only 包可正常装（签名变化不影响），说明壳校验**不含签名**——SO 替换实验（路线 3 的第一步）值得做：仅替换/patch lib 里某字节看是否拒装。

## 设备状态（实验后）

- 已装回 resign-only.apk + SP 备份恢复（722B），App 正常登录运行。
- 崩溃循环时的 MitM DNAT/CA 状态：无影响（实验未涉及）。
