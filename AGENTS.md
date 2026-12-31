# 项目开发约定

以下约定适用于本仓库的日常维护、功能开发、重构和文档更新。

## 版本管理与分支策略

- **Colocated 仓库约定（jj + Git 共存）**：本仓库同时包含 `.jj` 与 `.git`，所有日常版本管理均使用 Jujutsu（`jj`），通过 Bookmark 与 Git 分支互通。
  - Jujutsu 的工作副本（`@`）始终是一个匿名 Change，没有 Git 的“当前分支”概念，因此 Git / IDE 显示 `detached HEAD`（如 `分离于 xxxxxxx`）属于正常现象，**不要**使用 `git checkout` / `git switch` 修复，也**不要**执行 `git add` / `git commit` / `git reset` 等会改写 Git 索引或 HEAD 的写操作。
  - 每次执行 `jj` 命令默认都会自动快照（snapshot）当前工作树改动到 `@`（无需 `git add`）。确认当前位置始终以 `jj status`、`jj log` 和 `jj workspace list` 为准。
- **双分支两轮验证**：`future` 作为日常开发与集成分支，`main` 保持稳定。日常开发从 `future` 派生独立的 Change，**先在独立开发验证分支上完成第一轮验证并合入 `future`，再由 `future` 合入 `main` 完成第二轮验证**。
  - **第一轮（开发验证分支 → `future`）**：在独立 Change 上完成本地代码质量检查与 `ocr` 审查；需要 CI 构建或真机/专项验证时，在该变更上新建独立的开发测试书签/分支（如 `fix/...`、`feat/...`），经用户确认后推送该分支并在**该分支上**手动触发受影响平台的 CI（如 `Android Build`）。所有验证通过后，再将变更合入 `future`。
  - **第二轮（`future` → `main`）**：通过 GitHub PR 将 `future` 合并到 `main`，触发仓库全套检查（`ci.yml`、`pr.yaml`），确保跨平台无回归。
- **不可变与历史保护**：
  - 本仓库的 `trunk()` 为 `main@origin`，与远程 tag 等提交一并受 jj 不可变保护（`◆`），禁止使用 `--ignore-immutable` 绕过保护。
  - `future` 作为本地跟踪书签，默认不一定受 jj 不可变保护，但在约定上**同样禁止**直接 `jj edit future` 或改写已推送到 `future@origin` 的历史；始终使用 `jj new future` 或独立 Workspace 在其之上派生新 Change。
- **未经用户明确确认，不向任何远程仓库推送（`jj git push`），也不将开发变更合并到 `future`/`main` 或移动对应书签。**

## 多任务与 Workspace 工作流

Jujutsu 允许同一仓库挂载多个 Workspace（独立工作目录）。所有 Workspace **共享同一个底层 `.jj/repo` 提交图、书签与全局操作日志（`op log`）**，但各自拥有独立的磁盘工作树和工作副本提交（在 `jj log` 中标记为 `<名称>@`）。

- **禁止多会话并发写入同一工作目录**：同一工作目录只有一个 `@`，`jj` 自动快照会把并发改动混入同一个 Change，且并发执行 `jj` 命令会诱发分歧提交（divergent）或并发操作冲突。需要并行开发多个任务、同时运行多个 AI 会话，或一边跑构建/测试一边继续改代码时，**必须为并行任务创建独立 Workspace**。
- **创建独立 Workspace**：
  - 目录放在主仓库**外部**（如兄弟目录 `..\dart_simple_live_<任务名>`），避免嵌套在主仓库内被主工作区自动快照。
  - 创建时**务必显式指定 `-r future`**（否则默认基于当前工作副本最近的不可变祖先即 `main@origin`，而非 `future`）：
    `jj workspace add ..\dart_simple_live_fix-xxx --name fix-xxx -r future`
  - 可同时加 `-m "fix: ..."` 标明任务归属；在当前 colocated 配置（`git.colocate = true`）下默认会附带创建对应 Git worktree（如不需要可加 `--no-colocate`）。不要使用 `git worktree` 替代 `jj workspace`。
