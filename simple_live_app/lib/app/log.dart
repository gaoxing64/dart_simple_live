import 'dart:convert';
import 'dart:io';

import 'dart:ui' show Color;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:livecore/livecore.dart';
import 'package:logger/logger.dart';
import 'package:path_provider/path_provider.dart';
import 'package:simple_live_app/app/prism/app_theme.dart' show AppPalette;
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';

class Log {
  static LogFileWriter? logFileWriter;
  static void initWriter() {
    logFileWriter = LogFileWriter();
  }

  static void disposeWriter() {
    logFileWriter?.close();
    logFileWriter = null;
  }

  static void writeLog(Object content, [Level level = Level.info]) {
    final sanitized = LogSanitizer.redactText(content.toString());
    logFileWriter?.write("[${level.name.toUpperCase()}] $_currentTime：$sanitized");
  }

  static RxList<DebugLogModel> debugLogs = <DebugLogModel>[].obs;

  static void addDebugLog(String content, Color? color) {
    if (kReleaseMode) {
      return;
    }
    var sanitized = LogSanitizer.redactText(content);
    if (sanitized.contains("请求响应")) {
      sanitized = sanitized.split("\n").join('\n💡 ');
    }
    try {
      debugLogs.insert(0, DebugLogModel(DateTime.now(), sanitized, color: color));
    } catch (e) {
      if (kDebugMode) {
        print(LogSanitizer.sanitizeError(e));
      }
    }
  }

  static Logger logger = Logger(
    printer: PrettyPrinter(
      methodCount: 0,
      errorMethodCount: 8,
      lineLength: 120,
      colors: true,
      printEmojis: true,
      dateTimeFormat: DateTimeFormat.none,
    ),
  );

  static void d(String message, [bool writeFile = true]) {
    final sanitized = LogSanitizer.redactText(message);
    addDebugLog(sanitized, AppPalette.orange);
    logger.d("${DateTime.now().toString()}\n$sanitized");
    if (writeFile) {
      writeLog(sanitized, Level.debug);
    }
  }

  static void i(String message, [bool writeFile = true]) {
    final sanitized = LogSanitizer.redactText(message);
    addDebugLog(sanitized, AppPalette.blue);
    logger.i("${DateTime.now().toString()}\n$sanitized");
    if (writeFile) {
      writeLog(sanitized, Level.info);
    }
  }

  static void e(String message, StackTrace stackTrace, [bool writeFile = true]) {
    final sanitized = LogSanitizer.redactText(message);
    final sanitizedStack = LogSanitizer.redactText(stackTrace.toString());
    addDebugLog('$sanitized\r\n\r\n$sanitizedStack', AppPalette.red);
    logger.e("${DateTime.now().toString()}\n$sanitized", stackTrace: StackTrace.fromString(sanitizedStack));
    if (writeFile) {
      writeLog("$sanitized\n$sanitizedStack", Level.error);
    }
  }

  static void w(String message, [bool writeFile = true]) {
    final sanitized = LogSanitizer.redactText(message);
    addDebugLog(sanitized, AppPalette.pink);
    logger.w("${DateTime.now().toString()}\n$sanitized");
    if (writeFile) {
      writeLog(sanitized, Level.warning);
    }
  }

  /// 将异常对象转为可读文本（展开 Rust 侧 `CoreError`，避免出现 `Instance of 'CoreError'`）。
  static String formatError(Object? obj) {
    if (obj == null) {
      return '';
    }
    if (obj is CoreError) {
      return obj.statusCode != 0 ? 'CoreError(${obj.statusCode}): ${obj.message}' : obj.message;
    }
    return obj.toString();
  }

  static void logPrint(dynamic obj, [bool writeFile = true]) {
    final sanitized = LogSanitizer.redactText(formatError(obj));
    addDebugLog(sanitized, AppPalette.red);
    if (writeFile) {
      writeLog(sanitized, Level.info);
    }
    if (kDebugMode) {
      print(sanitized);
    }
  }

  static String get _currentTime => Utils.timeFormat.format(DateTime.now());
}

