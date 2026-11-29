# LiZi

栗子漫画竞赛辅助工作区：APK 广告跳过补丁研究 + Flutter 领奖辅助 App。

## 目录

```
lizi_helper/     Flutter 领奖辅助 App（com.lizi.helper，Java Channel 桥接 LoginClient/RewardService）
tools/           逆向工具脚本（抓包、Frida hook、自动领奖）与签名 keystore
research/        逆向实验现场（jadx 反编译、mitm 证书、取证备份），不入库
reference/       本地参考资料（Wenku8 Flutter 源码），不入库
```

## 构建辅助 App

```bash
cd lizi_helper
flutter build apk --release
```

产物在 `lizi_helper/build/app/outputs/apk/release/app-release.apk`，签名配置见 `android/key.properties`。

## 管理方式

本项目用 [Trellis](https://github.com/) 管理任务与规范，工作流见 `AGENTS.md` 与 `.trellis/workflow.md`。