- **查看与跨工作区协作**：
  - 运行 `jj workspace list` 查看全部活跃工作区及各自的工作副本 Change；可在 revset 中用 `<名称>@` 查看其他工作区的改动（如 `jj diff -r 'fix-xxx@'`）。
  - **Stale 工作副本处理**：若某工作区的 `@` 在另一工作区中被变基、重写或废弃，切回原工作区时 jj 会提示 working copy stale。先通过 `jj log` 确认改动去向，再在该工作区执行 `jj workspace update-stale` 同步工作树。
- **任务结束后及时清理，避免残留工作区与孤儿提交**：
  - 变更已合入 `future` 或确认废弃后，先确认该工作区无未保留的有效改动，再**从其他工作区（通常回到 `default`，注意 `default` 主工作区不可移除）**清理：
    - 推荐直接连同磁盘目录一起移除：`jj workspace remove <名称>`（会先快照当前工作副本，再解除跟踪并删除磁盘目录）。
    - 若磁盘目录已被手动删除，执行 `jj workspace forget <名称>` 解除仓库引用（`forget` **不会**删除磁盘文件，若目录仍存在需手工删除）。
  - 移除或忘记工作区后，执行 `jj log` 检查是否残留不再需要的原工作副本 Change，若有则用 `jj abandon <change_id>` 清理，保持提交图整洁。

## 每次开发的流程

1. **检查工作区与同步状态。** 先运行 `jj status`、`jj log`（多任务场景同时运行 `jj workspace list`），确认当前工作区、当前 Change（`@`）、父提交（`@-`）和已有改动。需要同步远程信息时运行 `jj git fetch`，再检查 `future` / `future@origin` 与 `main` / `main@origin` 的位置。
2. **隔离任务。** 每个独立需求或 Bug 使用独立的 Change（并行任务使用独立 Workspace）：
   - 串行新任务运行 `jj new future`。如果当前 `@` 为空、无描述、尚未分配给其他任务且父提交就是 `future`，可直接复用。继续已有任务时沿用对应的 Change，保留用户及其他任务的改动。
   - 建议在改动前或创建 Change 时即用 `jj describe -m "..."` 标明任务归属，便于多会话辨识。
3. **每轮新版本先升小版本号，再改代码。** 上一版合入 `main` 后、在 `future` 开启新一轮开发前，先统一提升一个小版本号（如 `2.0.1+20001` → `2.0.2+20002`，同步 `simple_live_app/pubspec.yaml`、`assets/app_version.json`、`CHANGELOG.md` 与 `simple_live_app/assets/io.github.gaoxing.Golive.metainfo.xml`）。同一目标版本轮次内的多次修复或小功能共用该版本号，不再重复跳号；待整轮合入 `main` 发版后，下一轮再继续递增。
4. **描述与整理变更。**
   - 使用 `jj describe -m "fix: 修复直播间重连失败的问题"` 设置描述（若使用 `jj commit -m "..."`，会在写入描述后自动新建一个空 `@`，此时实际提交位于 `@-`）。遵循 Conventional Commits，使用 `类型(可选范围): 简短说明`，类型可选 `feat`、`fix`、`refactor`、`chore`、`docs`、`test` 等。
   - 对齐最新 `future` 时使用 `jj rebase -s <任务根change> -o future`（或 `-b <change> -o future`）；冲突会作为一等对象记录在提交内而不会中断命令，解决后通过 `jj status` 确认已无冲突。
   - 废弃无用提交使用 `jj abandon <revset>`；若因并发产生分歧提交（divergent，同一 Change ID 对应多个 Commit ID），先按 Commit ID 对比差异（`jj diff -r <commit_id>`），保留正确版本后 `jj abandon <多余commit_id>`。
5. **本地检查与验证。** 用 `jj diff` 核对修改范围，常规验收与 AI 自检仅在本地运行代码质量检查与测试（见下方命令），**不自动执行构建（build）操作**；需要快速查看 UI 效果或真机预览时，优先使用本地 `flutter run` 热重载或按需单架构增量构建，合并前的终验与跨平台打包交由 GitHub Actions。交付前用 `jj status` 和 `jj log` 确认变更归属，并说明验证结果及未验证项。

