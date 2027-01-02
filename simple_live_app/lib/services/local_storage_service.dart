import 'package:get/get.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';

class LocalStorageService extends GetxService {
  static LocalStorageService get instance => Get.find<LocalStorageService>();

  /// 首次运行
  static const String kFirstRun = "FirstRun";

  /// 最近一次已经查看过更新内容的版本。
  static const String kLastSeenVersion = "LastSeenVersion";

  /// 观看记录滑删提示是否已经播放。
  static const String kHistorySwipeHintShown = "HistorySwipeHintShown";

  /// 缩放模式
  static const String kPlayerScaleMode = "ScaleMode";

  /// 用户自定义宽高比
  static const String kPlayerAspectByUser = "PlayerAspectByUser";

  /// 用户自定义画面宽度
  static const String kPlayerAspectWidth = "PlayerAspectWidth";

  /// 用户自定义画面高度
  static const String kPlayerAspectHeight = "PlayerAspectHeight";

  /// 网站排序
  static const String kSiteSort = "SiteSort";

  /// 首页排序
  static const String kHomeSort = "HomeSort";

  /// 底部导航栏样式
  /// * [0] 标准
  /// * [1] 悬浮 dock
  /// * [2] 旧版「悬浮玻璃」样式；Liquid Glass 已整体移除，存量值迁移为 [1]
  static const String kNavBarStyle = "NavBarStyle";

  /// 悬浮玻璃导航栏（更早版本的开关，已由 [kNavBarStyle] 取代）
  ///
  /// 仅用于读取旧值迁移，不再写入。
  static const String kFloatingGlassNavBar = "FloatingGlassNavBar";

  /// 首页顶栏收起
  static const String kHideTopBar = "HideTopBar";

  /// 首页底栏收起
  static const String kHideBottomBar = "HideBottomBar";

  /// 顶/底栏收起类型
  /// * [0] 即时
  /// * [1] 同步
  static const String kBarHideType = "BarHideType";

  /// 显示模式
  /// * [0] 跟随系统
  /// * [1] 浅色模式
  /// * [2] 深色模式
  static const String kThemeMode = "ThemeMode";

  /// DEBUG模式
  static const String kDebugModeKey = "DebugMode";

  /// 弹幕大小
  static const String kDanmuSize = "DanmuSize";

  /// 弹幕速度
  static const String kDanmuSpeed = "DanmuSpeed";

  /// 弹幕区域
  static const String kDanmuArea = "DanmuArea";

  /// 弹幕透明度
  static const String kDanmuOpacity = "DanmuOpacity";

  /// 弹幕描边大小
  static const String kDanmuStrokeWidth = "DanmuStrokeWidth";

  /// 弹幕-屏蔽滚动
  static const String kDanmuHideScroll = "DanmuHideScroll";

  /// 弹幕-屏蔽底部
  static const String kDanmuHideBottom = "DanmuHideBottom";

  /// 弹幕-屏蔽顶部
  static const String kDanmuHideTop = "DanmuHideTop";

  /// 弹幕-顶部边距
  static const String kDanmuTopMargin = "DanmuTopMargin";

  /// 弹幕-底部边距
  static const String kDanmuBottomMargin = "DanmuBottomMargin";

  /// 弹幕开启
  static const String kDanmuEnable = "DanmuEnable";

  /// 弹幕去重
  static const String kDanmakuMaskEnable = "DanmakuMaskEnable";

  /// 弹幕去重模式：true=重复合并计数显示，false=直接屏蔽重复
  static const String kDanmakuMergeEnable = "DanmakuMergeEnable";

  /// 弹幕表情包（目前仅 B 站）
  static const String kDanmuEmoticonEnable = "DanmuEmoticonEnable";

  /// 弹幕彩色文字格式化
  static const String kDanmuFormatColorEnable = "DanmuFormatColorEnable";

  /// 弹幕字重
  static const String kDanmuFontWeight = "DanmuFontWeight";

