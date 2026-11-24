# lzsign 静态分析

样本：`work/unpack/lib/arm64-v8a/libapp.so`  
SHA-256：`4380a11df832c58fa3a1b19b8ff3764056949acafddd96c0b591016cda46d235`  
大小：8651680 bytes  
Dart：3.5.4 FullAOT，snapshot hash `80a49c7111088100a233b2ae788e1f48`  
APK：`work/sample.apk` SHA-256 `af72f4e3d36da7ee35ddfb31691133af0cda2658ef9f06c66cd9e969ad9ddf19`

本文件只记录**本机已跑过的静态观察**。能决策的用 `observed`；推理用 `inferred`；别人说过但这里没复现用 `unverified`；探针没覆盖到用 `unknown`。  
**没有**可复现的完整签名函数，也**没有** Ghidra/Hopper ARM64 伪代码。

---

## 0. 工具边界（observed）

| 动作 | 结果 |
|---|---|
| REA `identify_flutter_build` / `inspect_dart_aot`（对 APK） | 成功：ABI arm64-v8a，hash 如上 |
| REA `open_binary`（对 libapp.so） | 打开成功 |
| REA `binary_overview` / `trace_feature` / `procedure_pseudo_code` | `provider_unavailable`。Windows Ghidra P0 **不接受 ARM64 ELF**；本机 `D:\APP\Work\Ghidra\ghidra_12.1.4_PUBLIC` 目录也不存在。Hopper win32 不支持；IDA/Kuna 未配置 |
| REA `execute_rizin_command` | `ERR_REA_WINDOWS_NATIVE` |
| REA `inspect_with_objdump` | mingw objdump 无 aarch64，architecture UNKNOWN |
| `dart_pprefs.py` | `.text` vaddr=`0x220000` size=`0x616850`；distinct pool offsets 27398；reference sites 81780；写入 `pp_refs.json` |
| isolate 对象头扫描 / ObjectPool 还原 | snapshot 是 cluster 编码，不是 live heap；无 `pp.txt` / blutter dump，**不能**把 `ldr [x27,#imm]` 标成具体字符串 |
| `.text` 搜字符串 VA 的 32-bit immediate / ADRP page | 全 0。Dart AOT 经 object pool（x27=PP）加载，不是绝对地址 |
| 编译 blutter | **未做**（任务禁止安装） |

因此：**构造函数 VA 与伪代码 = unknown**，不是 absent。下面所有「算法」都是字符串邻接 + 资产清单上的推断。

ELF 布局（observed）：

- PT_LOAD rodata `0x0+0x21a618` flags=4
- `.text` `0x220000+0x616850` flags=5
- `_kDartIsolateSnapshotData` va=`0x40c0` size=`0x2163c0`
- `_kDartIsolateSnapshotInstructions` va=`0x236b40` size=`0x5ffd10`

---

## 1. 算法描述（分层）

### 1.1 observed — 签名表面

- 查询参数名：`lzsign`（独立串 `0x66987`）
- URL 拼接前缀：`?lzsign=`（`0x63855`）
- 算法名候选：`appsign256`（`0x57b9c`，全库仅 1 次）
- 紧邻 `appsign256` 的 JS 风格模板：`{.*thisVal.*}`（`0x57b8a`）
- HTTP 栈：Dio（`DioException` `0x3cbf0`）+ `InterceptorState` / `InterceptorResultType`
- 时间字段名：`current_timestamp`（`0x5e3ce`）
- 业务 id 字段名：`appid`（`0x68750`）
- 摘要相关库串：`SHA-256`（`0x4b826`）、`/HMAC`（`0x498c8`，pointycastle 路径碎片）
- JS 资产：`assets/js/crypto-js.min.js`（60819 bytes），内含 `HmacSHA256` / `SHA256` / `AES` / `enc.Hex` / `enc.Utf8` / `mode.ECB`；**不含** `mode.CBC`、`pad.Pkcs7` 字面量
- flutter_js 桥：`packages/flutter_js/assets/js/fetch.js`、`__NATIVE_FLUTTER_JS__*`、`FLUTTER_NATIVEJS_*`
- 分隔符 `=====` 出现 2 次：`0x37f43`（短串，可能业务拼接）与 `0x42a56`（Dart `===== asynchronous gap =====`，**不是**签名）

