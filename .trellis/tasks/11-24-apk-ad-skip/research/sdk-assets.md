# 广告 SDK 本地资源分析

## 1. assets/ 广告 SDK 资源

**`assets/ksad_idc.json`**（快手 IDC 配置）：仅域名白名单，无广告位 ID/appid：
- api: open.e.kuaishou.com/.cn；ulog: ulog-sdk.gifshow.com、ulog-sdk.ksapisrv.com
- cdn: w1/w2.kskwai.com、w1/w2.gskwai.com；zt: zt.gifshow.com；eapi: api.e.kuaishou.com/.cn

**`assets/ksad_common_encrypt_image.png`**：640x640 真实 PNG，快手反作弊图。

**`assets/meta-data/`**：manifest.mf（33KB）+ rsa.pub/rsa.sig。manifest.mf 内容为 Base64 密文（SecShell/np 加固签名清单），不可读。

**`assets/gdt_plugin/gdtadv2.jar`**：classes.dex（2.9MB）+ `assets/yaq*.sec` + libyaqbasic/libyaqpro/libturingau.so（腾讯风控）。com.qq.e 关键类：ads.ADActivity 系列、banner2.UnifiedBannerView、nativ.NativeExpressAD、rewardvideo.ServerSideVerificationOptions（服务端奖励校验！）、hybrid.HybridADListener、comm.dynamic.QuickJS。jar 内无 appid 配置。

## 2. flutter_assets/

- 仅 UI 图标/图片/crypto-js.min.js/插件 web 资源；**不存在 packages/anythink_flutter/，无 native_assets**。
- NOTICES.Z 中含 `anythink_sdk — MIT License, Copyright (c) 2026 TAKU`：Dart 侧引用 TAKU/AnyThink SDK，但插件未随包携带原生资源文件。

## 3. res/values/

均为 SDK 内置 UI 文案/控件 id（anythink_* ~35 条、ksad_* 211 条、sdm_*、beizi_*）；**无任何 6 位以上纯数字字符串值**（即无广告位 ID）。Manifest 15 个 meta-data 均为 FileProvider 路径，无 appid/slot。

## 4. 远程配置候选

`https://lz-1382057604.cos.ap-hongkong.myqcloud.com/<hash>.json`：APK 内无对应缓存文件或加载线索。配置/广告位来自 Dart 运行时拉取的远程 configv2/COS json（配合 lzsign 签名）。

## 结论

**广告位 ID 与 appid 完全不在本地资源中**。本地唯一有效信息是 SDK 域名集合与「广告位来自远程 config」。跳过广告的可行切入点在 Dart AOT / 远程配置 / SDK 回调层，而非本地资源改写。注意 GDT `ServerSideVerificationOptions` 的存在提示：激励视频可能有服务端侧验证（SSV），补丁需验证 reward 回调是否本地可伪造。
