# 壳与 DEX 获取路线调研笔记

## 核心发现

1. **壳结构确认**：smali 仅 11 个文件，全部在 `com/SecShell/SecShell/`。入口链：`AW`(Application, attachBaseContext 中 System.loadLibrary "SecShell"/"SecShell-x86") → `H`(34 个方法、大量 **native** 方法如 attach/b/bb/c/d/e/f/g/h/i，壳逻辑本体在 libSecShell.so) → `AP`(AppComponentFactory) → `CP`(ContentProvider) → `c`(PathClassLoader 子类做隐藏 dex 加载) → `a/a$a/a$b/a$c`(反射工具类) → `H$a`(Handler) → `b`(ServiceConnection)。
2. **np 标记文件**：`assets/protected_by_np/` 目录内含 `ApkDex2c_620bd53f32124e28bfcdddd1e1645147.txt`，内容「ProtectTime: 2026-10-27, Function: Apk-Dex2C, Version: 3.2.2」——壳是 **npmanager/Dex2C 加固**（关键 Java 代码转 native），不只是简单壳。
3. **assets/dexopt**：baseline.prof（2804 字节）与 baseline.profm 为标准 AOT 配置，无隐藏 dex 线索。
4. **assets/libSecShell32**：694KB 32 位 ARM ELF（stripped），壳解密引擎，非 dex 载体。
5. **libapp.so 确认含业务 Dart AOT**（8.65MB，Flutter 3.5.4 stable）：含 comic/chapter/reward/splash/ad_/first_reward_no_ad_time/local_splash_ad_reward/rewardedVideoDid* 等业务与广告字符串。**广告与漫画业务逻辑在 Dart AOT 层**。
6. **Java 层广告 SDK**（manifest + assets/gdt_plugin/gdtadv2.jar、assets/ksad_idc.json）：广点通 com.qq.e.ads、快手 ksad，Java SDK 有完整声明——Java 层 hook 点（如 com.qq.e.ads.ADActivity）真机 Frida 可操作，但 SDK 代码可能也被 dex2c 保护。
7. **推荐路线排序**：
   1. Flutter AOT 静态分析（blutter / reFlutter + libapp.so 字符串定位广告逻辑 flag），本机即可做，收益最高；
   2. 静态脱壳工具（FRIDA-DEXDump / BlackDex）针对 SecShell+Dex2C 效果有限（关键逻辑已转 native）；
   3. Frida 内存 dump dex（需 root 设备 + frida-server），可拿第三方 SDK dex，但业务主逻辑不在 dex。
8. 结论：跳广告核心决策大概率在 Dart AOT，**优先 libapp.so 静态分析**；dex dump 仅用于看清广点通/快手 SDK 行为。

## 关键路径

- `work/unpack/smali/com/SecShell/SecShell/`（11 个壳 smali）
- `work/unpack/assets/protected_by_np/ApkDex2c_*.txt`（Dex2C 标记，ProtectTime 2026-10-27, Version 3.2.2）
- `work/unpack/lib/arm64-v8a/libapp.so`（Flutter 业务 AOT）
- `work/unpack/lib/arm64-v8a/libSecShell.so` / `libstub.so`（壳 native）
- `work/unpack/assets/gdt_plugin/gdtadv2.jar`、`work/unpack/assets/ksad_idc.json`（广告 SDK）

## dex dump 路线（备选，需 root 设备）

`adb devices` 确认 root 设备 → 启动 app → Frida 在 `H.attach` 返回后、`PathClassLoader(c)` 挂载后 dump `openMemory/dex`；Dex2C 场景同时 hook `libSecShell.so` 的 `JNI_OnLoad` 与 `DexFile` 加载点。
