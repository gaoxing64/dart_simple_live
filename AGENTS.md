# 项目开发约定

以下约定适用于本仓库的日常维护、功能开发、重构和文档更新。

## 版本管理

- 优先使用 Jujutsu（`jj`）管理变更，通过 Bookmark 与 Git 分支互通。即使 Git 显示当前分支为 `main`，也要用 `jj status` 和 `jj log` 确认正在编辑的 Change。避免直接执行 `git commit`。
- 保持 `main` 稳定。开发时从 `main` 派生独立的 Change，不直接编辑 `main`，也不绕过 jj 的不可变保护。
- 需要撤销最近一次操作时，先用 `jj op log` 确认操作内容和影响范围，确保不会回退他人的工作后再执行 `jj undo`。
- **未经用户明确确认，不向任何远程仓库推送，也不将开发变更合并到 `main` 或移动 `main` 书签。**

## 每次开发的流程

1. **检查工作区。** 先运行 `jj status` 和 `jj log`，确认当前 Change（`@`）、父提交（`@-`）和已有改动。需要同步远程信息时运行 `jj git fetch`，再检查 `main` 与 `main@origin` 的位置。
2. **隔离任务。** 每个独立需求或 Bug 使用独立的 Change。开始新任务时运行 `jj new main`。如果当前 Change 为空、尚未分配给其他任务且直接基于 `main`，可直接复用。继续已有任务时沿用对应的 Change，保留用户及其他任务的改动。
3. **描述变更。** 使用 `jj describe -m "fix: 修复直播间重连失败的问题"` 设置描述。遵循 Conventional Commits，使用 `类型(可选范围): 简短说明`，类型可选 `feat`、`fix`、`refactor`、`chore`、`docs`、`test` 等。
4. **检查结果。** 用 `jj diff` 核对修改范围，运行与改动相关的检查或测试。交付前用 `jj status` 和 `jj log` 确认变更归属，并说明验证结果及未验证项。

## 按需创建 Git 分支

- 本地开发可直接使用 Change。需要 Git 分支时创建同名 Bookmark，按用途采用 `feat/`、`fix/`、`refactor/` 或 `chore/` 前缀，例如 `fix/room-reconnect`。
- 目标变更仍在当前工作区时，运行 `jj bookmark create fix/room-reconnect -r @`。如果已通过 `jj commit` 进入新的空 Change，且确认上一条提交是目标，则用 `-r @-`。
- 新建 Change 后，书签不会自动前移。需要更新已有任务书签时，先用 `jj log` 确认目标，再运行 `jj bookmark move fix/room-reconnect --to @`，将 `@` 替换为实际目标。
