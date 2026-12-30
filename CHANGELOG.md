# Changelog

All notable changes to this project will be documented in this file.

Format: Each version section starts with `## x.x.x`, followed by change lines starting with `-`.

---

## 2.0.4

- feat: 新增直播录制（保留原始音视频）、下拉选择同名 XML 或 ASS 弹幕文件，支持导出与分享
- feat: 新增聊天区翻译功能（接入哔哩哔哩 Index-Translate）
- feat: 全平台统一接入 r31 libmpv（mpv 0.42.0 / FFmpeg 9.0.3），Windows 迁移至 render_d3d11.h，Linux 静态链入 libXpresent，Apple 接入单动态 xcframework（iOS 15+ / macOS 12+）
- refactor: 统一直播间弹出面板为右侧优先，减少对播放画面的遮挡
- fix: 修复 Android 自定义录像保存位置与导出时未申请文件访问权限导致不可写的问题
- fix: 完成全量 OCR 代码审查并集中修复同步覆盖校验、日志脱敏、录制回收、时移与多端兼容缺陷
- ci: 恢复发布工作流的 iOS 未签名 IPA 与 macOS DMG/ZIP 并行构建（macos-15-intel）
- chore: 升级 Flutter SDK 至 3.50.4

## 2.0.3

- feat: 抖音新增跨五端一致的扫码登录
- feat: 加固敏感凭证加密与日志脱敏，完善 WebDAV 与设置同步鉴权
- feat: 开放 Twitch 平台直播入口，下调缓冲至 4 秒并修复解析判空
- fix: 退出或切换账号时清空站点内存凭证与预取缓存
- fix: 修复抖音刷新缓存失效并为播放请求附加禁缓存头
- fix: 优化移动端底部抽屉顶栏高度与横屏操作效率，收紧播放器 OSC 控制条高度

## 2.0.2

- feat: 直播间可开启时移，拖动进度条回看本次播放的内容，随时回到直播
- feat: 统一四种播放场景的 OSD 布局，支持播放中编辑和单独关闭任意多开窗格
- fix: 协调 Android 车机与 iOS 外接显示的系统播放 HUD，避免与自定义 OSD 重叠
- fix: 移动端系统 PiP 只保留视频层，把交互交还系统原生控件
- refactor: 精简默认 OSD，弹幕开关并入设置，清晰度与线路合并为一个入口
## 2.0.1

- fix: 修复 Android 端 B 站直播证书校验失败及持续加载

## 2.0.0

- feat: 应用正式更名为 Golive，启用全新应用图标与全平台独立标识
- feat: 全新 Material 3 Expressive 视觉重构，统一主页、我的、历史与全部设置页
- feat: 观看记录支持按日期分段呈现、吸顶段头与快捷跳转
- feat: 支持多画面同屏播放、可视化播放器布局编辑、自定义快捷键与系统媒体控制
- fix: 优化播放恢复事件合并、解码噪音过滤与桌面端跨显示器拖拽体验
- chore: 升级 Flutter SDK 至 3.50.2，LiveCore 协议核心以独立 Rust 仓库接入

## 1.9.2

- refactor: LiveCore 改为独立仓库与 Git 依赖，不再作为 submodule
- chore: 同步 LiveCore `livecore` 包名与 `rust_lib_livecore` 构建插件命名

## 1.9.1

- feat: 切台预取与 CDN 顺序缓存
- feat: 系统媒体控制（Windows SMTC / Linux MPRIS / Apple Now Playing）
- feat: 关注开播状态增量刷新，直播间继承进行中的刷新
- feat: 多播放格子加载态沿用播放器加载浮层
- feat: 直播间快捷键优化，Esc 统一返回
- feat: 核心解耦并新增 C ABI
- fix: 修复抖音部分直播间反复缓冲
- fix: 修复 Android 端 mpv 内置 stats OSD 不可用
- fix: 修复 B 站登录入口悬空路由与缺失账号参数
- fix: 统一媒体控制与自动暂停的开关口径
- chore: media-kit 升级到 917d80ca（新 libmpv）

## 1.8.14

- fix: 进一步修正douyu断流问题
- tips: ios和macos用户请到action更新测试或者下载上游仓库版本

## 1.8.13

- feat: 支持自定义数据目录 (data_hive_ce) #174
- fix: douyu, 需要在配置douyu参数 说明 #182
- fix: 统一关注业务逻辑，修复tag数据混乱 #178
- fix: Windows屏幕亮度重置问题 #180
- 一些数据错误和潜在问题的修复
- 一些细节调整
- 关于linux的一系列修复 @pugaizai
- tips: ios和macos用户请到action更新测试或者下载上游仓库版本

## 1.8.12

- 基于v10811的热修版本：aur 以及 部分ui修复 #173
- feat: 允许按tag排序
- feat: 自由画面尺寸功能 #156
- feat: windows NVIDIA RTX VSR @ZhaiXB
- feat: 房间专属屏蔽词和屏蔽用户
- feat: PC端小窗记忆/开屏最大化
- feat: 弹幕随屏幕尺寸放缩
- feat: 允许禁用滑动调节亮度/音量
- feat: pc端参数启动应用
- fix: huya弹幕完整性
- 一些数据错误和潜在问题的修复
- 一些细节调整
- 关于linux的一系列修复 @pugaizai
- tips: ios和macos用户请到action更新测试或者下载上游仓库版本
