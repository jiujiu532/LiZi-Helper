# 仓库结构重组

## Goal

把 `D:\Python\LiZi` 从「配置壳仓库 + 嵌套 Flutter 仓库」改造成一个对齐 GitHub 热门开源库排版的单仓库：根目录只见项目本体（`lizi_helper/`、`work/`、README），AI 工具配置全部 untrack。

## Requirements

- R1 AI 工具目录入 `.gitignore`：`.agent/` `.agents/` `.claude/` `.cursor/` `.codex/` `.pi/` `.dsh/`（约 218 个已跟踪文件转为 untrack，本地文件保留）。遵守用户全局规范「AI 工具目录一律入 .gitignore」。
- R2 合并嵌套仓库：删除 `lizi_helper/.git`（App 历史归零，文件内容不丢），`.gitignore` 移除 `lizi_helper/` 排除行，App 代码入主仓库跟踪。
- R3 `参考/` 改名为英文小写目录名（如 `reference/`）并入 `.gitignore`，不入库。
- R4 `work/` 只跟踪脚本与轻量研究文件（`*.py`、`*.sh`、`mitm/` 分析产物等小文件）；`work/tools/`（72MB blutter）、keystore、日志不入库。
- R5 密钥收敛：根目录 `lizi-test.keystore` 与 `work/lizi-test.keystore` 只保留一份（保留 work/ 那份，因构建脚本引用），根目录那份删除或移走。
- R6 `helper-build/`（50MB APK 产物）与 `studio-plugins/`（26MB）保持 untrack；`.gitignore` 已有行保留。
- R7 根目录补 `README.md`（项目简介：栗子漫画竞赛辅助工具 + 领奖 App），对齐开源库排版。
- R8 所有 commit 在 `dev` 分支，中文 commit message；不 push。

## Acceptance Criteria

- [ ] AC1 `git ls-files` 输出中不出现 `.agent/ .agents/ .claude/ .cursor/ .codex/ .pi/ .dsh/` 任何路径。
- [ ] AC2 `git ls-files | grep ^lizi_helper` 能列出 App 代码（lib/、android/、pubspec.yaml 等）。
- [ ] AC3 `git ls-files | grep ^work` 只含脚本/小文件，无 `tools/`、keystore、`*.log`。
- [ ] AC4 根目录无 `参考/`，英文小写目录存在且 `git status` 不显示它。
- [ ] AC5 根目录只剩一份 `*.keystore`（在 work/），且 `git check-ignore` 确认被忽略。
- [ ] AC6 根目录有 `README.md` 且被跟踪。
- [ ] AC7 上述所有改动以中文 commit 提交到 `dev`。
- [ ] AC8 删除 `.gitignore` 排除行后 `git add lizi_helper` 不带进任何 build 产物（`lizi_helper/build/` 需在 `.gitignore` 或沿用 Flutter 标准 gitignore）。

## Out of Scope

- 不 push 远程、不动分支结构（dev/main 维持现状）。
- 不改 lizi_helper 代码本身、不动 Trellis 任务内容。
- 不迁移 App 旧提交历史（用户已确认归零可接受）。

## Notes

- 合并前备份：把 `lizi_helper/.git` 所在完整仓库先复制一份到工作区外（或 zip），防误删。
- `lizi_helper` 内已有自己的 `.gitignore`（Flutter 标准），合并后继续生效。
