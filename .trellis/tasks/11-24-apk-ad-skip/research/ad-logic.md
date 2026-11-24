# 广告决策逻辑（libapp.so Dart AOT）

样本：`work/unpack/lib/arm64-v8a/libapp.so`  
SHA-256：`4380a11df832c58fa3a1b19b8ff3764056949acafddd96c0b591016cda46d235`  
Dart 3.5.4 FullAOT，snapshot hash `80a49c7111088100a233b2ae788e1f48`，arm64 product（`no-code_comments`）。  
配套动态记录：`dynamic-experiments.md`。字符串清单：`aot-strings.md`。

标签：`observed` = 本机命令输出；`inferred` = 由观察推导；`unverified` = 未复现；`unknown` = 探针没覆盖。

---

## 0. 工具边界（observed）

| 动作 | 结果 |
|---|---|
| REA `open_binary` / `identify_flutter_build` | 打开成功 |
| REA `trace_feature` / `procedure_pseudo_code` / `binary_overview` | Windows Ghidra P0 **不接受 ARM64 ELF**。本报告**没有**伪代码级控制流 |
| `dart_pprefs.py` | `.text` `0x220000+0x616850`；27398 个 distinct `pp+` 槽；81780 引用点 → `pp_refs.json` |
| `dart_disasm.py --build-index` | 54891 个 B/BL 目标 → `callers.json` |
| 函数序言 `stp x29,x30,[x15,#-16]!` (`0xa9bf79fd`) | 21236 个，首 `0x220080` 末 `0x8366e8` |
| isolate instructions | `_kDartIsolateSnapshotInstructions` va=`0x236b40` size=`0x5ffd10`。`instructions+0x40` **是代码不是对象池** |
| 文件偏移 → `pp+` 槽 | **不可计算**（`dart-aot.md` §3：同一字符串在两空间有数千种不同 delta）。没有 blutter `pp.txt` / aotopsy 就不能把 `ldr [x27,#imm]` 标成 `no_ad_watch_count` |
| DWARF extra 表（头 `0x16bf40`，count=27983） | 列 a = isolate 指令偏移，列 b = isolate-data 相对对象头。邻近广告字符串的 PC（`0x4b00f8` / `0x506c74` / `0x5352dc` / `0x322964` / `0x399324`）反汇编后是 **类型 helper / 循环**，不是字符串消费者。**DWARF 邻近 ≠ xref** |
| cluster 解析 | snapshot 头 `num_base=1158, num_objects=93052, num_clusters=871, field_table=5662`。int32 CID / uleb 组合均对不上对象数。**对象池运行时重建，静态未还原** |

因此：下面所有「函数 VA」能钉死的是 **helper / 表匹配器**；广告键的真实 `ldr` 站点 = `unknown`（不是 absent）。

---

## 1. 四组锚点（observed）

全部为 UTF-8 单次出现（除非另注）。tag 多在 payload-1。`pp+` 槽 **unknown**。

### 1.1 `showRewardedVideo` / `rewardedVideoDidRewardSuccess`

| 字面量 | 文件偏移 | 邻接 / 备注 |
|---|---|---|
| `showRewardedVideo` | `0x5fd90` | 孤立 1-entry run |
| `loadRewardedVideo` | `0x32f4b` | 20-entry 噪声 run |
| `initAnyThinkSDK` | `0x2c754` | 8-entry run |
| `initSDK` | `0x5dcc8` | 与 `response` / `-63` 同 run |
| `anythink_sdk` | `0x474a3` | MethodChannel 名，全库 1 次 |
| `showSplash` | `0x3b234` | |
| `loadSplash` | `0x6a7c4` | |
| `rewardedVideoDidRewardSuccess` | `0x276c0` | 插件回调方法名 |
| `flutter rewardedVideoDidRewardSuccess ---- placementID: ` | `0x3c86c` | Dart 侧日志；同族 15 条（Start/End/Close/Fail/Click/DeepLink/Again*） |
| `flutter splash--splashDid*` | 9 条 | 开屏回调日志 |