  /// 弹幕随屏幕缩放
  static const String kDanmakuFontClamped = "DanmakuFontClamped";

  /// 弹幕随屏蔽缩放速度比率：upSens_放大/downSens_缩小
  static const String kDanmakuFontClampUpSens = "DanmakuFontClampUpSens";

  static const String kDanmakuFontClampDownSens = "DanmakuFontClampDownSens";

  /// 弹幕去重参数--文本归一化
  static const String kDanmuTextNormalization = "DanmuTextNormalization";

  /// 弹幕去重参数--窗口大小：10s-60s
  static const String kDanmuWindowMs = "DanmuWindowMs";

  /// 弹幕去重参数--开启去重频率限制
  static const String kDanmuFrequencyControl = "DanmuFrequencyControl";

  /// 弹幕去重参数--去重频率限制
  static const String kDanmuMaxFrequency = "DanmuMaxFrequency";

  /// 硬件解码
  static const String kHardwareDecode = "HardwareDecode";

  /// 聊天区文字大小
  static const String kChatTextSize = "ChatTextSize";

  /// 聊天区间隔
  static const String kChatTextGap = "ChatTextGap";

  /// 聊天区自动翻译总开关（默认关闭）
  static const String kChatTranslateEnabled = "ChatTranslateEnabled";

  /// 聊天区自动翻译平台范围（0=仅海外平台，1=所有平台）
  static const String kChatTranslateScope = "ChatTranslateScope";

  /// 聊天区翻译目标语言代码（如 zh / en / ja）
  static const String kChatTranslateTargetLang = "ChatTranslateTargetLang";

  /// 聊天区译文展示模式（0=双语对照，1=仅显示译文）
  static const String kChatTranslateDisplayMode = "ChatTranslateDisplayMode";

  /// 聊天区翻译模型（哔哩哔哩 Index-Translate）
  static const String kChatTranslateModel = "ChatTranslateModel";

  /// 直播间横屏聊天侧栏宽度（逻辑像素）
  static const String kLiveRoomSidebarWidth = "LiveRoomSidebarWidth";

  /// 播放清晰度，0=低，1=中，2=高
  static const String kQualityLevel = "QualityLevel";

  /// 蜂窝网络下播放清晰度，0=低，1=中，2=高
  static const String kQualityLevelCellular = "QualityLevelCellular";

  /// 开启定时关闭
  static const String kAutoExitEnable = "AutoExitEnable";

  /// 定时关闭时间（分钟）
  static const String kAutoExitDuration = "AutoExitDuration";

  /// 房间内定时关闭时间（分钟）
  /// 需要一个不同的 key，因为用户在房间内设置的倒计时和全局的可能不同。
  static const String kRoomAutoExitDuration = "RoomAutoExitDuration";

  /// 播放器兼容模式
  static const String kPlayerCompatMode = "PlayerCompatMode";

  /// 播放器后台自动暂停
  static const String kPlayerAutoPause = "PlayerAutoPause";

  /// 系统媒体控制：是否把当前直播间投影到系统的媒体面（通知栏/锁屏、
  /// Now Playing、SMTC、MPRIS）。默认开。
  ///
  /// 移动端不再单独存「后台播放」：媒体会话与前台服务那条通知是同一个东西，
  /// 旧键 `BackgroundPlay` 已停用（升级后一律以本键为准）。
  static const String kMediaControls = "MediaControls";

  /// 播放器缓冲区大小
  static const String kPlayerBufferSize = "PlayerBufferSize";

  /// 播放器强制使用HTTPS
  static const String kPlayerForceHttps = "PlayerForceHttps";

  /// Douyin设置hls优先
  static const String kDouyinHlsFirst = "DouyinHlsFirst";

  /// 起播 CDN 优选（排序、历史表现与首帧后后台测速/补充）
  static const String kCdnStartupOptimize = "CdnStartupOptimize";