`appsign256` 自身是 10 字节孤立 printable run，**不是**内嵌超长 JS 源码。

### 1.2 inferred — 最可能的形状

```
lzsign = hex( HMAC-SHA256(key, canonical(request)) )
URL   = path + "?" + sorted_or_original_query + "?lzsign=" + lzsign
        或 path + "?lzsign=" + lzsign
```

依据（均为邻接/命名，**不是**指令级证实）：

1. 名字 `appsign256` + 库内 `SHA-256` + `/HMAC` + crypto-js `HmacSHA256`
2. `{.*thisVal.*}` 紧贴 `appsign256` → 签名值可能先在 JS 模板里求，再挂到 URL
3. `?lzsign=` 与一条 MinghuaQU 40-hex **物理相邻**（见 §2）→ 该 11 字节 core 是密钥原料的最强候选
4. `appid` 与另一条 MinghuaQU 物理相邻 → 另一把 key 或同一派生输入的变体
5. Dio Interceptor 是挂查询参数的常规位置（`unverified` 直到 hook `onRequest`）

**不能**在静态层区分：纯 SHA-256 / HMAC-SHA256 / crypto-js 包装 / Dart pointycastle。三条路径的字符串都在库里。

### 1.3 unverified — 拼接顺序（待动态）

候选输入（字符串存在，**用法未证实**）：

| 片段 | 偏移 | 为何可疑 |
|---|---|---|
| 请求 path（`app/api/...`） | 多处 | 常规 URL 签名 |
| 已有 query（排序后） | — | 常规 |
| `current_timestamp` | `0x5e3ce` | 防重放 |
| `appid` | `0x68750` | 与 Minghua 相邻 |
| `=====` | `0x37f43` | 拼接分隔符（也可能是无关 UI/init 串） |
| body | — | 未见对应常量 |

**不要**用这些拼一个「已还原」实现去打服务端。

### 1.4 unknown

- 签名构造函数 / Interceptor 的 AOT 入口 VA
- HMAC vs SHA-256 vs JS 哪条真正执行
- key 是 Minghua core 原文、UTF-8 hex、MD5/SHA 派生，还是 COS 解密后再用
- canonical 是否含 method / body / headers（`Authorization` 在 `0x57fe4`，邻接 `sizeOfJSVal`，更像 JS 运行时而非业务头）
- 服务端是否校验 lzsign（无签名请求对 `api.lizimh.com` / `app.lizimh.com` 一律 openresty **404**，不能当「签名错误」读）

---

## 2. MinghuaQU 混淆串（observed）

固定插入段 `4d696e676875615175` = ASCII `"MinghuaQU"`。全库 6 条 40-hex，去掉 marker 后均为 **11 字节** core：

| file offset | 40-hex | core (22 hex / 11 bytes) | 邻接（printable） |
|---|---|---|---|
| `0x3a71c` | `b99b99b099b323e02709a4d696e6768756151751` | `b99b99b099b323e02709a1` | simvol / qal |
| `0x3c5aa` | `000e0d4d696e6768756151750cc03a4473d03679` | `000e0d0cc03a4473d03679` | iframeCsp |
| `0x617c4` | `1053cde42c14d696e67687561517533bf3f83345` | `1053cde42c133bf3f83345` | DartPerformanceMode |
| **`0x63893`** | `00f50b028e4d696e676875615175290472783fb1` | **`00f50b028e290472783fb1`** | **紧邻 `?lzsign=`** |
| **`0x68771`** | `002757a1114d696e6768756151755316c05e0bd4` | **`002757a1115316c05e0bd4`** | **紧邻 `appid`** |
| `0x70633` | `004d696e67687561517512d8f03431fce63b88f4` | `0012d8f03431fce63b88f4` | DartRuntimeHooks |

对 40-hex 做 marker 循环 XOR **没有**得到可读明文（`_scan_pool.py`）。  
**inferred**：这是插入式混淆，不是 XOR 壳；业务代码运行时 `replace("MinghuaQU" 的 hex, "")` 再 `hex.decode`。  
**unknown**：6 条 core 谁进 HMAC、是否再哈希、是否只是包 ID / 广告位 ID。

最强密钥候选（inferred，未动态验证）：

```
key_bytes = unhex("00f50b028e290472783fb1")   # 11 bytes，邻接 ?lzsign=
# 或 UTF-8 的 40-hex 原文 / 去插入后的 hex 字符串本身
```

