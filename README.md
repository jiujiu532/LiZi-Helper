# LiZi-Helper

栗子漫画（竞赛沙箱样本）的每日广告任务辅助 App：自动登录、并发领取、定时执行、历史统计。

> ⚠️ 本项目为**个人竞赛研究用途**，针对授权赛题样本做客户端行为研究。不用于任何生产环境或第三方商业服务。

## 功能

- **多账号管理** — 添加/搜索/分组/批量操作，账密自动换取 JWT
- **并发领取池** — 可配 1–20 线程同时领取，多号冷却互不阻塞
- **定时任务** — 每天固定时刻或固定间隔自动领取（WorkManager 闹钟）
- **历史统计** — 每次领取会话记录成败与返回码，热力图展示
- **备份恢复** — JSON 导出导入 + WebDAV 同步
- **纸质拟物 UI** — Material 3 + 自绘纸面组件（转盘、纸屑动效）

## 构建

```bash
cd lizi_helper
flutter build apk --release
```

- 产物：`lizi_helper/build/app/outputs/apk/release/app-release.apk`
- 要求：Flutter 3.50+ / Dart 3.14+，`minSdk 24`
- 签名：`android/app/build.gradle.kts` 里读取本地 keystore（不入库），自行替换为你的签名配置

## 架构

```
lizi_helper/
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

**设计原则**：Dart 侧不发 HTTP，全部网络操作在 Java 侧执行（保证 UA 与请求形态与真实客户端一致）；每账号独立凭证空间，并发领取互不串号。

## 逆向研究

`.trellis/tasks/` 保存了完整的研究档案：MITM 抓包、transId 篡改实验、并发冷却探测、Frida 对抗记录。工具脚本（抓包、Frida hook、C2 自动刷）在本地 `tools/`，不入库。

## 管理方式

用 [Trellis](https://github.com/) 管理任务与规范，工作流见 `AGENTS.md` 与 `.trellis/workflow.md`。

## License

个人研究项目，未设开源许可。仅供学习交流。
