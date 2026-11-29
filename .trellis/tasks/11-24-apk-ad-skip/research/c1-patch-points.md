# C1 广告跳过补丁点清单（2026-11-24）

样本：`栗子漫画.apk.1` / 解包 `work/unpack/`  
包名 `com.hbsclj.uth` v1.1.7  
明文 dex 仅 11 个 `com.SecShell.SecShell.*` stub；广告 SDK / anythink_flutter / MainActivity 均在壳后隐藏 dex + Dart AOT。  
纪律：未改 11 个原壳文件、未改 Dex2C 类、未改 `libapp.so`。原壳文件备份在 `work/unpack-orig-backup/smali/com/SecShell/SecShell/`。

标签：`observed` = 本轮静态确认；`inferred` = 由观察推导；`unverified` = 需重打包安装后验证。

---

## 0. 为什么不能「在 Java 插件类 loadAd/showAd early-return」

| 层 | 结果 | 标签 |
|---|---|---|
| apktool smali | 仅 `smali/com/SecShell/SecShell/` 11 文件，无 `com.anythink.flutter.*`、无 `io.flutter.plugin.common.MethodChannel`、无 `com.hbsclj.uth.MainActivity` | observed |
| Manifest | 广告 Activity 声明齐全（GDT / KSAd / AnyThink / Sigmob / BeiZi / SDM），但实现不在明文 dex | observed |
| Dart AOT | 通道名 `anythink_sdk`；方法 `initAnyThinkSDK` / `initSDK` / `loadSplash` / `showSplash` / `loadRewardedVideo` / `showRewardedVideo`；插屏/Banner **没有**独立 `loadInterstitial`/`showInterstitial` 字面量，走回调族 `interstitialAd*` / `bannerAd*` | observed |
| 备选 NOP startActivity | 调用点在隐藏 dex，明文 smali 无目标 | observed |

因此补丁形态改为：**注入独立 Java 类（进 stub dex）+ Manifest 注册 ContentProvider**，运行时：

1. 生命周期立刻 `finish()` 广告 Activity（开屏/插屏/激励视频的原生画面）。
2. 反射包装 `anythink_sdk` MethodChannel：`load*`/`show*` early-return，并向 Dart 回失败/关闭回调。
3. 启动后子线程伪造 `GET /app/api/ad/reward/query`（C2 已验证的服务端记账入口）。

---

## 1. 补丁点一览

| ID | 文件 | 类 / 方法 | 策略 | 还原 |
|---|---|---|---|---|
| P1 | `work/unpack/AndroidManifest.xml` | 新增 provider `com.SecShell.SecShell.H1` | 启动入口 | 用 `work/unpack-orig-backup/AndroidManifest.xml` 覆盖 |
| P2 | `work/unpack/smali/com/SecShell/SecShell/H1.smali` | **新建** `H1 extends C1AdSkipProvider` | 躲过壳 ClassLoader 白名单 | 删除该文件 |
| P3 | `work/unpack/smali/com/hbsclj/patch/C1AdSkipProvider*.smali`（7 个） | 补丁本体 | Activity finish + Channel wrap + 自动上报 | 删除整个 `smali/com/hbsclj/patch/` 目录 |
| — | 原 11 个 SecShell smali | — | **未改**（时间戳仍为解包时） | 无需还原；备份仅作对照 |

源码（可再生成 smali）：`work/patch-src/com/hbsclj/patch/C1AdSkipProvider.java`  
中间产物：`work/patch-build/`（classes / patch.jar / dex/classes.dex / smali）。

独立还原整组：

```text
copy work/unpack-orig-backup/AndroidManifest.xml -> work/unpack/AndroidManifest.xml
del  work/unpack/smali/com/SecShell/SecShell/H1.smali
rmdir work/unpack/smali/com/hbsclj/patch
```

不需要动 `libapp.so`、不需要动原 11 个壳 smali。

---

## 2. P1 Manifest

