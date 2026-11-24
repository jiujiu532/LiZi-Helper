# 栗子漫画 (com.hbsclj.uth) Manifest 分析笔记

来源：`D:\Python\栗子漫画\work\unpack\AndroidManifest.xml`（apktool 解包；minSdk 24 / targetSdk 34 / versionCode 19 / versionName 1.1.7）

## 1. 壳与宿主

- Application 类：`com.SecShell.SecShell.AW`，appComponentFactory：`com.SecShell.SecShell.AP`（SecShell 加固壳）。真正的 Flutter 入口是 `com.hbsclj.uth.MainActivity`（launchMode singleTop）。
- 壳自身组件：`com.SecShell.SecShell.CP`（provider，authorities `com.hbsclj.uth.CP`）。
- 可疑混淆组件：`com.lizi.m`（provider，authorities `com.hbsclj.uth_arm.com.hbsclj.utp.FileProvider`）、`com.lizi.me`（activity）、`com.lizi.mf`（service）——疑似壳的落地/加载辅助。

## 2. 广告相关组件清单（按 SDK 分组）

### AnyThink/TopOn（聚合平台，主广告平台）
- provider：`com.anythink.core.api.ATInitializationProvider`
- activity：`ATMixSplashActivity`（混合开屏）、`ATLandscape/ATPortrait` 系列半屏、`WebLandPageActivity`
- `com.anythink.flutter.view.SimpleWebViewActivity` → **anythink_flutter Flutter 插件存在**，SDK 初始化参数（appid）大概率在 Dart 侧（libapp.so）

### 快手 KSAd / kwad
- `KsRewardVideoActivity` / `KSRewardLandScapeVideoActivity`（激励视频）、`AdWebViewActivity`、splash 组件
- service：`FileDownloadService`、独立进程 `:kssdk_remote`
- queries 声明 `com.smile.gifmaker`、`com.kuaishou.nebula`（深链判断/下载引导）

### 广点通 GDT / qq.e（腾讯优量汇）
- `RewardvideoPortraitADActivity` / `RewardvideoLandscapeADActivity`（激励视频）
- `GDTFileProvider`（文件名 `anythink_bk_gdt_file_path` → TopOn 的 GDT adapter 注册）

### Sigmob
- `TransparentAdActivity`、`AdActivity` 系列（multiprocess）

### BeiZi（beizi/ad.v2 + fusion.asnp）
- `BeiZiNewInterstitialActivity`（插屏）、`BeiZiNewRewardVideoActivity`（激励视频）、ASNP 子模块

### smartdigimkt / SDM（myoffer SDK，含下载落地链路）
- `ApkConfirmDialogActivityActivity`、`RewardExitConfirmDialogActivity`、`ApkDownloadService`
- 字符串资源含 `sdm_myoffer_inctask_cts_cta_text` =「免看本次广告」——存在任务免除广告机制

## 3. application meta-data

Manifest 中**没有任何广告 SDK appid/placementId meta-data**。全部在 Dart 侧配置（libapp.so）。

## 4. 权限侧广告信号

- `AD_ID`、`READ_PHONE_STATE`、定位、`QUERY_ALL_PACKAGES`、`REQUEST_INSTALL_PACKAGES`

## 5. Flutter 侧确认

- AssetManifest packages：`cupertino_icons`、`flutter_inappwebview`、`flutter_js`（本地插件，含 crypto-js、quickjs runtime libfastdev_quickjs_runtime.so——可能用于网络请求加解密）
- `share_plus`、`url_launcher`、`anythink_flutter`
- `assets/images/splash.webp`、`assets/icons/ad.svg`、`task_center_mascot.png`（任务中心 → 看广告领奖励任务体系）

## 6. strings.xml 广告文案

- 开屏：`anythink_myoffer_splash_skip_text`（跳过）、`ksad_splash_shake_combo_action_text`（摇一摇）
- 插屏：`anythink_interstitial_text_loading_*`
- 激励视频：`ksad_reward_success_tip`、`sdm_myoffer_count_down_to_rewarded`（浏览%d秒后领取）、`sdm_myoffer_rv_double_retention_*`（双倍挽留）、`sdm_myoffer_inctask_cts_cta_text`（免看本次广告）
- 应用 UI 文案（"看广告解锁章节"等）在 Dart 代码里

## 7. smali 目录（壳代码清单，11 个文件）

全部在 `smali/com/SecShell/SecShell/`：`a.smali`(+内部类)、`b`、`c`、`AP`（appComponentFactory）、`AW`（Application）、`CP`（provider）、`H`(+内部类)。真实 dex 由壳解密加载，广告 SDK smali 不在明文 dex 中。

## 8. 关键结论

1. 聚合广告 = TopOn (AnyThink) + anythink_flutter 插件；二级源：快手 KSAd、GDT、Sigmob、BeiZi、SDM/myoffer。
2. 广告场景齐备：开屏、插屏、激励视频（多 SDK 多路）。
3. appid/广告位 ID 在 libapp.so（Dart AOT）。
4. "免看广告"任务机制 + 任务中心存在；跳过补丁点可能在原生 SDK 回调，也可能在 Dart 侧解锁逻辑。
5. SecShell 是主要障碍：Java 层需脱壳 dump dex 才能 smali patch；Dart 侧优先做 libapp.so 语义恢复。
