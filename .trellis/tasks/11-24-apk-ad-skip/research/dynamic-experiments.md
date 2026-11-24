# 动态实验记录（Phase B，2026-11-24）

## 环境
- MuMu `127.0.0.1:7555`（Android 12, x86_64+ARM翻译, root）, frida-server 17.27.4 @ /data/local/tmp（未常驻时 frida-ps 仍可用）
- 原包 com.hbsclj.uth v1.1.7 已安装；账号「久菜不闲」（已看完3广告）+ 新账号（0/3，userId 2746230）

## 实验 1：Frida attach
- spawn 模式：SecShell AP 类初始化在 Binder 线程崩（Looper 未 prepare）——壳不兼容 spawn
- attach 模式（含裸 attach `-e Process.id` 无脚本）：**进程静默死亡**，crash buffer 无 Java 崩溃栈
- 换端口 5888 + adb forward 无效 → **libSecShell 原生反调试**（dmesg 见 app 读自身 /proc/<pid>/maps 扫描特征）
- 结论：常规 Frida attach 被 native 反调试拦截。可选绕过：改 frida-server 名/端口、Stalker/重编译 gadget、或改用「不注入」观察路线（已选）

## 实验 2：本地 no_ad_watch_count 改写（P1 对照实验）
- SP 文件：`/data/data/com.hbsclj.uth/shared_prefs/FlutterSharedPreferences.xml`
- 改法（root + base64 传输避免 adb push 路径问题）：count 0→99，保留 flutter.auth JWT
- 重启后：
  - 任务中心仍 **0/3**，无「今日无限畅读」
  - 打开章节 →「请完成任务解锁当前章节」
- **结论：任务进度与章节解锁均为服务端权威。P1（仅改本地计数）证伪。**
- 附加观察：count=99 时阅读页未弹插屏广告（无对照确认是否 count 所致，待补）

## 实验 3：登录态与 SP
- flutter.auth = JWT (HS512, userId 字段) —— 服务端身份
- 重写 SP 时丢失 auth 会导致登出；base64 重写时保留可维持登录
- JWT payload 仅 {userId: 2746230}，无进度字段 → 进度必在服务端 DB

## 实验 4：tcpdump 被动抓包（work/lizi.pcap，459KB / 1044 包）
- 抓取场景：新账号（0/3）冷启动 + 进任务中心，未看广告（无 progress 请求样本）
- **主 API host：`mh.lizimh.net`**（HTTPS 443，7 次独立 ClientHello）——A3 的「主 API host」确认
- 解析注记：pcap 为 LE + LINUX_SLL(113)；SNI 之前解析错是 ClientHello 偏移问题（握手 body 应从 record payload 第 9 字节起）；DNS 全走 DoH（223.5.5.5:443/853），明文 53 无流量
- 其余 TLS 目的地：广告/统计 SDK（115.236.122.x、101.126.x.x、101.91.111.x、1.12.12.12 等）+ 阿里 DoH
- 限制：TLS 加密，进度请求 body/lzsign 不可见 → 需 MITM 代理（装用户 CA）才能拿到 progress 请求原文

## 后续路线
1. 绕反调试做 Dio/onRequest hook，抓 progress 请求原文（transId、body、lzsign）→ 拼接顺序
2. 或重放已知真实 progress 请求改参数（需要有效 lzsign 样本）
3. 反调试绕过候选：frida-server 改名/改端口重编、或 root 下 LD_PRELOAD 方案、或 magisk hide