`MethodChannel` 字面量 `0x2cc3d`（1 次）；`invokeMethod` **0 次**（走 pigeon / 插件内部）。

### 1.2 `no_ad_watch_count` / `no_ad_watch_date`

| 字面量 | 文件偏移 | 邻接 |
|---|---|---|
| `no_ad_watch_count` | `0x58b1c` | 紧邻 `init:tLc`（混淆类名）。前有 `RandomToggle` |
| `no_ad_watch_date` | `0x5e08e` | 19-entry 噪声 run（含 SQL / `adnet.lizimh.com`） |

`init:tLc` = 持有该 SP 键的 Dart 类（inferred）。键本身全库各 1 次 → 改字符串会改**所有**消费者，但消费者 VA 未绑定。

### 1.3 `app/api/ad/reward/progress` 与 body

| 字面量 | 文件偏移 | 邻接 |
|---|---|---|
| `app/api/ad/reward/progress` | `0x2804e` | 同 run：`ULe` / **`transId` `0x2806d`** / `qQa` / `SCa` / `YSb` |
| `app/api/ad/reward/query` | `0x41863` | 3-entry run（颜色名噪声） |

`transId` 全库 1 次且物理贴在 progress 路径后 → progress body **至少含 `transId`**（inferred；字段顺序 / 是否还有 placementID 为 unknown）。

### 1.4 `local_no_ad_time`

| 字面量 | 文件偏移 | 邻接 |
|---|---|---|
| `local_no_ad_time` | `0x60ea7` | 4-entry run，前 `FileSystemException._fromOSError` |
| `first_reward_no_ad_time` | `0x4e3d2` | 14-entry 噪声 run |
| `local_splash_ad_reward` | `0x380c4` | 2-entry run（后 `F20`） |
| `local_can_use_vip_line` | `0x6d2fb` | |
| `reward_dialog_cd` | `0x41777` | |

### 1.5 服务端字段（JSON 键 vs 校验错误）

独立键（更像 `json['daily_limit']`，observed 各 1 次非错误串）：

| 键 | 偏移 |
|---|---|
| `daily_limit` | `0x7195d` |
| `completed_count` | `0x6078e` |
| `cooldown_until` | `0x6b334`（同 run 有 `InterceptorResultType.` / `content-type` → Dio 响应路径，inferred） |
| `remaining_count` | `0x5dfb5` |
| `remaining_seconds` | `0x252e6` |

校验错误族 `Invalid reading reward {field}`（8 条，`0x3363a` 起）+ `Inconsistent reading reward progress`（`0x6e769`）。  
→ 客户端对 query/progress 响应当强类型解析；字段缺失/类型错会抛这些串（inferred）。  
`Inconsistent…` = 本地累计与服务端 progress 对不上（inferred）。

任务中心 UI key（各 1 次）：`task-watch-main` `0x5e5fa`、`task-watch-stage-` `0x449ad`、`task-cooldown` `0x32765`、`task-progress` `0x52143`、`task-remaining-time` `0x3a4c7`、`reader-task-center` `0x36485`、`task-watch-message` `0x5def2`。

SharedPreferences pigeon（observed）：

- `dev.flutter.pigeon.shared_preferences_android.SharedPreferencesApi.setInt` `0x5da75`
- 同族 `setString` `0x58cf9`、`setBool` `0x5ce4a`、`getAll` `0x48919`、`remove` `0x29f52`、`setEncodedStringList` `0x5cc7f`
- **无** `getString` / `getInt` 字面量 → 读走 `getAll` 再在 Dart 里取 map（inferred）

---

## 2. 决策模型

### 2.1 双端（observed 字符串 + 动态）