class LogFileWriter {
  static const int maxLogFiles = 10;
  static const int maxFileBytes = 5 * 1024 * 1024;
  static const Duration maxLogAge = Duration(days: 7);

  late String fileName;
  IOSink? fileWriter;
  int _writtenBytes = 0;
  bool _truncatedNotified = false;

  LogFileWriter() {
    var dt = DateFormat("yyyy-MM-dd HH-mm-ss").format(DateTime.now());
    fileName = "$dt.log";
    initFile();
  }

  Future<void> initFile() async {
    var supportDir = await getApplicationSupportDirectory();
    var logDir = Directory("${supportDir.path}/log");
    if (!await logDir.exists()) {
      await logDir.create(recursive: true);
    }
    await _pruneOldLogs(logDir);
    var logFile = File("${logDir.path}/$fileName");
    fileWriter = logFile.openWrite(mode: FileMode.append);
    writeSystemInfo();
  }

  Future<void> _pruneOldLogs(Directory logDir) async {
    try {
      final now = DateTime.now();
      final files = <File>[];
      await for (final entity in logDir.list()) {
        if (entity is File && entity.path.endsWith('.log')) {
          files.add(entity);
        }
      }
      files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
      for (var i = 0; i < files.length; i++) {
        final file = files[i];
        final expired = now.difference(file.lastModifiedSync()) > maxLogAge;
        if (expired || i >= maxLogFiles - 1) {
          await file.delete().catchError((_) => file);
        }
      }
    } catch (_) {
      // 清理失败不影响日志功能
    }
  }

  void write(String content) {
    final sink = fileWriter;
    if (sink == null) {
      return;
    }
    final line = "$content\r\n";
    final size = utf8.encode(line).length;
    if (_writtenBytes + size > maxFileBytes) {
      if (!_truncatedNotified) {
        _truncatedNotified = true;
        sink.write("[WARNING] log file reached size cap, subsequent entries omitted.\r\n");
      }
      return;
    }
    _writtenBytes += size;
    sink.write(line);
  }

  Future close() async {
    await fileWriter?.close();
    fileWriter = null;
  }

  /// 仅记录排障所需的非唯一性系统摘要，避免写入设备序列号、用户名、计算机名等标识信息。
  Future<void> writeSystemInfo() async {
    final deviceInfo = DeviceInfoPlugin();
    write("System Info:");
    write("Current Time: ${DateTime.now()}");
    write("Platform: ${Platform.operatingSystem}");
    write("OS Version: ${Platform.operatingSystemVersion}");
    write("Locale: ${Platform.localeName}");
    write("App Version: ${Utils.packageInfo.version}+${Utils.packageInfo.buildNumber}");
    try {
      if (Platform.isAndroid) {
        final info = await deviceInfo.androidInfo;
        write("Android: sdk=${info.version.sdkInt}, release=${info.version.release}, "
            "brand=${info.brand}, model=${info.model}, abis=${info.supportedAbis}");
      } else if (Platform.isIOS) {
        final info = await deviceInfo.iosInfo;
        write("iOS: system=${info.systemName} ${info.systemVersion}, model=${info.utsname.machine}");
      } else if (Platform.isLinux) {
        final info = await deviceInfo.linuxInfo;
        write("Linux: distro=${info.name}, version=${info.versionId}");
      } else if (Platform.isMacOS) {
        final info = await deviceInfo.macOsInfo;
        write("macOS: version=${info.osRelease}, arch=${info.arch}, model=${info.model}");
      } else if (Platform.isWindows) {
        final info = await deviceInfo.windowsInfo;
        write(
            "Windows: product=${info.productName}, build=${info.buildNumber}, arch=${info.majorVersion}.${info.minorVersion}");
      }
    } catch (_) {
      write("Device Info: unavailable");
    }
    write("End System Info");
  }
}

class DebugLogModel {
  final String content;
  final DateTime datetime;
  final Color? color;
  DebugLogModel(this.datetime, this.content, {this.color});
}
