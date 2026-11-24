# libapp.so (Dart AOT) 字符串分析笔记

来源：`work/unpack/lib/arm64-v8a/libapp.so`（8.65MB，Flutter 3.5.4 stable，Dart snapshot hash `80a49c7111088100a233b2ae788e1f48`，kind 3 FullAOT）。字符串清单见 `work/libapp-strings.txt`。

## 1. 广告体系（Flutter 侧，anythink_flutter 插件）

方法通道方法名：`initAnyThinkSDK`、`initSDK`、`loadSplash`、`showSplash`、`loadRewardedVideo`、`showRewardedVideo`。
事件回调前缀：`flutter splash--splashDid*`、`flutter rewardedVideoDid*`、`flutter bannerAdDid*`（`placementID` 参数化）。
营收回调：`adShowRevenueCallback`、`adShowRevenueCallbackKey`、`adShowRevenuePaid`。

## 2. 每日广告激励（阅读激励）机制

API 端点：
- `app/api/ad/reward/query`（查询激励状态）
- `app/api/ad/reward/progress`（进度上报，上下文含字段 `transId`）

本地存储字段（SharedPreferences）：
- `no_ad_watch_count` / `no_ad_watch_date` — 每日免广告观看次数/日期
- `local_no_ad_time`、`first_reward_no_ad_time` — 免广告时长
- `local_splash_ad_reward`、`local_can_use_vip_line`、`vip_line_text`
- 任务中心 UI key：`task-watch-main`、`task-watch-stage-`、`task-cooldown`、`task-progress`、`task-remaining-time`、`reader-task-center`、`reward_dialog_cd`

服务端返回的激励状态字段（错误消息反推）：
`completed_count`、`daily_limit`、`cooldown_until`、`remaining_count`、`remaining_seconds`、`minutes`、`progress`、`date`
错误消息族：`Invalid reading reward {completed_count|daily_limit|cooldown_until|remaining_count|remaining_seconds|minutes|progress|date}`、`Inconsistent reading reward progress`。

## 3. API 域名与签名

- 广告域名：`adnet.lizi.lat`、`admod.lizi.lat`、`adnet.lizimh.com`
- 资源 CDN：`https://lz-1382057604.cos.ap-hongkong.myqcloud.com/5A6F...json`（远程配置候选）
- 请求签名参数：URL 查询串 `?lzsign=`；另有字符串 `appsign256`
- 主 API host 未以明文出现（疑似运行时拼接或来自远程 configv2）

## 4. 密钥/混淆常量候选

- 多个 40-hex 串含固定段 `4d696e676875615175`（="MinghuaQU"），如 `00f50b028e4d696e676875615175290472783fb1`（紧邻 `?lzsign=`）——拼合混淆串，疑似签名密钥原料。
- 紧邻 `app/api/ad/reward/query` 的 32-hex：`d51d01c8bcda16ff7157ceffb06277ec` —— AES key 候选。
- 其它 32-hex 候选：`e87579c11079f43dd824993c2cee5ed3`、`5eeefca380d02919dc2c6558bb6d8a5d`、`f8d992c74b29491d8a3e3fd5f07389d8`。
- 大量标准椭圆曲线常量（pointycastle 库自带），非业务密钥。
- 请求头候选：`X-Image-Enc-Bytes`、`X-Image-Enc-Seed`、`X-Image-Enc-Version`（图片解密相关）。

## 5. JS 层

- `assets/js/crypto-js.min.js` + QuickJS 运行时（`libfastdev_quickjs_runtime.so`、flutter_js 插件）——部分加解密逻辑可能在 JS 里执行。
- `__NATIVE_FLUTTER_JS__*`、`FLUTTER_NATIVEJS_*` 桥接代码内嵌。

## 6. 结论

1. 每日广告进度是「客户端本地计数 + 服务端 `ad/reward/query` 与 `ad/reward/progress` 双端协作」模型；存在本地字段 `no_ad_watch_count/date`，客户端可能有先行判定权（待动态验证）。
2. 广告跳过决策点在 Dart AOT（rewardedVideo 回调处理 + 本地 no_ad 字段），不需要先脱 Java 壳。
3. 关键待验证：`?lzsign=` 签名算法与 `MinghuaQU` 混淆串的关系；`transId` 生成方式；主 API host。
