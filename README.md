<p align="center">
  <img alt="LiZi-Helper" src="android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png" width="128" />
</p>

<p align="center">
  <strong>LiZi-Helper — 栗子漫画每日任务辅助</strong>
</p>

<p align="center">
  <a href="./README.md">简体中文</a> | <a href="./README.en.md">English</a>
</p>

<p align="center">
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white" />
  <img alt="Dart" src="https://img.shields.io/badge/Dart-3.14-0175C2?logo=dart&logoColor=white" />
  <img alt="Platform" src="https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white" />
  <a href="./LICENSE"><img alt="License" src="https://img.shields.io/badge/License-MIT-green.svg" /></a>
</p>

> [!NOTE]
> 本项目仅供**技术研究与学习**使用，请遵守当地法律法规；用于违规用途的后果自负。

---

## 简介

LiZi-Helper 是栗子漫画的每日广告任务辅助 App：自动登录、并发领取、后台定时、历史统计。

核心设计：**Dart 侧不发 HTTP**——全部网络操作在 Java 侧执行，保证 UA 与请求形态和真实客户端一致；每账号独立凭证空间，并发领取互不串号。

## 功能

- **多账号管理** — 添加/搜索/分组/批量操作，账密自动换取 JWT
- **并发领取池** — 可配 1–20 线程同时领取，多号冷却互不阻塞
- **后台多账号定时** — 基于 `AlarmManager` 精确闹钟 + `WakeLock` + 前台服务 `RewardService`，直接读取 `lizi_store.json` 多账号并发扫尾，自动跳过当日已满账号，进度/完成双通知渠道；开机、覆盖安装、系统改时/改时区及精确闹钟权限变更时自动重建闹钟
- **历史统计** — 每次领取会话记录成败与返回码，按日统计并以热力图展示
- **备份恢复** — JSON 导出导入 + WebDAV 同步
- **外观与莫奈主题** — 12 套预设主题色，支持从首页自定义背景图提取莫奈主色；明暗模式、纸质拟物 + 奶白毛玻璃（`milk_glass`）与低性能模式开关、触觉反馈及全页面动效
- **自定义字体** — 内置 4 套开源中文字体（霞鹜文楷轻便版、寒蝉全圆体、朱雀仿宋、霞鹜漫黑，SIL OFL 1.1）按需加载，并支持导入本地 `.ttf`/`.otf` 字体
- **性能与高刷适配** — 原生 120Hz 高刷新率控制（适配 HyperOS / MIUI / ColorOS），退后台 `onTrimMemory` 内存回收与 2000 条会话上限裁剪

## 架构

```
├── lib/
│   ├── data/       # 账号存储（JSON 持久化）、莫奈取色（cover_palette.dart）、字体管理（font_manager.dart）、WebDAV 客户端
│   ├── native/     # MethodChannel 桥接：登录/领取/定时/高刷全部走 Java 侧
│   └── ui/         # 8 个页面（含外观页 appearance_page.dart）+ widgets/（纸面组件、奶白毛玻璃、动效、热力图）
├── assets/fonts/   # 4 套开源中文字体 + NOTICE.txt
└── android/app/src/main/java/com/lizi/helper/
    ├── LoginClient.java               # 账密换 JWT（UA 指纹模拟）
    ├── RewardService.java             # 前台服务：后台多账号定时并发扫尾
    ├── HelperPlugin.java              # Channel 分发 + 并发线程池 + 闹钟调度
    ├── HighRefreshRateController.java # 原生 120Hz 高刷控制
    ├── MainActivity.java              # 高刷入口与内存回收
    └── BootReceiver.java              # 开机/覆盖安装/改时区等场景重建闹钟
```

## 快速开始

从 [Releases](https://github.com/jiujiu532/LiZi-Helper/releases) 下载分 ABI 安装包（v1.1.0 起按架构拆分）：

- 绝大多数现代手机：`lizi-helper-1.1.0-arm64-v8a.apk`（推荐）
- 32 位旧机型：`lizi-helper-1.1.0-armeabi-v7a.apk`
- 模拟器 / x86_64 设备：`lizi-helper-1.1.0-x86_64.apk`

需要 Android 7.0+（minSdk 24）。

## 从源码构建

```bash
flutter build apk --release
# 产物: build/app/outputs/apk/release/app-release.apk

flutter build apk --release --split-per-abi
# 已启用 R8 混淆与资源压缩（isMinifyEnabled / isShrinkResources），按 ABI 输出精简包

flutter test
# 运行单元测试
```

需要 Flutter 3.50+ / Dart 3.14+。签名：`android/app/build.gradle.kts` 里读取本地 keystore（不入库），自行替换为你的签名配置。

## 安全说明

本仓库不含密码、完整 JWT、keystore 与任何真实账号信息；测试账号已匿名化处理，本地工具目录均通过 `.gitignore` 排除。若你复现本项目，请注意不要将密钥或抓包文件提交到公开仓库。

## License

[MIT](./LICENSE)。内置开源字体遵循 SIL OFL 1.1，详见 [`assets/fonts/NOTICE.txt`](./assets/fonts/NOTICE.txt)。