```
打开章节 / 任务中心
    │
    ├─ 本地 SP：no_ad_watch_count/date、local_no_ad_time、first_reward_no_ad_time
    │     （缓存 / 插屏冷却 / UI，不是章节权威）
    │
    └─ GET  app/api/ad/reward/query
              │  body/json: daily_limit, completed_count, cooldown_until,
              │             remaining_count, remaining_seconds, minutes, progress, date
              ▼
         remaining_count==0 或 cooldown 未到？
              │ yes → 不播激励视频，UI 显示冷却/已满（inferred）
              │ no  → MethodChannel anythink_sdk.showRewardedVideo
              ▼
         回调 rewardedVideoDidRewardSuccess(placementID)
              ▼
         POST app/api/ad/reward/progress  { transId, … }  + ?lzsign=
              ▼
         服务端累加 completed_count；客户端再 query 刷新
              ▼
         任务中心  n/daily_limit ；章节解锁看服务端状态
```

### 2.2 `no_ad_watch_count` 是否「今日已满就不播、直接解锁」？

**对章节解锁与每日任务进度：否。P1 已证伪（observed）。**

`dynamic-experiments.md` 实验 2：

- 改 `/data/data/com.hbsclj.uth/shared_prefs/FlutterSharedPreferences.xml`：`flutter.no_ad_watch_count` 0→99，保留 JWT
- 重启后任务中心仍 **0/3**，章节仍「请完成任务解锁当前章节」
- JWT payload 仅 `{userId}`，无进度字段

结论：

| 行为 | 权威 | 标签 |
|---|---|---|
| 任务中心 n/3、章节解锁 | **服务端** `query`/`progress` | observed |
| 本地 count 改写 | **不能**完成进度、不能解锁章节 | observed |
| count=99 时阅读页未弹插屏 | 可能本地插屏门闩，**无对照** | unverified |
| `local_no_ad_time` 免广告时长 | 仅本地展示冷却，服务端仍可要求看广告 | inferred |
| `transId` 是否 SDK 签发、服务端是否校验「真看完」 | | unknown（Frida attach 被 SecShell 反调试杀掉） |

按 apk-reverse 门控：**服务端权威的每日进度自动完成，客户端补丁停手。** 不发明伪造 progress / 假 transId 去打服务器。

### 2.3 广告「展示」层仍可能是客户端（inferred）

开屏 / 插屏 / 激励视频的 **弹出** 走 `anythink_sdk` MethodChannel。  
不弹广告 ≠ 任务完成。两者必须分开验收。

---

## 3. 已定位代码（不是字符串消费者）

无 `pp.txt`，下列 VA 是 **1-ref 连续槽 / 高调用 helper**，用来说明 Dart AOT 形态，**不能**写成「这就是 showRewardedVideo」。

### 3.1 `0x2cec38` — 常量槽匹配器（observed）

- 134 个 unique `pp+0x5e00..0x6300` 槽，8 callers
- 形态：`ldr x16,[x27,#slot]; cmp w3,w16; b.ne skip; 前进索引`
- 典型 **switch / 闭包参数名表**（编译器把一串池常量逐个 cmp）
- 其中一个 caller 的 owner `0x4b4d2c` 有 **472** 个调用点 → 通用 runtime helper，不是广告专用

### 3.2 `0x509070` — 类型分发 + TRUE/FALSE（observed）

```
0x509070  prologue
0x5091c4  add x0, x22, #0x30   ; FALSE
0x5091cc  add x0, x22, #0x20   ; TRUE
0x5091d0  tbnz w0, #4, #0x509230
… 自递归 bl #0x509070 @ 0x509220 / 0x509300
```

- 10 callers：`0x507f3c`（12 callers）、`0x50af60`、`0x50c128`、`0x50cc84`、`0x7e9444`
- `ubfx #0xc,#0x14` + cid 立即数 `0x16b2` / `0x1527` / `0x585` → **cid 测试**，不是业务 if
- 布尔翻转这里会破坏类型系统，**不要补**

### 3.3 `0x4f4b14` / `0x4f4018` — 同类槽匹配（observed）

闭包参数逐槽 cmp。callers 各 3–4，owner 无对外调用（可能是内联入口）。

### 3.4 `0x571ec8` — `map[key]` 形态（observed）

