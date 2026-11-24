# Frida 动态环境检查（2026-11-24）

目标设备：MuMu `127.0.0.1:7555`（另有同机第二通道 `127.0.0.1:16384`，`product:wukong` / `model:PGEM10`）。包名 `com.hbsclj.uth`。本轮**未安装任何包、未启动应用、未启动 frida-server**。

声明标签：`observed` = 本轮命令输出；`inferred` = 由观察推导；`unverified` = 未在本轮复现。

## 1. 本机工具链

| 项 | 结果 | 标签 |
|---|---|---|
| `frida --version` | `17.27.4` | observed |
| `pip show frida` | 17.27.4，`D:\Program Files\Python312\Lib\site-packages` | observed |
| `pip show frida-tools` | 14.13.2 | observed |
| `python -c "import frida"` | 模块 17.27.4 | observed |
| `frida-ps` / `frida-trace` | 在 PATH（`Python312\Scripts`） | observed |
| Java bridge | `frida_tools/bridges/java.js` 存在，约 237079 字节。Frida 17+ CLI 会自动注入；裸 `Session.create_script` 必须手动拼接 | observed |
| `work/tools` | 仅 `blutter/`；无独立 `frida-server` 二进制。相关文件只有 blutter 的 `scripts/frida.template.js`、`FridaWriter.cpp/.h` | observed |

apk-reverse `doctor.py --json`：`frida_dynamic` / `frida_rpc` 标为 **reduced — device_frida_server**（doctor 扫进程列表为空）。静态/重打包工具链可用。doctor 默认 target 选了 `127.0.0.1:16384`，本任务一律用 `7555`。

## 2. 设备 CPU / ABI

命令：`adb -s 127.0.0.1:7555 shell getprop …`、`uname`、`cat /proc/cpuinfo`。

| 项 | 值 | 标签 |
|---|---|---|
| `ro.product.cpu.abi` | `x86_64` | observed |
| `ro.product.cpu.abilist` | `x86_64,arm64-v8a,x86,armeabi-v7a,armeabi` | observed |
| `ro.build.version.release` / sdk | 12 / 32 | observed |
| `uname -m` / `uname -a` | `aarch64`（内核 5.4.32-perf） | observed |
| `/proc/cpuinfo` | GenuineIntel，`12th Gen Intel(R) Core(TM) i7-12800HX` | observed |
| `ro.dalvik.vm.native.bridge` | `libnb.so` | observed |
| `persist.sys.nativebridge` / `ro.enable.native.bridge.exec` | `1` / `1` | observed |
| zygote | `zygote64_32`，主/副服务均 running | observed |
| `su -c id` | `uid=0(root)` | observed |

**推断（inferred）**：这是 MuMu 的 x86_64 用户态 + ARM 翻译（native bridge）。ART/Java 走 x86_64；APK 只有 `arm64-v8a` so（见下），Flutter/`libapp.so`/`libSecShell.so` 会走 `libnb.so`。Java 层 Frida hook 应对准 **x86_64 frida-server**；Dart AOT 的 native hook 才需要考虑翻译层，本轮不做。

## 3. 设备上的 frida-server

```
/data/local/tmp/frida-server
-rwxr-xr-x  shell shell  172224664  2026-11-23 23:37
md5 6837ad9ac3cda8230f820930c3fa2586
file: ELF shared object, 64-bit LSB x86-64, dynamic (/system/bin/linker64), for Android 21, NDK r29
内嵌 JSON: {"type":"frida","name":"frida-server","version":"17.27.4","architecture":"x86_64"}
```

| 项 | 结果 | 标签 |
|---|---|---|
| 文件存在 | 是 | observed |
| 版本 vs 本机 | 均为 17.27.4，对齐 | observed |
| ABI | x86-64，与 `ro.product.cpu.abi` 一致 | observed |
| 进程 | `ps -A` 无名匹配 `frida`/`gum`/`linjector` | observed |
| 监听 | `ss`/`netstat` 无 27042/27043 | observed |
| USB gadget | `frida-ls-devices` 把 `127.0.0.1:7555` 列为 **usb / Android 12**；`frida-ps -D 127.0.0.1:7555` 能列出 Lawnchair 等进程 | observed |

**推断（inferred）**：二进制已推到设备但**未常驻运行**。Frida 17 的 USB/ADB gadget 仍能列进程（本轮 `frida-ps` 成功），但 doctor 按「独立 frida-server 进程」判定为 reduced。正式 spawn 目标应用前，仍建议 `su` 拉起 `/data/local/tmp/frida-server`（需用户确认后再做）。

注意：MuMu 的 `su` 不接受粘在一起的短选项。必须 `adb shell "su -c 'ls /data/local/tmp'"`，不能 `su -c ls /data/local/tmp`（会被解析成 `su -c ls` 的非法 id）或 `su -c "ls -la …"`（`-la` 被当成 su 选项）。

## 4. 目标 APK 安装状态

| 检查 | 结果 | 标签 |
|---|---|---|
| `pm path com.hbsclj.uth` | 空，exit 1 | observed |
| `pm list packages` 过滤 `hbsclj\|lizi\|uth` | 无匹配 | observed |
| `frida-ps -D 127.0.0.1:7555 -a` | 无该包 | observed |
| 本机对照样本 | `D:\Python\栗子漫画\work\sample.apk` 存在，26870863 字节（2026-11-24 12:08） | observed |
| 样本 ABI | 仅 `lib/arm64-v8a/`（13 个 .so，含 `libapp.so` / `libSecShell.so` / `libSecShell-x86.so` / `libstub.so`），**无** `lib/x86_64` | observed |

**未安装，本轮不装、不 pull。** 装上之后才能 `pm path` 再 `adb pull` 与 `work/sample.apk` 对照哈希。

同机 `127.0.0.1:16384` 的 abi / uname / `pm path` 与 7555 一致，视为同一模拟器的第二条 adb 端口。

## 5. 对 hook 草稿的含义

1. Java 层 hook 可行：root + 版本对齐的 x86_64 `frida-server` 已在 `/data/local/tmp`。SecShell/Dex2C 会推迟真实 dex 加载，脚本用 `Java.perform` + 缺类重试，不依赖明文 smali。
2. Dart 业务（`anythink_sdk` 通道、`lzsign`、SP 键）在 `libapp.so`。Java 侧只能看到 MethodChannel / SharedPreferences / 广告 SDK 的 OkHttp；**Dart `dart:io` 主 API 不一定走 OkHttp**（见 hook 脚本注释）。
3. Frida 17：用官方 CLI（`frida -D 127.0.0.1:7555 -l …`）会带 Java bridge；自写 injector 必须前置 `frida_tools/bridges/java.js`。
4. spawn 目标应用前先装 APK，并确认 `frida-server` 常驻（本轮都没做）。

## 6. 下一步（需用户确认后才执行）

见本回复末尾「安装/操作清单」。脚本已写到 `work/frida/hook-ad.js`，**未 attach、未 spawn**。
