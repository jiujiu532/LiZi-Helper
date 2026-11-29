# 本地 JSON 导入导出

## Goal

用系统文件选择器导出/导入与 store 同构的 JSON（账号含密码，导出前警告）。不入库。

依赖：`helper-ui-core`；字段对齐 accounts + history。

## Requirements

- R1 导出前对话框说明文件含明文密码。
- R2 导入：同 email 覆盖密码/jwt；session id 去重追加。
- R3 取消选择则无写入。

## Acceptance Criteria

- [x] AC1 导出 → 清空 store → 导入后账号与历史恢复。
- [x] AC2 git 不包含该 JSON。
