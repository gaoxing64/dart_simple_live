import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/app/controller/base_controller.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/m3e_tokens.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';
import 'package:simple_live_app/services/firebase_service.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_app/services/settings_export_policy.dart';
import 'package:window_manager/window_manager.dart';

class OtherSettingsController extends BaseController {
  RxList<LogFileModel> logFiles = <LogFileModel>[].obs;

  var videoOutputDrivers = {
    "gpu": "gpu",
    "gpu-next": "gpu-next",
    "xv": "xv (X11 only)",
    "x11": "x11 (X11 only)",
    "vdpau": "vdpau (X11 only)",
    "direct3d": "direct3d (Windows only)",
    "sdl": "sdl",
    "dmabuf-wayland": "dmabuf-wayland",
    "vaapi": "vaapi",
    "null": "null",
    "libmpv": "libmpv",
    "mediacodec_embed": "mediacodec_embed (Android only)",
  };

  var audioOutputDrivers = {
    "null": "null (No audio output)",
    "pulse": "pulse (Linux, uses PulseAudio)",
    "pipewire": "pipewire (Linux, via Pulse compatibility or native)",
    "alsa": "alsa (Linux only)",
    "oss": "oss (Linux only)",
    "jack": "jack (Linux/macOS, low-latency audio)",
    "directsound": "directsound (Windows only)",
    "wasapi": "wasapi (Windows only)",
    "winmm": "winmm (Windows only, legacy API)",
    "audiounit": "audiounit (iOS only)",
    "coreaudio": "coreaudio (macOS only)",
    "opensles": "opensles (Android only)",
    "audiotrack": "audiotrack (Android only)",
    "aaudio": "aaudio (Android only)",
    "pcm": "pcm (Cross-platform)",
    "sdl": "sdl (Cross-platform, via SDL library)",
    "openal": "openal (Cross-platform, OpenAL backend)",
    "libao": "libao (Cross-platform, uses libao library)",
    "auto": "auto (Not available)"
  };

  var hardwareDecoder = {
    "no": "no",
    "auto": "auto",
    "auto-safe": "auto-safe",
    "yes": "yes",
    "auto-copy": "auto-copy",
    "d3d11va": "d3d11va",
    "d3d11va-copy": "d3d11va-copy",
    "videotoolbox": "videotoolbox",
    "videotoolbox-copy": "videotoolbox-copy",
    "vaapi": "vaapi",
    "vaapi-copy": "vaapi-copy",
    "nvdec": "nvdec",
    "nvdec-copy": "nvdec-copy",
    "drm": "drm",
    "drm-copy": "drm-copy",
    "vulkan": "vulkan",
    "vulkan-copy": "vulkan-copy",
    "dxva2": "dxva2",
    "dxva2-copy": "dxva2-copy",
    "vdpau": "vdpau",
    "vdpau-copy": "vdpau-copy",
    "mediacodec": "mediacodec",
    "mediacodec-copy": "mediacodec-copy",
    "cuda": "cuda",
    "cuda-copy": "cuda-copy",
    "crystalhd": "crystalhd",
    "rkmpp": "rkmpp"
  };

  @override
  void onInit() {
    loadLogFiles();
    super.onInit();
  }

  void setFirebaseEnable(bool e) {
    AppSettingsController.instance.setFirebaseEnable(e);
    FirebaseService.setCrashlytics(e);
  }

  void setLogEnable(bool e) {
    AppSettingsController.instance.setLogEnable(e);
    if (e) {
      Log.initWriter();
      Future.delayed(const Duration(milliseconds: 100), () {
        loadLogFiles();
      });
    } else {
      Log.disposeWriter();
    }
  }

  void loadLogFiles() async {
    var supportDir = await getApplicationSupportDirectory();
    var logDir = Directory("${supportDir.path}/log");
    if (!await logDir.exists()) {
      await logDir.create();
    }
    logFiles.clear();
    await logDir.list().forEach((element) {
      var file = element as File;
      var name = p.basename(file.path);
      var time = file.lastModifiedSync();
      var size = file.lengthSync();
      logFiles.add(LogFileModel(name, file.path, time, size));
    });
    //logFiles 名称倒序
    logFiles.sort((a, b) => b.time.compareTo(a.time));
  }

  void cleanLog() async {
    if (AppSettingsController.instance.logEnable.value) {
      SmartDialog.showToast("请先关闭日志记录");
      return;
    }

    var supportDir = await getApplicationSupportDirectory();
    var logDir = Directory("${supportDir.path}/log");
    if (await logDir.exists()) {
      await logDir.delete(recursive: true);
    }
    loadLogFiles();
  }

  Future<Uint8List> _readSanitizedLogBytes(LogFileModel item) async {
    final rawBytes = await File(item.path).readAsBytes();
    final rawText = utf8.decode(rawBytes, allowMalformed: true);
    final redacted = LogSanitizer.redactText(rawText);
    return Uint8List.fromList(utf8.encode(redacted));
  }