  /// 卡顿时自动优选（仅连续缓冲满 10 秒或常规重试无效时触发）
  static const String kCdnStallAutoOptimize = "CdnStallAutoOptimize";

  /// 自动全屏
  static const String kAutoFullScreen = "AutoFullScreen";

  /// 播放器音量
  static const String kPlayerVolume = "PlayerVolume";

  /// 播放器最大音量（mpv volume-max，百分比）
  static const String kPlayerMaxVolume = "PlayerMaxVolume";

  /// 多开播放：批量入口一次预载几路（2~4）。
  ///
  /// 落盘而不是每次按平台重算：用户在桌面上试过「三路」之后到手机上开，
  /// 拿到的默认值理应还是他上次自己选的那个，而不是被平台偏好覆盖掉。
  /// 首次读到null 时由 [AppSettingsController] 按平台预填。
  static const String kMultiPlayDefaultTiles = "MultiPlayDefaultTiles";

  /// 多开播放：非聚焦格的音量比例（0~1，乘在总音量上）
  static const String kMultiPlayDuckVolume = "MultiPlayDuckVolume";

  /// 多开播放：是否自动压低非聚焦格（关掉时 [kMultiPlayDuckVolume] 不参与计算）
  static const String kMultiPlayDuckEnable = "MultiPlayDuckEnable";

  /// 多开播放：副格的 mpv 缓存上限（MiB）
  static const String kMultiPlayTileBufferSize = "MultiPlayTileBufferSize";

  /// 多开播放：是否显示各格的弹幕
  static const String kMultiPlayTileDanmaku = "MultiPlayTileDanmaku";

  /// 播放器音量
  static const String kVerticalDragLock = "VerticalDragLock";

  /// 直播间键盘快捷键（默认开启）
  static const String kKeyboardControl = "KeyboardControl";

  /// 播放器快捷键的**用户覆盖表**（JSON 字符串，见 `shortcut_binding.dart`）。
  ///
  /// 只存用户动过的项，空串＝全部用默认值。存字符串而不是 Map 是因为 Hive 里
  /// 嵌套 Map 的读回类型不稳（`dynamic` 取值时容易拿到 `Map<dynamic,dynamic>`），
  /// 而这份数据本来就要按动作名做增删。
  static const String kPlayerShortcuts = "PlayerShortcuts";

  /// 是否启用自定义键位（关＝全部走默认值，覆盖表保留但不生效）
  static const String kPlayerShortcutsCustom = "PlayerShortcutsCustom";

  /// 播放器控制项布局的**用户覆盖表**（JSON 字符串，见 `player_layout.dart`）。
  ///
  /// 只存被用户改过的宿主；一个宿主都没改时是空串。键名用枚举的 `name`
  /// 而不是序号：将来插入新的宿主/槽位/动作时，旧配置不会错位。
  static const String kPlayerLayout = "PlayerLayout";

  /// 小窗隐藏弹幕
  static const String kPIPHideDanmu = "PIPHideDanmu";

  /// 小窗锁定画面纵横比（默认开启）
  static const String kPipLockAspect = "PipLockAspect";

  /// 哔哩哔哩cookie
  static const String kBilibiliCookie = "BilibiliCookie";

  /// 抖音cookie
  static const String kDouyinCookie = "DouyinCookie";

  /// 斗鱼cookie
  static const String kDouyuCookie = "DouyuCookie";

  /// 斗鱼dy_did
  static const String kDouyuDyDid = "DouyuDyDid";

  /// 斗鱼ltp0
  static const String kDouyuLTP0 = "DouyuLTP0";

  ///主题色
  static const String kStyleColor = "kStyleColor";

  ///动态取色
  static const String kIsDynamic = "kIsDynamic";

  /// prism_ui 配色风格（0=vivid, 1=tinted, 2=soft, 3=monochrome）
  static const String kColorStyle = "ColorStyle";

  /// prism_ui 液态玻璃画质档位（0=关闭/纯色, 1=通透, 2=极致；仅存本机，不跨设备同步）
  static const String kLiquidGlassQuality = "LiquidGlassQuality";