**文件**：`work/unpack/AndroidManifest.xml`  
**原内容**：`<meta-data android:name="flutterEmbedding" android:value="2"/>` 后直接跟 SDM Activity。  
**补丁后**（多 1 行）：

```xml
<meta-data android:name="flutterEmbedding" android:value="2"/>
<provider android:authorities="com.hbsclj.uth.c1patch"
          android:exported="false"
          android:initOrder="2147483646"
          android:name="com.SecShell.SecShell.H1"/>
```

意图：

- `exported=false`，不对外暴露。
- `initOrder=2147483646`，仅低于壳 `CP` 的 `2147483647`，保证壳先 `AW.a()` 解密，再跑补丁 `onCreate`。
- 组件名必须是 `com.SecShell.SecShell.H1`（见 P2），不能直接写成 `com.hbsclj.patch.C1AdSkipProvider`。

还原：覆盖备份文件。diff 只有这一行。

---

## 3. P2 壳 ClassLoader 白名单入口（H1）

**文件**：`work/unpack/smali/com/SecShell/SecShell/H1.smali`（新建，413 字节）  
**原字节**：不存在。

壳 `c.findClass`（**未改**，原文）：

```smali
# 仅当类名 == H 或 H1 时，回退到 stub PathClassLoader (字段 a)
# 其它类走 super.findClass → 隐藏 dex
const-class v0, Lcom/SecShell/SecShell/H1;
invoke-virtual {v0}, Ljava/lang/Class;->getName()Ljava/lang/String;
invoke-virtual {p1, v0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
```

`H1` 原本不存在。`const-class H1` 在 `c` 所在的 stub dex 解析：把补丁 Provider 做成 `H1` 的子类，系统 `instantiateProvider("com.SecShell.SecShell.H1")` 时 `c.findClass` 会命中白名单，从 stub dex 加载，而不是去隐藏 dex 找。

**补丁后全文**：

```smali
.class public Lcom/SecShell/SecShell/H1;
.super Lcom/hbsclj/patch/C1AdSkipProvider;
.source "H1.java"

.method public constructor <init>()V
    .locals 0
    invoke-direct {p0}, Lcom/hbsclj/patch/C1AdSkipProvider;-><init>()V
    return-void
.end method
```

未改 `c.smali` / `AW.smali` / `AP.smali` / `CP.smali`。  
还原：删除 `H1.smali`。`c.findClass` 里的 `const-class H1` 在还原后仍指向不存在的类——这是**原包就有的死引用**（原包从未定义 H1），与补丁无关。

---

## 4. P3 补丁本体（C1AdSkipProvider）

**目录**：`work/unpack/smali/com/hbsclj/patch/`

| 文件 | 角色 |
|---|---|
| `C1AdSkipProvider.smali` | Provider：`onCreate` 装生命周期、调度 Channel hook、调度自动上报 |
| `C1AdSkipProvider$AdKiller.smali` | `ActivityLifecycleCallbacks`：广告 Activity `finish()` |
| `C1AdSkipProvider$AdCallHandler.smali` | `InvocationHandler`：拦截 `onMethodCall` |
| `C1AdSkipProvider$HookRetry.smali` | 主线程重试包装 Channel |
| `C1AdSkipProvider$JwtRetry.smali` | 等 JWT 出现再上报 |
| `C1AdSkipProvider$RewardLoop.smali` | 后台线程 3 发 query |
| `C1AdSkipProvider$CallbackFire.smali` | 延迟向 Dart `invokeMethod` 失败/关闭回调 |

原字节：目录不存在。还原：删目录。

### 4.1 广告 Activity 跳过（主路径，不依赖隐藏 dex）

`isAdActivity` 前缀（与 Manifest 组件对齐）：

- `com.qq.e.ads` — GDT 开屏/插屏/激励
- `com.kwad.` — 快手激励/开屏/落地
- `com.anythink.` — TopOn 混合开屏 / 半屏 / Web
- `com.sigmob.`
- `com.beizi.`
- `com.smartdigimkt.` — SDM/myoffer

