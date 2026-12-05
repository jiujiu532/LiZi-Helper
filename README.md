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
> 本项目针对**授权竞赛沙箱样本**做客户端行为研究，仅供**技术研究与学习**使用，不用于任何生产环境或第三方商业服务；用于违规用途的后果自负。

---

## 简介

LiZi-Helper 是栗子漫画（竞赛沙箱样本）的每日广告任务辅助 App：自动登录、并发领取、定时执行、历史统计。

核心设计：**Dart 侧不发 HTTP**——全部网络操作在 Java 侧执行，保证 UA 与请求形态和真实客户端一致；每账号独立凭证空间，并发领取互不串号。

## 功能

- **多账号管理** — 添加/搜索/分组/批量操作，账密自动换取 JWT
- **并发领取池** — 可配 1–20 线程同时领取，多号冷却互不阻塞
- **定时任务** — 每天固定时刻或固定间隔自动领取（WorkManager 闹钟）
- **历史统计** — 每次领取会话记录成败与返回码，热力图展示
- **备份恢复** — JSON 导出导入 + WebDAV 同步
- **纸质拟物 UI** — Material 3 + 自绘纸面组件（转盘、纸屑动效）

## 架构

```
├── lib/
│   ├── data/       # 账号存储（JSON 持久化）、WebDAV 客户端
│   ├── native/     # MethodChannel 桥接：登录/领取/定时全部走 Java 侧
│   └── ui/         # 7 个页面 + widgets/（纸面组件、动效、热力图）
└── android/app/src/main/java/com/lizi/helper/
    ├── LoginClient.java     # 账密换 JWT（UA 指纹模拟）
    ├── RewardService.java   # 前台服务：定时领取
    ├── HelperPlugin.java    # Channel 分发 + 并发线程池
    └── BootReceiver.java    # 开机重建闹钟
```

## 快速开始

从 [Releases](https://github.com/jiujiu532/LiZi-Helper/releases) 下载 `lizi-helper-1.0.0.apk` 安装即可，需要 Android 7.0+（minSdk 24）。

## 从源码构建

```bash
flutter build apk --release
# 产物: build/app/outputs/apk/release/app-release.apk
```

需要 Flutter 3.50+ / Dart 3.14+。签名：`android/app/build.gradle.kts` 里读取本地 keystore（不入库），自行替换为你的签名配置。

## 逆向研究

研究档案（MITM 抓包、transId 篡改实验、并发冷却探测、Frida 对抗记录）与工具脚本（抓包、Frida hook、C2 自动刷）仅保留在本地，不入库。

## 安全说明

本仓库不含密码、完整 JWT、keystore 与任何真实账号信息；测试账号已匿名化处理，本地任务管理与逆向研究目录均通过 `.gitignore` 排除。若你复现本项目，请注意不要将密钥或抓包文件提交到公开仓库。

## License

[MIT](./LICENSE)