  /// 自定义字体
  static const String kCustomFont = "CustomFont";

  /// 提示哔哩哔哩登录
  static const String kBilibiliLoginTip = "BilibiliLoginTip";

  /// 日志记录
  static const String kLogEnable = "LogEnable";

  /// Firebase数据分析
  static const String kFirebaseEnable = "FirebaseEnable";

  /// 开启自定义播放器视频输出
  static const String kCustomPlayerOutput = "CustomPlayerOutput";

  /// 视频输出驱动
  static const String kVideoOutputDriver = "VideoOutputDriver";

  /// 视频硬件解码器
  static const String kVideoHardwareDecoder = "VideoHardwareDecoder";

  /// 音频输出驱动
  static const String kAudioOutputDriver = "AudioOutputDriver";

  /// 视频硬件解码器
  static const String kVideoDoubleBuffering = "VideoDoubleBuffering";
  static const String kTimeShiftEnabled = "TimeShiftEnabled";
  static const String kTimeShiftSeconds = "TimeShiftSeconds";
  static const String kTimeShiftMiB = "TimeShiftMiB";

  /// 直播录制内容偏好：null=首次询问，0=视频和 XML，1=仅视频，2=视频和 ASS。
  static const String kRecordingContentMode = "RecordingContentMode";

  /// 直播录制自定义保存目录；空串=使用平台默认目录（不进入配置导出/云同步）。
  static const String kRecordingDirectory = "RecordingDirectory";

  /// NVIDIA RTX Video Super Resolution
  static const String kEnableRtxVsr = "EnableRtxVsr";

  /// 音量均衡（loudnorm，固定目标响度 -14 LUFS）
  static const String kVolumeNormalize = "VolumeNormalize";

  /// Stats 覆盖层后端（app = 应用自绘浮层 / mpv = mpv 内置 OSD）
  static const String kOSDBackend = "OSDBackend";

  /// 开启自动更新关注
  static const String kAutoUpdateFollowEnable = "AutoUpdateFollowEnable";

  /// 定时自动更新关注间隔（分钟）
  static const String kUpdateFollowDuration = "AutoUpdateFollowDuration";

  /// 开启多线程更新关注
  static const String kUpdateFollowThreadCount = "UpdateFollowThreadCount";

  /// WebDAV_服务器地址
  static const String kWebDAVUri = "WebDAVUri";

  /// WebDAV_文件夹
  static const String kWebDAVDirectory = "WebDAVDirectory";

  /// WebDAV_登录账号
  static const String kWebDAVUser = "WebDAVUser";

  /// WebDAV_登录密码
  static const String kWebDAVPassword = "kWebDAVPassword";

  /// WebDAV_最后一次上传时间
  static const String kWebDAVLastUploadTime = "kWebDAVLastUploadTime";

  /// WebDAV_最后一次备份时间
  static const String kWebDAVLastRecoverTime = "kWebDAVLastRecoverTime";

  /// windows 开屏最大化
  static const String kWindowMaxAuto = "WindowMaxAuto";
  static const String kWindowMaxState = "WindowMaxState";

  /// window窗口size
  static const String kWindowX = "WindowX";

  static const String kWindowY = "WindowY";

  static const String kWindowWidth = "WindowWidth";

  static const String kWindowHeight = "WindowHeight";

  /// window小窗size
  static const String kWindowPipX = "WindowPipX";

  static const String kWindowPipY = "WindowPipY";

  static const String kWindowPipWidth = "WindowPipWidth";

  static const String kWindowPipHeight = "WindowPipHeight";

  /// 关注列表排序方法
  static const String kFollowSortMethod = "FollowSortMethod";

  /// 关注列表样式
  static const String kFollowStyleNotGrid = "FollowStyleNotGrid";

  /// 关注页第二栏是否按平台分类（开启后显示平台标签，取代「智能分组」）
  static const String kFollowGroupBySite = "FollowGroupBySite";