`AdKiller` 在 `onActivityPreCreated` / `Created` / `Started` / `Resumed` 调用 `activity.finish()` + `overridePendingTransition(0,0)`。  
这是开屏/插屏/激励视频**原生画面**的主拦截。Banner / Flutter 内嵌 PlatformView **不会**走 Activity，靠 4.2。

### 4.2 MethodChannel 拦截（首选策略的运行时实现）

隐藏 dex 里没有可改的 `onMethodCall` smali，改为启动后反射：

1. `ActivityThread.mActivities` 找非广告 Activity（预期 `MainActivity`）。
2. `getFlutterEngine()` / 字段 `delegate.flutterEngine`。
3. `engine.getPlugins()` 的 `pluginMap` / `getAll()`，类名含 `anythink` / `atflutter` / `taku`。
4. 插件实例上类型为 `io.flutter.plugin.common.MethodChannel` 的字段；通道名空/`anythink_sdk`/含 `anythink` 才包装。
5. `Proxy` 替换 `setMethodCallHandler`。

拦截规则 `isAdControlMethod`：

- 放行：`init*`（必须让 SDK 初始化，避免 Dart 卡死）。
- 放行：回调名本身（含 `did` / `fail` / `unknown`），避免回环。
- 拦截：方法名含 splash / reward / interstitial / banner / nativead，或 `load*` / `show*` / `entry*` / `check*` / `isready*` / `remove*` / `hide*`。

拦截后：

- `result.success(true)`；`check*` / `ready*` 则 `success(false)`。
- 80ms 后 `channel.invokeMethod` 伪造失败/关闭：

| Dart 调用含 | load/check/ready | show |
|---|---|---|
| splash | `splashDidFailToLoad` | `splashDidShowFailed` + `splashDidClose` |
| reward | `rewardedVideoDidFailToLoad` | `rewardedVideoDidFailToPlay` + `rewardedVideoDidClose` |
| interstitial | `interstitialAdFailToLoadAD` | `interstitialFailedToShow` + `interstitialAdDidClose` |
| banner | `bannerAdFailToLoadAD` | `bannerAdTapCloseButton` |
| native | `nativeAdFailToLoadAD` | `nativeAdDidTapCloseButton` |

回调方法名全部来自 `libapp.so` 字符串（`work/libapp-strings.txt`），不是臆造。  
hook 失败时仍靠 4.1 finish Activity；最坏情况广告画面闪一下就关。未命中则最多重试 40 次 × 750ms。

**禁止事项（已遵守）**：不改 `anythink_sdk` 字符串、不改 `app/api/ad/reward/*` 路径、不改 libapp.so 机器码。

### 4.3 启动自动上报（Java 层，已实现而非 TODO）

对照 `work/auto_reward.py` 与实验 5：

```
GET https://mh.lizimh.net/app/api/ad/reward/query?transId=<32hex>_<userId>_<毫秒>&t=<秒>
Header: authorization: <JWT>
        user-agent: Dart/3.5 (dart:io)
```

实现要点：

- **不阻塞主线程**：`Handler.postDelayed` 等 JWT；网络在线程 `c1-reward`。
- JWT：先 `SharedPreferences("FlutterSharedPreferences").getString("flutter.auth")`，读不到再解析 `shared_prefs/FlutterSharedPreferences.xml`。
- userId：JWT payload Base64URL，字段 `userId`（实验 3 observed）。
- transId：`SecureRandom` 32 hex + `_` + userId + `_` + 当前毫秒。
- 间隔：**10 秒**（`REWARD_INTERVAL_MS=10000`），共 3 发；progress 显示已满则提前停。
- JWT 未就绪：每 5 秒重试，最多 60 次（登录后才会有 token）。
- 非主进程（快手 `:kssdk_remote` 等）直接 return，避免多进程重复上报。

与 PC 脚本的差异（已知）：Java 侧固定 10s 间隔，**不等** `cooldown_until`。实验 5 在伪造路径上 10s 级间隔曾把 0/3 打到 3/3；若服务端后来收紧冷却，可能出现部分 `code!=200`，logcat 标签 `C1Patch` 可见。不发明 progress 伪造。