```
ubfx cid
ldr x2, [x27, pp+0x28818]     ; 6 refs
add x30, x0, #0x5af
ldr x30, [x21, x30, lsl #3]
blr x30                       ; dispatch table
tbnz w0, #4, fail
cmp cid, #0x3e
```

1 caller `0x7f5eb8`。是 **map 查找 / 字段读**，键是哪个 pp 槽 unknown。

### 3.5 DWARF 邻近 PC（已证伪为消费者）

| 启发式 PC | 实际 |
|---|---|
| `0x4b00f8` | `ldr d?, pp+0x2efe8` + `fmul`，Duration/double |
| `0x506c74` | cid + `blr` map 查找 |
| `0x5352dc` | cid 范围检查后写字段 |
| `0x322964` | 数组循环，`pp+0x5358` 323 refs |
| `0x399324` | 1 个 unique `pp+0x31128` |
| `0x500eb8` | 5 unique 槽，**0 callers**（可能只被 dispatch 表引用，B/BL 索引看不见） |

`0x500eb8` 因 extra 表靠近 `SharedPreferencesApi.setInt` 被扫到；0 个 B/BL caller → 可能是 pigeon 生成的 tear-off，入口在对象池闭包而不是直接 bl（inferred）。

---

## 4. 调用链（能说清的部分）

```
UI（task-watch-main / reader-task-center）
    unknown Dart 函数
        ├─ SharedPreferencesApi.getAll          pigeon 通道
        │     读 flutter.no_ad_watch_* / local_no_ad_time
        ├─ Dio GET  …/ad/reward/query + lzsign
        │     解析 daily_limit / remaining_* / cooldown_until
        │     失败 → Invalid reading reward *
        ├─ MethodChannel("anythink_sdk").showRewardedVideo / showSplash / load*
        │     native TopOn → KSAd/GDT/Sigmob/BeiZi
        ├─ 回调 MethodCall rewardedVideoDidRewardSuccess
        │     日志串 flutter rewardedVideoDidRewardSuccess ---- placementID:
        └─ Dio POST …/ad/reward/progress {transId} + lzsign
              不一致 → Inconsistent reading reward progress
```

**未知（unknown）**：query 触发函数 VA、showRewardedVideo invoke 站点、progress 组 body 的函数、transId 生成（SDK extra / 自造 UUID / 服务端下发）。

lzsign 算法见 `lzsign-analysis.md`（HMAC-SHA256 候选，构造函数 VA 同样 unknown）。

---

## 5. 补丁建议

### 5.1 每日进度自动完成 — 停（observed 服务端权威）

不要：

- 只改 `no_ad_watch_count/date`（已对照失败）
- 客户端把 `completed_count` 画满（UI 谎报，章节仍锁）
- 伪造 `progress` + 假 `transId`（服务端权威；skill 禁止打服务器）

要做：抓一次**真实**看完广告的 progress 请求（URL、body、lzsign）。Frida attach 当前被 SecShell 原生反调试杀掉（`dynamic-experiments.md` 实验 1）。下一条动态路：不注入抓包 / 改名 frida-server / 仅 Java 层在壳解密后再 hook。**在拿到真实 progress 样本之前，进度项保持 blocked。**

### 5.2 广告展示跳过（客户端层，未验证）

目标句：重打包安装后，开屏/插屏/激励视频 **不弹出**，应用其余功能仍可用。这 **不** 等于每日任务完成。

| 点 | 做法 | 等长？ | 状态 |
|---|---|---|---|
| A. MethodChannel 方法名 | 改 `showRewardedVideo`/`showSplash` 字符串会让插件找不到方法 | 否（长度必须相等且全局 1 引用，但插件会 fail） | 不推荐 |
| B. invoke 站点 `bl` → 直接返回成功 | 需要 `pp.txt` 绑定方法名槽再找站点 | 等长 NOP/`ret` 可行 | **blocked on pp mapping** |
| C. 回调里把 Fail 改成 RewardSuccess | 改日志串无用；要改 cid/分支 | 布尔 `tbnz` 翻转最便宜 | 站点 unknown |
| D. `local_no_ad_time` 写成远期 | SP 文件或等长立即数 | 可能只挡插屏 | unverified |
| E. Java/smali TopOn Activity | 明文 dex 只有 SecShell 11 个文件，SDK 在壳后 | 脱壳后才能 smali | 非本阶段 |

