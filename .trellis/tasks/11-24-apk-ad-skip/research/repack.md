# 重打包 / 重签名调研（不实际重打包）

样本：`D:\Python\栗子漫画\work\sample.apk`  
解包：`D:\Python\栗子漫画\work\unpack\`  
包名：`com.hbsclj.uth` / versionCode 19 / versionName 1.1.7  
minSdk 24 / targetSdk 34  
壳：SecShell + npmanager Dex2C v3.2.2  
工具：apktool 3.0.3、apksigner（Android-Tools）、zipalign、JDK 21  
设备：MuMu `127.0.0.1:7555`（另有 `127.0.0.1:16384`，同机双串口）

声明：本文件只做调研。未执行 `apktool b`、未 zipalign 新包、未 apksigner sign、未安装。

---

## 0. 能力与门控（apk-reverse）

G1 交付物（本阶段）：一份可执行的重打包方案 + 风险清单，**不是**已安装 APK。  
G2 doctor.py：`repack_signed` / `static_apktool` / `smali_roundtrip` 可用；设备已连且 root。`rasc` 缺失不影响本调研。  
G3：明文 dex 只有 11 个 SecShell stub；业务在 Flutter `libapp.so` + Dex2C native。  
G4：零改动对照尚未做（本阶段禁止重打包）。

---

## 1. SecShell stub 层签名校验（11 个 smali）

路径：`work/unpack/smali/com/SecShell/SecShell/`，恰好 11 个文件：

| 文件 | 角色 |
|---|---|
| `AW.smali` | Application：`attachBaseContext` 里 `System.loadLibrary("SecShell"` 或 `"SecShell-x86")`，再调 `H.attach` |
| `H.smali` | 壳入口，大量 **native**（attach/b/bb/c/d/e/f/g/h/i/j/k/l/m/mu/n/o/p/q 等） |
| `H$a.smali` | Handler |
| `AP.smali` | AppComponentFactory |
| `CP.smali` | ContentProvider（`clinit` 调 `AW.a()`） |
| `c.smali` | PathClassLoader 子类 |
| `a.smali` / `a$a` / `a$b` / `a$c` | 反射 / DexFile 挂载 |
| `b.smali` | ServiceConnection |

### 1.1 Java stub 层（observed：absent）

在上述 11 个 smali 内搜索：

- `GET_SIGNATURES` / `GET_SIGNING_CERTIFICATES`
- `getPackageInfo` / `getSigningInfo` / `getSigningCertificateHistory`
- `signatures` / `toCharsString` / `hasSigningCertificate` / `checkSignatures`
- `PackageManager`（除 `ApplicationInfo` 类型签名外）

**无命中。**  
`AP.smali` 里唯一的 `Landroid/content/pm/` 是 `instantiateClassLoader(..., ApplicationInfo)` 的 API 签名，不是读证书。

明文 stub **不做** Java 层 `PackageManager` 签名校验。这只覆盖这 11 个文件，不覆盖：

- 隐藏 dex（壳解密后再加载的真实 Java）
- `libSecShell.so` / `libstub.so` native
- Flutter `libapp.so`

### 1.2 native 层（observed 部分 / inferred 风险）

`libSecShell.so`（1.20 MB）字符串（observed）：

- `JNI_OnLoad`
- minizip 族：`zipOpen` / `zipOpen2` / `open_zip` / `open_zip_infile` / `open_zip_buffer` / `setup_zipres`
- `dvmJarFileOpen_stub`
- `file_hash`、`crc32`、`get_crc_table`
- 无明文 `getPackageInfo` / `PackageManager` / `GET_SIGNATURES` / `X509` / `APK Sig Block`

`libstub.so`（315 KB）字符串（observed）：

- `JNI_OnLoad`
- `java/security/spec/X509EncodedKeySpec`、`PKCS8EncodedKeySpec`
- `RSA/ECB/PKCS1Padding`
- 内嵌 RSA 私钥 PEM 头：`MIICdQIBADANBgkqhkiG9w0BAQEFAASCAl8w...`（壳自用密钥，不是 APK 签名证书）
- JNI 签名含 `Lcom/lizi/ay;` / `Lcom/lizi/iH;`（与 manifest 里 `com.lizi.m/me/mf` 一致，Dex2C 落地类）

**推断（inferred，非 observed）：**

1. SecShell 典型会在 native 里校验 APK 签名块 / ZIP CRC / `file_hash`。Java stub 没有校验 ≠ 壳不校验。
2. `file_hash` + minizip + `crc32` 说明壳会打开 APK ZIP 并算哈希。重签会改 APK Signing Block（v2/v3）和 `META-INF/*.SF/*.RSA`，**极大概率被 native 发现**。
3. 真正的签名读取可能走 JNI `CallStatic*Method` 动态找 `PackageManager`，字符串被混淆成 `p81F1AFC9...` 这类哈希符号，静态搜不到不等于没有。

结论标签：

| 层 | 签名校验 | 标签 |
|---|---|---|
| 11 个 SecShell smali | 无 Java `PackageManager` 读证书 | observed / absent |
| 隐藏 dex | 未知（未 dump） | unknown |
| `libSecShell.so` | 有 ZIP/hash/crc，无明文 PM API | observed 结构；校验行为 inferred |
| `libstub.so` | 有 RSA/X509 但像 Dex2C 自用密钥 | observed 字符串；用途 inferred |
| 服务端是否验签名 | 未测 | unknown |

skill 规则：多数壳把「你自己重签」视为篡改。默认按 **native 会拒绝新证书** 规划，而不是赌 Java stub 没有就安全。

---

## 2. apktool.yml 与资源重编译

文件全文（observed，无更多字段）：

```yaml
version: 3.0.3
apkFileName: sample.apk
usesFramework:
  ids:
  - 1
sdkInfo:
  minSdkVersion: 24
  targetSdkVersion: 34
versionInfo:
  versionCode: 19
  versionName: 1.1.7
resourcesInfo:
  packageId: 127
doNotCompress:
- arsc
- jpg
- png
- webp
- assets/dexopt/baseline.prof
- assets/dexopt/baseline.profm
```

要点：

- **没有** `useAapt2:` 键。apktool 3.0.3 默认走 aapt2。本机有 `D:\APP\Work\Android-Tools\build-tools\android-14\aapt2.exe`。
- **没有** `sparseResources` / `compressionType` / `unknownFiles`。
- `doNotCompress` 含 `arsc`，重建时 `resources.arsc` 应保持 STORED。这是安装门槛，不是「无损保留原字节」。
- `resources.arsc` 原包：STORED + 4 字节对齐（见 §3）。`apktool b` 会 **重编码** arsc，即使没改 res。原字节无法保证。
- 原包 `lib/*.so` 全部 DEFLATE（`extractNativeLibs="true"`），yml **未**把 so 列入 `doNotCompress`。这与原包一致，重建后 so 继续压缩即可。
- 原包 `AndroidManifest.xml` 是 DEFLATE，不是 STORED。skill 文档写「manifest 必须 STORED」是保守规则；本包官方就是压缩的。重建后 aapt2 可能改压缩方式，属于布局变化。

资源策略：

| 改动范围 | 建议 | 原因 |
|---|---|---|
| 只改 dex / 只换 so | **不要** `apktool b`；在原 ZIP 里替换条目，保留 compress_type | 全量重建会改 arsc 路径名、ZIP 偏移、签名块，壳 `file_hash` 几乎必炸 |
| 必须改 manifest | 才用 `apktool b`；接受资源重编码 | 改二进制 AXML 字符串池更容易装上就崩 |
| 对照实验 | 零补丁走同一条流水线 | 分不清是壳拒签还是流水线把 arsc 对齐搞坏 |

`resources.arsc` 可无损保留？**可以，前提是不跑 apktool 资源编解码，只复制原条目。** `apktool b` 不能无损。

---

## 3. original/META-INF 与签名方案

`work/unpack/original/META-INF/`：

| 文件 | 作用 |
|---|---|
| `MANIFEST.MF` | v1 JAR 清单。`Built-By: Signflinger` / `Created-By: Android Gradle 8.0.2` |
| `ZHOU.SF` | v1 签名文件。`X-Android-APK-Signed: 2,3` |
| `ZHOU.RSA` | PKCS#7，签名者 `CN=zhou, L=cn, C=cn` |

原包 `apksigner verify --verbose --min-sdk-version 24 --max-sdk-version 34`（observed）：

```
Verifies
Verified using v1 scheme (JAR signing): false
Verified using v2 scheme (APK Signature Scheme v2): true
Verified using v3 scheme (APK Signature Scheme v3): true
Verified using v3.1: false
Verified using v4: false
Signer #1 certificate DN: CN=zhou, L=cn, C=cn
SHA-256: 745393ccd8d25240f2cb4b8af42737c5cf00864cc3301b56d772d86cc36dc341
SHA-1:   ff6ddfdd55c912fc722fb03fe97f31e5defc540f
MD5:     71c7b4ab43cbaf4fd934b8492ce260e1
RSA 2048
```

说明：

- **有效方案是 v2 + v3**（observed）。`ZHOU.SF` 的 `X-Android-APK-Signed: 2,3` 与此一致。
- 默认 / minSdk 24 下 v1 显示 `false`：skill 已说明 `apksigner verify` 按 APK 自己的 minSdk 选方案。minSdk 24 起安装不强制 v1。
- `--min-sdk-version 1` 会报：`ZHOU.RSA` 的 SHA-256+RSA 在 API 9–17 不受支持。这是历史 API 限制，**不是**原包坏了。本包 minSdk=24，忽略。
- `keytool -printcert`：证书 2017-04-21 起，有效期到 3019；指纹与 apksigner 一致。算法显示 SHA1withRSA 是 PKCS#7 证书字段；APK 的 v1 digest 实际是 SHA-256（`SHA-256-Digest-Manifest`）。
- 签名者别名 `ZHOU`，不是 `CERT`。重签后应变成新 keystore 的 `.SF/.RSA`，**不得**留下 `ZHOU.*`。
- `META-INF/services/p1.h0`、`u1.v` 是 R8 混淆后的 ServiceLoader，**必须保留**（skill P1：禁止整目录删 META-INF）。只剥 `MANIFEST.MF` / `*.SF` / `*.RSA` / `*.DSA` / `*.EC`。

### ZIP 压缩与对齐（原包，observed）

`zipalign -c -v 4 sample.apk` → **Verification successful**。

关键条目（按 local header 真实 data_off）：

| 条目 | compress | data_off % 4 | 备注 |
|---|---|---|---|
| `resources.arsc` | STORED (0) | 0 | extra 1 字节垫齐；Android 11+ 安装硬条件 |
| `AndroidManifest.xml` | DEFLATE | 1 | 官方就是压缩 |
| `classes.dex` | DEFLATE | 3 | 压缩条目不要求 4 对齐 |
| `lib/arm64-v8a/*.so` | **全部 DEFLATE** | 不等 | `extractNativeLibs="true"`，安装时解压到 `/lib`，不要求 APK 内 page-align |

原包 **没有** uncompressed `lib/*.so`，所以 4096 对齐不是本包的安装条件。不要把 so 改成 STORED，除非明确要 `extractNativeLibs=false`（会扩大壳指纹面）。

---

## 4. 重打包风险与方案

### 4.1 壳对 ZIP / 签名的要求（综合）

| 项 | 原包事实 | 重打建议 | 强度 |
|---|---|---|---|
| 签名方案 | v2+v3 有效；v1 文件在但 minSdk24 不强制 | **v1+v2+v3 都开**（skill 默认；MuMu Android 12 / SDK 32 吃 v2/v3） | observed 原包；建议 inferred |
| v1 是否必须 | 安装侧不必须 | 仍建议打开，给旧校验路径留 JAR 签名 | inferred |
| `resources.arsc` | STORED + 4-byte align | 必须保持，否则 `INSTALL_FAILED` `[-124]` | observed + skill |
| `lib/*.so` | DEFLATE + extractNativeLibs=true | 保持压缩；不要无故改 flag | observed |
| ZIP 偏移 / extra | 多条目 local extra=24 或 0 | 全量 apktool 会重排偏移；壳 `file_hash`/`crc32` 可能绑布局 | inferred |
| 证书指纹 | `CN=zhou` SHA-256 `745393cc...` | 新 keystore 必变。native 若验签会拒 | inferred（Java stub 无读证书） |
| META-INF/services | 2 个混淆服务 | 禁止整目录删除 | observed |
| Dex2C | 业务在 so，不在明文 dex | 改 Java 广告逻辑几乎无效；改 dex stub 也碰壳哈希 | inferred，见 shell-and-dex.md |
| 对照包 | 未做 | 先做 **零改动** 原 ZIP 只重签 | skill G4，尚未做 |

### 4.2 推荐路线（按风险升序）

**路线 A — 原 ZIP 替换 + 重签（优先，若将来只动 dex/so）**

1. 复制 `sample.apk`。
2. 只替换改过的 `classes.dex` / 某个 so；`compress_type`、时间戳尽量保持。
3. 剥签名产物：`META-INF/MANIFEST.MF`、`META-INF/ZHOU.SF`、`META-INF/ZHOU.RSA`。保留 `META-INF/services/*` 和 androidx version 文件。
4. 确认 `resources.arsc` 仍 STORED 且 data_off % 4 == 0。
5. `zipalign -p -f 4`（若替换后对齐仍过可跳过；zipalign 会改布局，壳敏感时优先用 `scripts/repack.py` 直接写出对齐包）。
6. apksigner v1+v2+v3。
7. **先装零补丁对照**，再装补丁包。

**路线 B — `apktool b` 全量重建（仅当必须改 manifest / 资源）**

1. `apktool b work/unpack -o work/unsigned.apk`
2. 对齐 + 签名（命令见下）。
3. 预期：arsc 重编码、res 短名还原、ZIP 全变。壳 `file_hash` 几乎必触发。此路线更像「脱壳后再打」而不是「带壳热补」。

**路线 C — 不重打包（G1 备选）**

若对照包（只重签、零补丁）启动即死 / 弹篡改：重打包被壳挡住。改走 LSPosed/Frida 模块，或只分析 `libapp.so`（广告逻辑在 Dart）。不要第三次换签名参数硬闯。

### 4.3 apksigner 命令草案（未执行）

工具：

- zipalign：`D:\APP\Work\Android-Tools\zipalign.cmd`（或 `build-tools\android-14\zipalign.exe`）
- apksigner：`D:\APP\Work\Android-Tools\apksigner.cmd`
- uber-apk-signer 备用：`D:\APP\Work\Android-Tools\smali\uber-apk-signer-1.3.0.jar`（`-o` 与 `--overwrite` 互斥；已签名包会静默跳过）
- 禁止 `jarsigner`：会重压缩，毁掉 arsc 对齐。

一次性 keystore（尚未生成，需用户确认后再跑）：

```bash
keytool -genkeypair -v \
  -keystore "D:/Python/栗子漫画/work/ks.jks" \
  -alias lizi \
  -keyalg RSA -keysize 2048 -validity 36500 \
  -storepass android -keypass android \
  -dname "CN=lizi, OU=dev, O=dev, L=NA, ST=NA, C=NA"
```

对齐 + 签名 + 校验：

```bash
# 1) 对齐（4 字节；page-align so 对本包不需要）
"D:/APP/Work/Android-Tools/zipalign.cmd" -p -f 4 \
  "D:/Python/栗子漫画/work/unsigned.apk" \
  "D:/Python/栗子漫画/work/aligned.apk"

# 2) 独立检查
"D:/APP/Work/Android-Tools/zipalign.cmd" -c -v 4 \
  "D:/Python/栗子漫画/work/aligned.apk"

# 3) 签名：v1+v2+v3（与原包 v2+v3 对齐，并补 v1）
"D:/APP/Work/Android-Tools/apksigner.cmd" sign \
  --ks "D:/Python/栗子漫画/work/ks.jks" \
  --ks-key-alias lizi \
  --ks-pass pass:android \
  --key-pass pass:android \
  --v1-signing-enabled true \
  --v2-signing-enabled true \
  --v3-signing-enabled true \
  --v4-signing-enabled false \
  --out "D:/Python/栗子漫画/work/signed.apk" \
  "D:/Python/栗子漫画/work/aligned.apk"

# 4) 校验必须带 SDK 范围，否则 minSdk>=24 时 v1 显示 false 会误导
"D:/APP/Work/Android-Tools/apksigner.cmd" verify \
  --print-certs --verbose \
  --min-sdk-version 24 --max-sdk-version 34 \
  "D:/Python/栗子漫画/work/signed.apk"
```

安装（证书与已装包不同必须先卸；目前设备上 **没有** 已装包，见 §5）：

```bash
C:/dev-tools/platform-tools/adb.exe -s 127.0.0.1:7555 install -r -t \
  "D:/Python/栗子漫画/work/signed.apk"
# OEM 拦截时走 root：
# adb -s 127.0.0.1:7555 push signed.apk /data/local/tmp/signed.apk
# adb -s 127.0.0.1:7555 shell "su -c 'pm install -r -g -d /data/local/tmp/signed.apk'"
```

验证清单（将来真正重打时）：

1. `apksigner verify`（带 24–34）通过，v2/v3 为 true。
2. 新包里 **没有** `ZHOU.SF` / `ZHOU.RSA`。
3. `META-INF/services/` 条目数与原包相同（2）。
4. `resources.arsc` STORED 且 4 对齐。
5. 安装成功；进程存活；无 `VerifyError` / 壳自杀（对照包先过）。
6. 哈希设备上的 apk，确认跑的是刚装的那份。

### 4.4 风险清单

1. **Native 签名 / ZIP 哈希（最高）**  
   Java stub 无 PM 读证书；`libSecShell.so` 有 `file_hash`/`crc32`/minizip。只重签零补丁对照若秒退，即可判定壳绑原证书或 ZIP 布局。标签：inferred，需对照实验。

2. **全量 apktool 重建改变指纹面**  
   arsc 重编码、res 改名、偏移全变。带壳包应优先 ZIP 内替换。

3. **`[-124]` arsc 未 STORED 或未 4 对齐**  
   targetSdk 34，Android 12 设备会拒装。用 zipalign / repack.py 的 alignment gate，不要 jarsigner。

4. **删光 META-INF**  
   会丢掉 `services/p1.h0`、`u1.v`。只剥签名文件。

5. **证书派生密钥**  
   明文 smali 无 `toCharsString`/`signatures[0]`。隐藏 dex 与 Dart 未排除。若重签后 UI 正常但签名请求全失败，再跑 `sig_probe.py --live`。当前：unknown。

6. **Dex2C / 隐藏 dex**  
   改 11 个 stub 几乎改不到广告。广告在 `libapp.so`。重打包若只为 smali 补丁，目标层可能错了（R4）。

7. **`extractNativeLibs=true` + 压缩 so**  
   保持即可。改成 false 或 STORED so 会改变 mmap 路径，壳可能当异常。

8. **覆盖安装签名冲突**  
   设备当前未装本包。一旦装过官方包，换 key 必须先 `pm uninstall`（清数据）。

9. **对照包未做**  
   在宣称「壳拒签」之前，必须有零补丁同流水线结果。本文件不算完成重打包，只算方案。

10. **v1 显示 false 的误读**  
    校验务必 `--min-sdk-version 24 --max-sdk-version 34`。

---

## 5. 设备安装状态

命令（observed）：

```text
C:/dev-tools/platform-tools/adb.exe -s 127.0.0.1:7555 shell pm path com.hbsclj.uth
```

结果：

- 设备在线：`127.0.0.1:7555` 与 `127.0.0.1:16384`，均为 `product:wukong model:PGEM10`，root uid=0。
- `pm path com.hbsclj.uth`：空输出，进程退出码 **1**（两台串口皆如此）。
- `pm list packages` 可列出系统包；`grep hbsclj|lizi|uth` 无匹配。
- `dumpsys package com.hbsclj.uth`：无包记录（只有 domain verification 失败一类空包输出）。

**结论（observed）：`com.hbsclj.uth` 未安装。** 将来第一次安装不需要先卸载；没有可保留的登录数据。

---

## 6. 结论（给后续实现）

1. Stub 层 **没有** Java 签名校验；不能据此认为重签安全。
2. 原包签名 = **v2 + v3**（v1 文件在，minSdk 24 安装不靠它）。重签草案开 **v1+v2+v3**，`apksigner` 不要 `jarsigner`。
3. `resources.arsc` 必须 STORED + 4 对齐；yml 的 `doNotCompress: arsc` 能帮 apktool，但全量重建仍会改 arsc 内容。
4. 带壳优先 **原 ZIP 替换**；`apktool b` 当最后手段。
5. 设备空窗，适合先装 **零补丁对照包** 看壳是否接受新证书。
6. 广告补丁主战场仍是 `libapp.so`，不是这 11 个 smali。重打包是安装通道，不是跳广告的充分条件。

下一步（需用户明确允许后才执行，本文件不执行）：生成 keystore → 零补丁对照重签 → 安装到 `127.0.0.1:7555` → 看 20s 内是否活着。对照失败则停，改 Frida/模块路线。