11 字节不是 AES-128/256 标准长度，更像 HMAC 密钥或再派生输入，而不是直接 AES key。

---

## 3. 32-hex / AES 候选（observed，用途 unknown）

| offset | 32-hex | 邻接 |
|---|---|---|
| `0x41a1b` | `d51d01c8bcda16ff7157ceffb06277ec` | 在 `app/api/ad/reward/query`（`0x41863`）之后约 0x1b8 字节；中间夹着 `onReceivedIcon` 等无关串。**不是**「紧邻 query」的指令级证据，只是 rodata 距离近 |
| `0x33fac` | `5eeefca380d02919dc2c6558bb6d8a5d` | ImageShader / LIMIT |
| `0x45820` | `e87579c11079f43dd824993c2cee5ed3` | FavoriteStore3 / splash |
| `0x561ff` | `f8d992c74b29491d8a3e3fd5f07389d8` | GostR3410 / splashDidShowFailed |
| `0x58646` | `d6031998d1b3bbfebf59cc9bbff9aee1` | FavoriteRecall1 / remainingCount |
| `0x2dc55` 附近 | `db7c2abf62e35e668076bead208b`（28 hex） | InAppWebView `baseUrl` |

`aot-strings.md` 把 `d51d…` 标成「紧邻 query 的 AES key」——**本轮复核**：物理距离存在，但中间有其它 Dart 串，**降为 unverified AES 候选**，不要当已证实的广告 API 密钥。

pointycastle 椭圆曲线常量已排除（见 `aot-strings.md` §4）。

---

## 4. 主 API host（observed + inferred）

### 4.1 明文（observed）

广告：`admod.lizi.lat`、`adnet.lizi.lat`、`adnet.lizimh.com`（DNS 均失败）。  
业务 path 前缀：`app/api/*`（`configv2`、`ad/reward/query`、`ad/reward/progress`、`community/post/unlike`、`home/data` 等）。  
**没有** `https://api.…` 形式的主业务 host 明文。

远程配置 URL（observed）：

```
https://lz-1382057604.cos.ap-hongkong.myqcloud.com/5A6F4D2B7E9A1C3D8F0B2E4A6C8E0D2F4B6A8C0E2D4F6A8B0C2E4D6F8A0C2E4B.json
```

HTTP 200，body 为 64 字符 Base64 → 48 字节：

```
2b2118e7018c1b51ea85f500aebb7406eccb28d3d86583246d5328b9a28cc4fd43716efaace88ffaa9c93435ec37edc3
```

用 §3 的 AES-16、Minghua cores、md5/sha256 派生，ECB/CBC/CTR **均未**解出可读明文（`_decode_cos.py`）。COS 明文 = **unknown**。

### 4.2 DNS / HTTP 探针（observed，2026-11-24）

| host | DNS | `/app/api/health` 或 `configv2` |
|---|---|---|
| `api.lizimh.com` | `103.204.13.134`、`178.98.20.203` | openresty **404**（带或不带 `?lzsign=0` 一样） |
| `app.lizimh.com` | 同上 | 404 |
| `www.lizimh.com` / `m.lizimh.com` | Cloudflare | 404 |
| `lizi.lat` 系列 | 失败 | — |

官网 `https://www.lizimh.com/` 只有 Cloudflare 站点 + APK 下载链 `alicm.a.etoote.com/...apk`，无 API host。

**inferred**：`api.lizimh.com` / `app.lizimh.com` 是最强 host 猜测（与广告域 `lizimh.com` 同家族）。404 是路由/网关拒绝，**不能**证明签名算法对错，也**不能**证明这就是运行时 baseUrl。

**unknown**：运行时 baseUrl 是写死拼接、来自 `configv2`、还是 COS 解密。

---

## 5. 伪代码（假设，标 inferred）

以下**不是**反编译，只是把 §1–2 收成可被 Frida 证伪的形状：