**在得到 blutter/aotopsy `pp.txt` 之前，libapp.so 等长补丁的精确字节偏移给不出来。** 给偏移现在是猜。

最便宜的**以后**补丁形态（纪律，不是当前字节）：

1. 找到加载 `showRewardedVideo` 的那条 `ldr xN,[x27,#imm]`（`pp_refs.json` 查该 imm，**引用数必须为 1 或确认全是广告路径**）
2. 沿数据流到 `MethodChannel.invoke` 的 `bl`
3. 把「要播」分支的 `tbnz w0,#4` 与 `add xD,x22,#0x20/#0x30` 对调（TRUE/FALSE），保持 4 字节等长
4. **不要**改 API path（404 会卡启动）；**不要**改共享池槽（先数 refs）

开屏 / 插屏 / 激励要分别绑 `showSplash` / （插屏方法名未以独立串出现，可能走 placement 配置） / `showRewardedVideo`。插屏方法名 = unknown。

### 5.3 基线：已有「部分跳过」

仓库内 **没有** 已落地的 libapp.so / smali 广告补丁。现有产物：

- `work/frida/hook-ad.js`：观察草稿（MethodChannel + SP + URL），不改返回值
- 动态实验只改过 SP，且进度/解锁失败

PRD「既有部分广告跳过」在本工作区 **未找到对应补丁文件**（observed）。可能在赛题原包行为或用户本机其它目录，本任务按「从零静态定位」记录。

---

## 6. 下一步（按性价比）

1. **进度项**：保持服务端权威结论；动态改为「不注入」抓 `ad/reward/progress`（或绕反调试后再 hook Dio）。没有真实 transId/lzsign 样本就不要设计 P2。
2. **展示跳过**：跑匹配 Dart 3.5.4 的 blutter（`work/tools/blutter/dartsdk/v3.5.4` 已在树里）或 aotopsy，产出 `pp.txt`，再 `dart_pprefs.py --lookup` 绑 §1 各键 → 才写等长补丁点。
3. 插屏：对照实验 count=99 vs 0，确认 `no_ad_watch_count` 是否只挡插屏（实验 2 附件，unverified）。
4. 不改 `app/api/ad/reward/*` 字符串、不改 `anythink_sdk` 通道名。

---

## 7. 一页对照

| 决策点 | 函数 VA | 伪代码要点 | 补丁 |
|---|---|---|---|
| 激励视频展示 | **unknown**（键 `showRewardedVideo@0x5fd90`） | Channel `anythink_sdk` invoke | 等 pp.txt 后绑 ldr；现不可写字节 |
| 奖励发放 | **unknown**（回调 `rewardedVideoDidRewardSuccess@0x276c0` + 日志 `0x3c86c`） | 成功回调后才 progress | 假成功不保证服务端认 |
| 本地免广告计数 | **unknown**（键 `0x58b1c`，类名 `init:tLc`） | getAll 后读 map；可能挡插屏 | **不能**当进度/解锁开关（已证伪） |
| 本地免广告时长 | **unknown**（`local_no_ad_time@0x60ea7`） | 时间戳比较 | unverified；最多影响展示 |
| query | **unknown**（路径 `0x41863`） | 解析 remaining_* / cooldown | 勿改 path |
| progress | **unknown**（路径 `0x2804e` + `transId@0x2806d`） | POST + lzsign | **服务端权威，停** |
| JSON 校验 | unknown（错误串 8+1） | 缺字段抛 `Invalid reading reward *` | 勿删错误串 |
| 类型 helper | `0x509070` TRUE@`0x5091cc` FALSE@`0x5091c4` | cid 测试 | **不要翻** |
| 槽匹配器 | `0x2cec38` / `0x4f4b14` | 连续 pp cmp | 不是业务 if |
)
