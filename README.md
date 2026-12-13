<div align="center">

<img width="96" src="assets/logo.png" alt="Golive Logo" />

# Golive

**轻量、流畅的跨平台聚合直播观看应用，基于 Flutter 与 Rust（LiveCore）构建。**

四平台聚合观看 · 多画面同屏播放 · 自定义播放器布局与快捷键 · 弹幕过滤与刷屏合并 ·<br />
音量均衡与 RTX VSR · 系统媒体控制 · WebDAV / 局域网同步 · 便携模式

<p>
  <a href="https://github.com/gaoxing64/dart_simple_live/actions/workflows/ci.yml">
    <img src="https://img.shields.io/github/actions/workflow/status/gaoxing64/dart_simple_live/ci.yml?branch=main&logo=github&label=CI" alt="CI" />
  </a>
  <a href="https://github.com/gaoxing64/dart_simple_live/releases">
    <img src="https://img.shields.io/github/v/release/gaoxing64/dart_simple_live?label=release&color=e67e22" alt="Release" />
  </a>
  <a href="https://github.com/gaoxing64/dart_simple_live/releases">
    <img src="https://img.shields.io/github/downloads/gaoxing64/dart_simple_live/total?label=downloads&color=8b5cf6" alt="Downloads" />
  </a>
  <img src="https://img.shields.io/badge/platform-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20macOS%20%7C%20iOS-0ea5e9" alt="Platform" />
  <img src="https://img.shields.io/badge/built%20with-Flutter%20%2B%20Rust-f97316" alt="Built with Flutter + Rust" />
  <a href="LICENSE">
    <img src="https://img.shields.io/github/license/gaoxing64/dart_simple_live?label=license&color=22c55e" alt="License" />
  </a>
</p>

<p>
  <a href="#下载与安装">下载安装</a> ·
  <a href="#功能特性">功能特性</a> ·
  <a href="#快捷键">快捷键</a> ·
  <a href="#开发与构建">开发构建</a> ·
  <a href="CHANGELOG.md">更新日志</a>
</p>

</div>

---

## 功能特性

### 📺 多平台聚合与 Rust 协议核心

