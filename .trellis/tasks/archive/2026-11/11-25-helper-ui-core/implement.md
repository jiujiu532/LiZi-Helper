# 执行：helper-ui-core

依赖：无。本 child 是其它 child 的前置。

1. `flutter create work/lizi_helper --org com.lizi --project-name lizi_helper --platforms android`
2. 改 applicationId 为 `com.lizi.helper`，minSdk 24，接入现有 keystore
3. 拷贝 `LoginClient`/`RewardService`/`BootReceiver` 进 `android/`；`HelperPlugin` Channel
4. 读 `cfg` 迁移；Dart store v1（可先单账号数组）
5. Material 3 首页
6. `flutter analyze` + 构建 APK 复制到 `work/helper-build/`

禁止：改协议字段；提交账密；并行改其它 child 的尚未存在的页面可先留空路由。
