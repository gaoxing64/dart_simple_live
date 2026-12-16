# 项目开发约定

以下约定适用于本仓库的日常维护、功能开发、重构和文档更新。

## 版本管理与分支策略

- 优先使用 Jujutsu（`jj`）管理变更，通过 Bookmark 与 Git 分支互通。即使 Git 显示当前分支为 `main`，也要用 `jj status` 和 `jj log` 确认正在编辑的 Change。避免直接执行 `git commit`。
- **双分支两轮验证**：`future` 作为日常开发与集成分支，`main` 保持稳定。日常开发从 `future` 派生独立的 Change，**先在独立开发验证分支上完成第一轮验证并合入 `future`，再由 `future` 合入 `main` 完成第二轮验证**。不直接编辑 `future` 或 `main`，也不绕过 jj 的不可变保护。
  - **第一轮（开发验证分支 → `future`）**：在独立 Change 上完成本地代码质量检查与 `ocr` 审查；需要 CI 构建或真机/专项验证时，在该变更上新建独立的开发测试分支（如 `fix/...`、`feat/...`），经用户确认后推送该分支并在**该分支上**手动触发受影响平台的 CI（如 `Android Build`）。所有验证通过后，再将变更合入 `future`。
  - **第二轮（`future` → `main`）**：通过 GitHub PR 将 `future` 合并到 `main`，触发仓库全套检查（`ci.yml`、`pr.yaml`），确保跨平台无回归。
- 需要撤销最近一次操作时，先用 `jj op log` 确认操作内容和影响范围，确保不会回退他人的工作后再执行 `jj undo`。
- **未经用户明确确认，不向任何远程仓库推送，也不将开发变更合并到 `future`/`main` 或移动对应书签。**

## 每次开发的流程

1. **检查工作区。** 先运行 `jj status` 和 `jj log`，确认当前 Change（`@`）、父提交（`@-`）和已有改动。需要同步远程信息时运行 `jj git fetch`，再检查 `future`、`main` 与远程书签的位置。
2. **隔离任务。** 每个独立需求或 Bug 使用独立的 Change。开始新任务时运行 `jj new future`。如果当前 Change 为空、尚未分配给其他任务且直接基于 `future`，可直接复用。继续已有任务时沿用对应的 Change，保留用户及其他任务的改动。
3. **每轮新版本先升小版本号，再改代码。** 上一版合入 `main` 后、在 `future` 开启新一轮开发前，先统一提升一个小版本号（如 `2.0.1+20001` → `2.0.2+20002`，同步 `simple_live_app/pubspec.yaml`、`assets/app_version.json`、`CHANGELOG.md` 与 `simple_live_app/assets/io.github.gaoxing.Golive.metainfo.xml`）。同一目标版本轮次内的多次修复或小功能共用该版本号，不再重复跳号；待整轮合入 `main` 发版后，下一轮再继续递增。
4. **描述变更。** 使用 `jj describe -m "fix: 修复直播间重连失败的问题"` 设置描述。遵循 Conventional Commits，使用 `类型(可选范围): 简短说明`，类型可选 `feat`、`fix`、`refactor`、`chore`、`docs`、`test` 等。
5. **本地检查与验证。** 用 `jj diff` 核对修改范围，常规验收与 AI 自检仅在本地运行代码质量检查与测试（见下方命令），**不自动执行构建（build）操作**；需要快速查看 UI 效果或真机预览时，优先使用本地 `flutter run` 热重载或按需单架构增量构建，合并前的终验与跨平台打包交由 GitHub Actions。交付前用 `jj status` 和 `jj log` 确认变更归属，并说明验证结果及未验证项。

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

## 按需创建 Git 分支

- 本地开发可直接使用 Change。需要 Git 分支（例如推送到远程以在独立分支上触发 GitHub Actions 验证）时创建同名 Bookmark，按用途采用 `feat/`、`fix/`、`refactor/` 或 `chore/` 前缀，例如 `fix/room-reconnect`。
- 推送验证分支并跑通 CI 后，待用户确认再将变更合入 `future`；不要在未验证前直接合并到 `future` 上跑开发测试 CI。
- 目标变更仍在当前工作区时，运行 `jj bookmark create fix/room-reconnect -r @`。如果已通过 `jj commit` 进入新的空 Change，且确认上一条提交是目标，则用 `-r @-`。
- 新建 Change 后，书签不会自动前移。需要更新已有任务书签时，先用 `jj log` 确认目标，再运行 `jj bookmark move fix/room-reconnect --to @`，将 `@` 替换为实际目标。
