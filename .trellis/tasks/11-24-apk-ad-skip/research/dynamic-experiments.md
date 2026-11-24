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

## 实验 5：MITM 抓包 + transId 篡改（2026-11-24，决定性）

环境：mitmproxy CA bind-mount 注入系统信任库 + iptables DNAT 443→10.0.2.2:8888（Dart dio 不走系统代理）。flow 文件 `work/mitm-flows2`。

### 5.1 真实请求面（observed）
- 全部业务请求为 **GET**，host `mh.lizimh.net`，path `app/api/*`
- 完成上报 = `GET /app/api/ad/reward/query?transId=<32hex>_<userId>_<毫秒戳>&lzsign=<32hex>&t=<秒>`
- 查询 = `GET /app/api/ad/reward/progress?lzsign=<32hex>&t=<秒>`
- 响应 query 成功 = `{"code":200}`；错中段（userId 不匹配）= `{"code":4006}` HTTP 400
- progress 数据：completed_count / cooldown_until / daily_limit=3 / minutes=30 / remaining_seconds / reward_date

### 5.2 篡改结果（observed）
| 请求 | 响应 | progress 变化 |
|---|---|---|
| 真实 transId（广告1真实上报） | 200 | 0→1 |
| 伪造 transId `000…0_17530270_…` | 200 | （与广告2混叠） |
| 伪造 transId `deadbeef…_17530270_…`（真实 userId 段） | 200 | **→3/3（当天第3个广告从未看过）** |
| 重放已知真实 transId | 200 | **不 +1**（服务端按 transId 去重） |
| 无 Authorization | 401 | - |

### 5.3 结论
1. **query 端点不校验 transId 与真实广告的对应关系**——合法格式的伪造 transId（32hex_userId_毫秒）即可 +1；userId 段错误返回 4006（服务端按 JWT/userId 校验 transId 第二段）。
2. lzsign / appsign256 / t 对该端点**均未生效**（不带签名也 200）——服务端仅认 Authorization JWT。
3. transId 服务端去重：同一 transId 重复 query 不再计数。
4. 广告2 计数时客户端无 query 流量 → GDT SSV（服务端侧回调）存在，但**与伪造计数无关**——query 端点本身就是计数入口。
5. 置信度注记：daily_limit=3 封顶使「广告2是否经 SSV 也计了数」无法完全区分，但 1→3 期间恰有 2 次伪造 query、第 3 个广告从未看过 → **伪造 query 可 +1 为高置信结论**；建议明日 reward_date 重置后用 0/3 账号做一次干净复测（伪造→0/3 变 1/3）再最终确认。

### 5.4 对 C2 的含义
自动完成 = PC 侧脚本：读 JWT → 循环 GET query（伪造 transId，注意 userId 段用真实值）→ 每次间隔 > cooldown → 达 daily_limit 停。不需要 hook、不需要改包、不需要 lzsign。