  Future<void> shareLogFile(LogFileModel item) async {
    final confirmed = await Utils.showAlertDialog(
      "日志已自动脱敏敏感凭证，但仍可能包含直播间标题或访问记录等排障信息，是否继续分享？",
      title: "分享日志文件",
      confirm: "继续分享",
    );
    if (!confirmed) {
      return;
    }
    try {
      final bytes = await _readSanitizedLogBytes(item);
      final tempDir = await getTemporaryDirectory();
      final exportDir = Directory(p.join(tempDir.path, 'sanitized_logs'));
      if (!await exportDir.exists()) {
        await exportDir.create(recursive: true);
      }
      final tempFile = File(p.join(exportDir.path, p.basename(item.path)));
      await tempFile.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(tempFile.path)]));
    } catch (e) {
      Log.logPrint(LogSanitizer.sanitizeError(e));
      M3EHaptics.error();
      SmartDialog.showToast("分享失败");
    }
  }

  void saveLogFile(LogFileModel item) async {
    try {
      final confirmed = await Utils.showAlertDialog(
        "日志已自动脱敏敏感凭证，但仍可能包含直播间标题或访问记录等排障信息，是否继续保存？",
        title: "保存日志文件",
        confirm: "继续保存",
      );
      if (!confirmed) {
        return;
      }
      var bytes = await _readSanitizedLogBytes(item);

      // Android/iOS/Web 上 FilePicker 会直接写入，必须把内容一并传过去
      var inlineSave = Platform.isAndroid || Platform.isIOS || kIsWeb;

      var filePath = await FilePicker.saveFile(
        allowedExtensions: ['log'],
        type: FileType.custom,
        fileName: item.name,
        bytes: inlineSave ? bytes : null,
      );

      if (filePath == null && !kIsWeb) {
        SmartDialog.showToast("保存取消");
        return;
      }

      // 桌面平台需要手动写入
      if (!inlineSave && filePath != null) {
        await File(filePath).writeAsBytes(bytes);
      }

      M3EHaptics.success();
      SmartDialog.showToast("保存成功");
    } catch (e) {
      Log.logPrint(LogSanitizer.sanitizeError(e));
      M3EHaptics.error();
      SmartDialog.showToast("保存失败");
    }
  }

  void exportConfig() async {
    try {
      // 仅导出白名单内的纯偏好设置，严禁包含 Cookie、WebDAV 凭据或本机状态键。
      var data = {
        "type": "golive",
        "platform": Platform.operatingSystem,
        "version": 2,
        "time": DateTime.now().millisecondsSinceEpoch,
        "config": SettingsExportPolicy.filterForExport(LocalStorageService.instance.settingsBox.toMap()),
        "shield": LocalStorageService.instance.shieldBox.toMap(),
      };

      var bytes = Uint8List.fromList(utf8.encode(jsonEncode(data)));

      // FilePicker 直接写入
      var inlineSave = Platform.isAndroid || Platform.isIOS || kIsWeb;

      var path = await FilePicker.saveFile(
        allowedExtensions: ['json'],
        type: FileType.custom,
        fileName: "golive_config.json",
        bytes: inlineSave ? bytes : null,
      );

      if (path == null && !kIsWeb) {
        SmartDialog.showToast("保存取消");
        return;
      }

      // 桌面平台需要手动写入
      if (!inlineSave && path != null) {
        await File(path).writeAsBytes(bytes);
      }

      SmartDialog.showToast("保存成功");
    } catch (e) {
      Log.logPrint(e);
      SmartDialog.showToast("导出失败:$e");
    }
  }

  void importConfig() async {
    try {
      var file = await FilePicker.pickFiles(
        allowedExtensions: ['json'],
        type: FileType.custom,
      );
      if (file == null) {
        return;
      }
      var filePath = file.files.single.path!;
      var data = jsonDecode(await File(filePath).readAsString());
      if (data["type"] != "golive") {
        SmartDialog.showToast("不支持的配置文件");
        return;
      }
      // 检查platform
      if (data["platform"] != Platform.operatingSystem &&
          !await Utils.showAlertDialog("导入配置文件平台不匹配,是否继续导入?", title: "平台不匹配")) {
        return;
      }
      var rawConfig = data["config"];
      if (rawConfig is! Map) {
        SmartDialog.showToast("配置文件格式错误");
        return;
      }
      final safeConfig = SettingsExportPolicy.filterForImport(rawConfig);
      // 仅覆盖白名单偏好项，保留本机敏感/遥测/数据库版本等非导出键。
      await LocalStorageService.instance.settingsBox.putAll(safeConfig);
      var rawShield = data["shield"];
      if (rawShield is Map) {
        await LocalStorageService.instance.shieldBox.clear();
        await LocalStorageService.instance.shieldBox.putAll(
          rawShield.map((k, v) => MapEntry(k.toString(), v.toString())),
        );
      }
      SmartDialog.showToast("导入成功,重启生效");
    } catch (e) {
      Log.logPrint(LogSanitizer.sanitizeError(e));
      SmartDialog.showToast("导入失败");
    }
  }

  void resetDefaultConfig() {
    Utils.showAlertDialog("是否重置所有配置为默认值?").then((value) {
      if (value) {
        LocalStorageService.instance.settingsBox.clear();
        LocalStorageService.instance.shieldBox.clear();
        SmartDialog.showToast("重置成功,重启生效");
      }
    });
  }

  Future<void> setWindowMaxAuto(bool e) async {
    AppSettingsController.instance.setWindowMaxAuto(e);
    if (e) {
      var maxState = await windowManager.isMaximized();
      AppSettingsController.instance.setWindowMaxState(maxState);
    }
  }
}

class LogFileModel {
  late String name;
  late String path;
  late DateTime time;
  late int size;
  LogFileModel(this.name, this.path, this.time, this.size);
}