---

## 5. 编译复现（未安装新软件）

```text
javac 21 + --release 8
android.jar = Gradle cache .../transformed/android.jar
d8 = D:\APP\Work\Android-Tools\build-tools\android-14\d8.bat --min-api 24 --lib android.jar
baksmali 2.5.2
```

注意：本机 d8 对 **匿名内部类** NPE（`String.length()`），必须用具名静态内部类。中文路径会让 d8 找不到文件，编译在 `C:\tmp\c1patch` 完成再拷回。

---

## 6. 覆盖范围对照 PRD

| 广告形态 | 拦截点 | 预期 | 标签 |
|---|---|---|---|
| 开屏 splash | ATMixSplash / KSAd splash Activity finish + `showSplash`/`loadSplash` fail 回调 | 不播或闪退 | unverified |
| 插屏 | GDT/AnyThink/Sigmob/BeiZi/SDM Activity finish + interstitial fail 回调 | 翻页不卡全屏广告 | unverified |
| 激励视频 | Rewardvideo* / KsReward* Activity finish + reward fail 回调 | 任务中心点「看广告」无画面 | unverified |
| Banner | 无独立 Activity；仅 Channel `bannerAdFailToLoadAD` | 依赖 hook 成功 | unverified |
| 每日进度 | 启动 3× query 伪造 transId | 登录后 0/3→3/3 | unverified（C2 脚本已 observed，App 内嵌未装包验证） |

跳过画面 **不等于** 任务完成；进度只走 query 伪造。

---

## 7. 遗留风险

1. **壳 native 签名 / ZIP hash（最高）**  
   见 `repack.md`。本轮只改 stub dex + Manifest，仍需 C3 零补丁对照。若对照包秒退，本补丁同样装不上。

2. **`AP.instantiateProvider` 转发**  
   `AW.d="true"` 时先让 `androidx.core.app.CoreComponentFactory` 实例化。若该 factory 用隐藏 ClassLoader 且 **不**走 `c.findClass` 的 H1 分支，会 `ClassNotFoundException`，应用可能起不来。缓解：H1 名命中 `c.findClass` 白名单；`initOrder` 低于壳 CP。未动态验证。

3. **Channel hook 窗口**  
   插件在 Flutter 首帧后才 `setMethodCallHandler`。重试 40×750ms ≈ 30s；仍 miss 则只靠 finish Activity。Banner / Flutter overlay 开屏可能漏。

4. **Dart 失败回调是否继续弹窗**  
   回 `splashDidFailToLoad` 可能让业务改走下一源或重试。Activity finish 是托底。若 Dart 把 Fail 当「再 load」，可能循环请求 SDK（无画面，但有网络）。

5. **JWT 时机**  
   冷启动未登录时不上报（正确）。登录后本次进程若 JwtRetry 已耗尽 60 次，需再进一次进程。可后续改成 SP 监听，本轮未做。

6. **冷却**  
   固定 10s×3，可能与 `cooldown_until` 冲突。logcat `C1Patch` 看 query 响应即可判断。

7. **GDT SSV**  
   激励视频另有服务端回调，与 query 伪造独立。跳过画面后 SSV 不会发；进度仍靠 query。

8. **未覆盖**  
   改 libapp.so 判定、smali NOP 隐藏 dex `startActivity`、Frida（SecShell 反调试）。

---

## 8. 验证（C3 重打包后）

```text
adb -s 127.0.0.1:7555 logcat -s C1Patch:I
```

期望：

- `provider onCreate ok` / `lifecycle installed`
- 进广告 Activity 时 `finish ad activity com.xxx`
- 若 hook 成功：`wrapped N channel(s)` + `AT showRewardedVideo` 等
- 登录后：`query[0/1/2] {"code":200}`，随后任务中心 3/3

本轮**未**执行 `apktool b` / 签名 / 安装（C3）。
