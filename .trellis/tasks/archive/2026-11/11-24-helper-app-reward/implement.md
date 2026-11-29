# 执行计划：helper 账密登录 + 稳定领奖

## 顺序

1. [x] **探针登录接口** — `research/login-probe.md`：POST JSON `email`+`pwd`，JWT=`data.token`，code=201
2. [x] **修 RewardService** — userId JSON、transId millis、顶层 code、cooldown、401 重登
3. [x] **LoginClient + UI** — 账密框、登录并领取、保存 SP
4. [x] **构建安装** — `python work/build_helper.py` → MuMu `com.lizi.helper`
5. [x] **验收** — 旧号已满：userId=27462xx →「今日已完成 3/3」；新号 `test-a@example.com` userId=27540xx 从 **0/3→3/3**（三次 query + 两次 60s 冷却，约 2 分钟），服务端 progress `completed_count=3 remaining_count=0`
6. [x] **冷却探测** — `research/cooldown-probe.md`：期内 4006；`cd_in<=0` 立刻 200；服务端间隔约 56–59s。helper 去掉 query 后 3s 与冷却后 30–60s 随机等待，4006 重试。今日额度已满，全速路径次日用 0/3 再验。

## 校验命令

```text
python work/probe_login.py          # 探针（脚本实现时加入，账号走环境变量）
adb -s 127.0.0.1:7555 install -r work/helper-build/lizi-helper.apk
adb -s 127.0.0.1:7555 logcat -s LiziHelper:I
```

## 风险文件

- `work/helper-src/java/com/lizi/helper/MainActivity.java`
- `work/helper-src/java/com/lizi/helper/RewardService.java`
- 新建 `LoginClient.java`
- `work/helper-src/AndroidManifest.xml`（一般不用改权限）

禁止提交：账号、密码、完整 JWT、`.env`。

## 回滚

恢复上述 Java 文件到本任务开始时内容；重装旧 APK。

## 并行（start 之后）

- Agent A：登录探针 + `login-probe.md`
- Agent B：RewardService 缺陷修复（不依赖登录契约）
- 主会话：探针结束后写 LoginClient/UI、构建、真机验收

## start 前

- [x] prd.md / design.md / implement.md
- [ ] implement.jsonl / check.jsonl 非空
- [ ] 用户批准本规划摘要