  /// 按平台分类时单独显示的平台 id（逗号拼接）；缺失 = 全部平台
  static const String kFollowSiteGroupSites = "FollowSiteGroupSites";

  /// 数据库版本
  static const String kHiveDbVer = "kHiveDbVer";

  /// 隐藏不在线关注
  static const String kHideOfflineFollow = "HideOfflineFollow";

  /// 隐藏取消关注快速按钮
  static const String kHideRemoveFollow = "kHideRemoveFollow";

  /// 虎牙自定义 HYSDK_UA
  static const String kHuyaSdkUa = "HuyaSdkUa";

  /// 关注列表快照（直播状态缓存）
  static const String kFollowSnapshot = "FollowSnapshot";

  /// 开启关注列表快照
  static const String kFollowSnapshotEnable = "FollowSnapshotEnable";

  /// 休眠阈值（天）
  static const String kDormancyThreshold = "DormancyThreshold";

  /// 聚合搜索：一次搜索所有支持平台，结果不按平台 Tab 分隔
  static const String kAggregateSearchEnabled = "AggregateSearchEnabled";

  /// 应用内代理模式：0=关闭（直连），1=跟随系统代理，2=自定义代理
  static const String kProxyMode = "ProxyMode";

  /// 自定义代理协议：0=HTTP，1=SOCKS5
  static const String kProxyType = "ProxyType";

  /// 自定义代理服务器地址
  static const String kProxyHost = "ProxyHost";

  /// 自定义代理端口
  static const String kProxyPort = "ProxyPort";

  /// 绕过代理（直连）规则文本
  static const String kProxyBypass = "ProxyBypass";

  late Box settingsBox;
  late Box<String> shieldBox;
  late Box<String> cdnPoolBox;

  Future init() async {
    settingsBox = await Hive.openBox(
      "LocalStorage",
    );
    shieldBox = await Hive.openBox(
      "DanmuShield",
    );
    // 独立于 settingsBox：不进入 WebDAV 同步与配置导出。
    cdnPoolBox = await Hive.openBox<String>(
      "CdnHostPool",
    );
  }

  /// 敏感键集合：日志与配置导出严禁泄露这些键的值。
  static const Set<String> sensitiveKeys = {
    kBilibiliCookie,
    kDouyinCookie,
    kDouyuCookie,
    kDouyuDyDid,
    kDouyuLTP0,
    kWebDAVUri,
    kWebDAVUser,
    kWebDAVPassword,
    kProxyHost,
    kProxyBypass,
  };

  static bool isSensitiveKey(dynamic key) => key is String && sensitiveKeys.contains(key);

  static String _describeForLog(dynamic key, dynamic value) {
    if (isSensitiveKey(key)) {
      return LogSanitizer.redacted;
    }
    return value.runtimeType.toString();
  }

  T getValue<T>(dynamic key, T defaultValue) {
    try {
      var value = settingsBox.get(key, defaultValue: defaultValue) as T;
      Log.d("Get LocalStorage：$key (${_describeForLog(key, value)})");
      return value;
    } catch (e) {
      Log.logPrint(e);
      return defaultValue;
    }
  }

  T? getNullValue<T>(dynamic key, T? defaultValue) {
    try {
      var value = settingsBox.get(key, defaultValue: defaultValue) as T?;
      Log.d("Get LocalStorage：$key (${_describeForLog(key, value)})");
      return value;
    } catch (e) {
      Log.logPrint(e);
      return defaultValue;
    }
  }

  Future setValue<T>(dynamic key, T value) async {
    Log.d("Set LocalStorage：$key (${_describeForLog(key, value)})");
    return await settingsBox.put(key, value);
  }

  Future removeValue<T>(dynamic key) async {
    Log.d("Remove LocalStorage：$key");
    return await settingsBox.delete(key);
  }

  Future flush() async {
    return await settingsBox.flush();
  }
}