## 撤销与操作日志（Operation Log）

所有 Workspace 共享同一条全局 `op log`，执行任何回退前必须确认影响范围，避免误撤其他并发会话的工作：

- **先查再撤**：先运行 `jj op log -n 10` 查看操作 ID、来源工作区与操作内容；执行批量清理、变基或大规模修改前，建议先记录当前最新 `op_id` 作为回滚锚点。
- **精准撤回单条操作**：多 Workspace 并行时，不要盲目执行 `jj undo`（默认也会拦截跨工作区撤销）。若只需撤回某条特定历史操作且不影响之后的其他工作，优先使用 `jj op revert <op_id>`。
- **整库回滚到锚点**：仅在确认可以整体退回仓库状态（不会丢失其他工作区或他人改动）时，才使用 `jj op restore <op_id>`；单工作区刚执行完误操作时才使用 `jj undo`。

## 书签（Bookmark）与 Git 分支互通

- 本地开发可直接使用匿名 Change。需要 Git 分支（例如推送到远程以在独立分支上触发 GitHub Actions 验证）时创建同名 Bookmark，按用途采用 `feat/`、`fix/`、`refactor/` 或 `chore/` 前缀，例如 `fix/room-reconnect`。
- **Bookmark 不会随 `jj new` / `jj commit` 自动前移**，必须显式指向目标提交：
  - 新建书签：目标变更仍在当前工作区时运行 `jj bookmark create fix/room-reconnect -r '@'`；若已通过 `jj commit` 进入新的空 `@` 且上一条提交是目标，则用 `-r '@-'`。
  - 更新已有书签：先用 `jj log` 确认目标，再运行 `jj bookmark move fix/room-reconnect --to <rev>`（创建或直接重设也可用 `jj bookmark set <name> -r <rev>`）。
  - 清理临时书签：验证分支合入或废弃后，使用 `jj bookmark delete <name>` 清理本地临时书签。
- **推送与合入 `future`（均需用户确认）**：
  - 推送指定验证分支使用 `jj git push -b fix/room-reconnect`，避免盲目使用 `--all` 误推临时书签。
  - 推送验证分支并跑通 CI、经用户确认后再合入 `future`：先将验证通过的变更变基到最新 `future` 之上，执行 `jj bookmark move future --to <目标change>`，运行 `jj new future` 保持 `@` 为空，最后按需执行 `jj git push -b future`。不要在未验证前直接合并到 `future` 上跑开发测试 CI。
- **Windows PowerShell 提示**：`@` 在 PowerShell 中是特殊操作符，传递包含 `@` 的 revset（如 `'@'`、`'@-'`、`'future@origin'`、`'fix-xxx@'`）时请加引号。

## 本地代码质量检查与调试预览

- **常规自检（默认）**：AI 与常规开发校验不自动执行 `flutter build`，仅按改动范围运行以下检查与测试命令（本仓库使用 `fvm` 管理 Flutter SDK，执行测试时可加 `--no-pub` 避免改动 `pubspec.lock`）：

  - `dart analyze`：静态代码分析
  - `flutter analyze`：Flutter 项目代码检查
  - `dart format .`：格式化整个项目代码
  - `dart format lib/`：格式化 `lib` 目录
  - `flutter test`：执行单元测试
  - `flutter test --coverage`：执行测试并生成覆盖率数据
  - `flutter test test/widget_test.dart`：执行指定测试文件

- **UI 调整与快速预览（按需本地运行）**：修改界面希望立刻看效果时，直接在本机用 `fvm flutter run`（桌面窗口或连接 Android 设备）热重载秒级预览；确需打真机安装包验证时，可在本地按单架构增量构建（如 `fvm flutter build apk --release --target-platform android-arm64`）复用本地缓存，待调整满意准备合入 `future` 前，再推送验证分支跑 GitHub Actions 终验。