```python
# inferred — DO NOT treat as recovered implementation
MINGHUA_MARKER = bytes.fromhex("4d696e676875615175")  # b"MinghuaQU"
NEAR_LZSIGN = "00f50b028e4d696e676875615175290472783fb1"

def deobfuscate(hex40: str) -> bytes:
    core = hex40.replace(MINGHUA_MARKER.hex(), "")
    return bytes.fromhex(core)

def lzsign_guess(path: str, query: dict, ts: str, appid: str, key: bytes) -> str:
    # canonical 顺序全部 unverified
    payload = path + "=====" + ts + "=====" + appid   # one of many guesses
    import hmac, hashlib
    return hmac.new(key, payload.encode(), hashlib.sha256).hexdigest()

# URL surface is observed:
#   url = f"{base}{path}?lzsign={sig}"
# JS alternative (also inferred):
#   crypto-js HmacSHA256(thisVal, key).toString(enc.Hex)
#   template '{.*thisVal.*}' sits next to appsign256
```

证伪条件：真实请求的 `lzsign` 长度不是 64 hex，或 hook 显示走的是 SHA-256 无 HMAC / 完全在 Dart 侧。

---

## 6. 关键偏移速查（observed）

| 符号 | file offset |
|---|---|
| `{.*thisVal.*}` | `0x57b8a` |
| `appsign256` | `0x57b9c` |
| `?lzsign=` | `0x63855` |
| Minghua near lzsign | `0x63893` |
| standalone `lzsign` | `0x66987` |
| `appid` | `0x68750` |
| Minghua near appid | `0x68771` |
| `current_timestamp` | `0x5e3ce` |
| `app/api/configv2` | `0x5a5ab` |
| `app/api/ad/reward/query` | `0x41863` |
| `d51d…` 32-hex | `0x41a1b` |
| `=====`（短） | `0x37f43` |
| `/HMAC` | `0x498c8` |
| `SHA-256` | `0x4b826` |
| `assets/js/crypto-js.min.js` 路径串 | `0x65dcc` |
| COS URL | `0x613d1`（见 `aot-strings.md`） |

`.text` 入口 VA：**unknown**（无 pp.txt，pool 引用无法绑定到这些串）。

---

## 7. 待动态验证（按性价比）

1. **Frida hook Dio Interceptor `onRequest`**  
   打印最终 URI、`lzsign`、headers、是否改 query。这是唯一能一次看清拼接顺序的点。
2. **hook flutter_js `evaluate` / `JavascriptRuntime`**  
   若签名在 JS，这里会看到 `appsign256` / `HmacSHA256` / `thisVal` 源码或入参。
3. **对照实验**  
   抓一条真实成功请求（未改包）。对同一 path：  
   - HMAC-SHA256(Minghua-near-lzsign core, path)  
   - HMAC-SHA256(core, path+ts)  
   - HMAC-SHA256(40-hex utf8, …)  
   - SHA-256(path+key)  
   与线上 `lzsign` 比。一次命中即可定算法；全否就停，改 hook，不要再盲猜 COS。
4. **baseUrl**  
   hook `Uri.parse` / Dio `BaseOptions.baseUrl` / SharedPreferences 里的 host 字段。不要再用无签名 GET 去猜 404。
5. **补齐静态（可选，需用户允许编译）**  
   用已有 `work/tools/blutter` + dartsdk v3.5.4 出 `pp.txt`，再把 `pp_refs.json` 的 81780 条引用绑到 `lzsign`/`appsign256`，才能给函数 VA。当前禁止安装/编译，故未做。

---

## 8. 结论（给后续实现用）

1. **observed**：业务请求用查询参数 `lzsign` 挂签；表面名字 `appsign256`；密钥原料高度可疑为 MinghuaQU 去插入后的 11 字节，尤其 `00f50b028e290472783fb1`。
2. **inferred**：HMAC-SHA256 → 64 hex；可能经 flutter_js + crypto-js，也可能纯 Dart pointycastle。Interceptor 负责写入 `?lzsign=`。
3. **unverified**：canonical 字符串、是否含 timestamp/appid/`=====`、AES 32-hex 是否参与签。
4. **unknown**：函数地址、主 host 运行时值、COS 48 字节明文、服务端是否真校验。
5. **对广告任务的含义**：客户端补丁改 lzsign 生成 **不能**当作完成条件；服务端 `ad/reward/*` 仍是权威。先动态抓一条真请求再决定要不要在客户端伪造进度。

辅助脚本（本轮，均 UTF-8）：`_scan_lzsign.py`、`_scan_pool.py`、`_decode_cos.py`、`_disasm_pool.py`、`pp_refs.json`。
