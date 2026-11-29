# 新账号领取验收（2026-11-24）

账号邮箱仅作验收标识，不写密码、不写完整 JWT。

| 项 | 值 | 标签 |
|---|---|---|
| email | `test-a@example.com` | observed |
| userId | `27540xx` | observed |
| 登录 | `POST /app/api/user/login` → `code=201` | observed |
| 领取前 progress | `completed_count=0` / `daily_limit=3` / `remaining_count=3` | observed |
| App 路径 | 模拟器手动输入账密 →「登录并领取」 | observed |
| query#1 | code=200 → 1/3，冷却 60s | observed |
| query#2 | code=200 → 2/3，冷却 60s | observed |
| query#3 | code=200 → 3/3 | observed |
| 结束文案 | 今日奖励已全部到账（全天畅读解锁） | observed |
| 服务端复核 | progress `completed_count=3` `remaining_count=0` `reward_date=2026-11-24` | observed |
| 耗时 | 约 2 分钟（冷却主导） | observed |

产物 APK：`work/helper-build/lizi-helper.apk`（gitignore，本地留存）。