- **主流直播平台支持**：聚合 **虎牙直播**、**斗鱼直播**、**哔哩哔哩直播**、**抖音直播**，支持热门浏览、分类筛选、跨平台搜索以及直播间链接直接解析。
- **独立 Rust 核心（LiveCore）**：平台协议、拉流与弹幕连接均由 [gaoxing64/livecore](https://github.com/gaoxing64/livecore) 以纯 Rust 实现，通过 `flutter_rust_bridge` 接入客户端，兼顾解析性能与跨平台一致性。
- **切台预取与线路容错**：支持切台预取、CDN 线路顺序缓存、断线自愈与多线路切换，弱网环境下保持稳定播放。

### 🎬 高性能播放、多画面同屏与画质增强

- **多画面同屏播放**：桌面端与移动端均支持最多 4 路直播同屏观看，每路独立控制音量系数、画面比例、换台与关闭，按 `1`–`4` 快速切换聚焦画面。
- **播放内核与视听增强**：基于 `media_kit`（libmpv）构建，支持硬件解码、自由画面尺寸（适应 / 拉伸 / 铺满 / `16:9` / `4:3` / 自定义）、Windows NVIDIA RTX VSR 超分以及动态响度均衡（`loudnorm`）。
- **系统媒体控制与小窗**：接入 Windows SMTC、Linux MPRIS、Apple Now Playing 与移动端通知栏/锁屏控制；桌面端支持置顶小窗（含纵横比锁定与尺寸记忆），Android 支持系统画中画（PiP）。
- **可视化播放器布局与统计面板**：内置一站式布局编辑器，可自由定制窗口化、全屏、小窗与多开格子的控制栏槽位；支持 mpv 原生统计信息与应用自绘性能 OSD 面板。

### 💬 弹幕引擎与互动过滤

- **高性能弹幕渲染**：基于 `canvas_danmaku`，支持字号随屏幕尺寸自适应缩放、字体、速度、透明度与显示区域调节，以及礼物与 SuperChat 展示。
- **精准屏蔽与刷屏合并**：支持全局关键词屏蔽、房间专属屏蔽词与屏蔽用户，并可将高频重复弹幕自动合并计数（`×N`），保持画面清爽。

### ⭐ 关注管理、观看记录与多端同步

- **分组关注与增量刷新**：支持自定义多分组标签与拖拽排序、主播备注名、关注列表开播状态增量刷新与关注清理。
- **观看记录与热力统计**：按日期分段呈现历史记录（吸顶段头与快捷跳转），统计累计观看时长与观看热力分布。
- **多端数据同步**：支持 WebDAV 远程同步、局域网设备互传以及本地备份导入导出。
- **Material 3 Expressive 视觉**：支持浅色 / 深色主题切换、动态取色（Material You）、沉浸式折叠顶栏与悬浮底栏交互。

---

## 界面预览

<table>
  <tr>
    <td align="center"><b>浅色模式</b></td>
    <td align="center"><b>深色模式</b></td>
  </tr>
  <tr>
    <td><img src="assets/screenshot_light.jpg" alt="浅色模式预览" /></td>
    <td><img src="assets/screenshot_dark.jpg" alt="深色模式预览" /></td>
  </tr>
</table>

---

## 下载与安装

前往 [Releases](https://github.com/gaoxing64/dart_simple_live/releases) 下载对应平台的正式安装包，或在 [Actions](https://github.com/gaoxing64/dart_simple_live/actions) 获取自动构建产物。

| 平台 | 支持状态 | 安装格式 / 说明 |
| --- | --- | --- |
| **Android** | ✅ 支持 | APK（`arm64-v8a` / `armeabi-v7a` / `x86_64`） |
| **Windows** | ✅ 支持 | EXE 安装包 / MSIX / ZIP 便携压缩包 |
| **Linux** | ✅ 支持 | DEB / ZIP / Flatpak（`x86_64` / `aarch64`） |
| **macOS** | 🧪 自测 | DMG / ZIP（请自行构建或从 Actions 获取） |
| **iOS** | 🧪 自测 | 未签名 IPA（请自行签名安装） |
| **Android TV** | 📦 独立子仓库 | 见 `simple_live_tv_app` 子模块，需自行构建 |

### 便携模式（Windows / Linux）

在桌面端可通过启动参数指定本地数据目录（`./data_hive_ce`），或在程序根目录直接新建 `data_hive_ce` 文件夹自动启用便携模式：

```powershell
.\golive.exe -p          # 数据目录使用 ./data_hive_ce
.\golive.exe --portable  # 同上
.\golive.exe -h          # 查看启动参数帮助
```

---

## 快捷键

直播间视频区聚焦时默认生效，所有按键均可在 **设置 → 播放设置 → 播放器快捷键** 中自定义、禁用或一键恢复默认。中文输入法下字母键可附加 `Ctrl` 触发（例如 `Ctrl+F` 切换全屏）。

| 按键 | 功能 | 按键 | 功能 |
| --- | --- | --- | --- |
| `Space` | 播放 / 暂停 | `Q` | 切换清晰度（再按收起） |
| `F` | 全屏 / 退出全屏 | `←` / `→` | 上一条 / 下一条线路 |
| `Esc` | 返回 / 退出全屏或小窗 | `↑` / `↓` | 音量 ±5%（长按连续调节） |
| `D` | 弹幕开关 | `I` | 显示 / 隐藏统计信息面板 |
| `P` | 小窗播放 / 退出小窗 | `G` | 换台（全屏开关关注面板，窗口化切至关注栏） |
| `M` | 静音 / 取消静音 | `Enter` | 显示 / 隐藏控制条 |
| `S` | 截图 | `1`–`4` | 多开模式下聚焦第 1–4 路 |
| `L` | 锁定 / 解锁控制条 | `R` | 刷新直播间 |

---

## 开发与构建

### 环境要求

- **Flutter `3.50.2`**（以根目录 `.fvmrc` 为准）
- **Rust stable**（编译 `rust_lib_livecore` 需要）
- Windows 桌面构建需安装 Visual Studio Build Tools；打包安装包需安装 [fastforge](https://github.com/SlotSun/fastforge)（Windows 另需 Inno Setup）

### 本地运行与打包

```bash
# 克隆仓库（含 TV 子模块）
git clone --recurse-submodules https://github.com/gaoxing64/dart_simple_live.git
cd dart_simple_live/simple_live_app

# 安装依赖并运行
flutter pub get
flutter run

# 打包示例
flutter build apk --release --split-per-abi
fastforge package --platform windows --targets msix,zip,exe --skip-clean
fastforge package --platform linux --targets deb,zip --skip-clean
```

### 项目结构

- `simple_live_app`：跨平台 Flutter 主客户端（Android / Windows / Linux / macOS / iOS）
- `simple_live_tv_app`：Android TV 客户端子模块
- [gaoxing64/livecore](https://github.com/gaoxing64/livecore)：独立 Rust 协议核心库与 Dart FRB 绑定（由 `pubspec.yaml` 以 Git 依赖引入）

---

## 参考与声明

本项目参考或使用了以下开源项目：

[AllLive](https://github.com/xiaoyaocz/AllLive) ·
[dart_tars_protocol](https://github.com/xiaoyaocz/dart_tars_protocol) ·
[Bilibili-Live-API](https://github.com/lovelyyoshino/Bilibili-Live-API/blob/master/API.WebSocket.md) ·
[IsoaSFlus/danmaku](https://github.com/IsoaSFlus/danmaku) ·
[BacooTang/huya-danmu](https://github.com/BacooTang/huya-danmu) ·
[TarsCloud/Tars](https://github.com/TarsCloud/Tars) ·
[5ime/Tiktok_Signature](https://github.com/5ime/Tiktok_Signature) ·
[biliup](https://github.com/biliup/biliup)

> 本项目基于 [GNU GPL v3.0](LICENSE) 开源，所有功能均基于互联网公开资料实现，仅用于学习与交流编程技术，严禁用于任何商业用途。如有侵权请联系开发者及时删除相关内容。
