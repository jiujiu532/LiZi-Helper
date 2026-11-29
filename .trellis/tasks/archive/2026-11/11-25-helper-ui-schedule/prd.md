# 可配置定时方案 B

## Goal

定时默认关闭；用户可设每天 HH:MM 或每隔 N 分钟（N≥30）。到点前台跑领奖。覆盖安装取消 Java 09:05 闹钟。开机按 store 重排。

依赖：必须先完成 `11-25-helper-ui-core`。

## Requirements

- R1 默认 `schedule.enabled=false`，cancel PendingIntent 1001。
- R2 精确闹钟 + 权限申请；拒绝则 inexact 并提示。
- R3 唤醒走前台任务调用已有 `claim_loop`（core 完成后若尚无多账号则只领当前号）。
- R4 `BOOT_COMPLETED` 恢复日程。

## Acceptance Criteria

- [x] AC1 新装/覆盖后默认不会在 09:05 自动跑。
- [x] AC2 打开每天时刻后至少能验证一次触发。
- [x] AC3 间隔低于 30 分钟无法保存。

## Out of Scope

多账号串行（accounts child 再接到同一闹钟回调）。
