import 'package:intl/intl.dart';

/// 缺失值防护：避免接口返回 null、空串或字面 "null" 直接露在界面上。
extension StringX on String? {
  bool get isUsable {
    final value = this?.trim();
    return value != null && value.isNotEmpty && value != 'null';
  }

  String orPlaceholder([String placeholder = '-']) {
    if (!isUsable) return placeholder;
    return this!.trim();
  }
}

/// 本地化日期时间格式化（依赖 `intl`）。
extension DateTimeX on DateTime? {
  String formattedDateTime([String locale = 'zh_CN']) {
    if (this == null) return '-';
    return DateFormat('yyyy年M月d日 HH:mm', locale).format(this!);
  }

  String formattedDate([String locale = 'zh_CN']) {
    if (this == null) return '-';
    return DateFormat('yyyy年M月d日', locale).format(this!);
  }

  String formattedShortDate([String locale = 'zh_CN']) {
    if (this == null) return '-';
    return DateFormat('M月d日', locale).format(this!);
  }

  String formattedWeekdayDate([String locale = 'zh_CN']) {
    if (this == null) return '-';
    return DateFormat('M月d日 EEEE', locale).format(this!);
  }

  String formattedMonth([String locale = 'zh_CN']) {
    if (this == null) return '-';
    return DateFormat('M月', locale).format(this!);
  }

  String formattedYearMonth([String locale = 'zh_CN']) {
    if (this == null) return '-';
    return DateFormat('yyyy年M月', locale).format(this!);
  }

  String formattedShortDateTime([String locale = 'zh_CN']) {
    if (this == null) return '-';
    return DateFormat('M月d日 HH:mm', locale).format(this!);
  }

  String get formattedTime {
    if (this == null) return '-';
    return DateFormat('HH:mm').format(this!);
  }

  String formattedContextualDateTime([String locale = 'zh_CN']) {
    if (this == null) return '-';
    if (isToday) return formattedTime;

    final now = DateTime.now();
    if (this!.year == now.year) {
      return DateFormat('M月d日 HH:mm', locale).format(this!);
    }
    return DateFormat('yyyy年M月d日 HH:mm', locale).format(this!);
  }

  String formattedLogDateTime([String locale = 'zh_CN']) {
    if (this == null) return '-';
    return DateFormat('yyyy年M月d日 HH:mm:ss', locale).format(this!);
  }

  /// 今天 HH:mm · 昨天 HH:mm · M月d日 HH:mm · yyyy年M月d日
  String formattedDayOrDate([String locale = 'zh_CN']) {
    if (this == null) return '-';
    if (isToday) return '今天 $formattedTime';
    if (isYesterday) return '昨天 $formattedTime';
    final now = DateTime.now();
    if (this!.year == now.year) {
      return '${formattedShortDate(locale)} $formattedTime';
    }
    return formattedDate(locale);
  }

  String get formattedForBackend {
    if (this == null) return '';
    return DateFormat('yyyy-MM-dd').format(this!);
  }

  bool get isToday {
    if (this == null) return false;
    final now = DateTime.now();
    return this!.year == now.year && this!.month == now.month && this!.day == now.day;
  }

  bool get isYesterday {
    if (this == null) return false;
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    return this!.year == yesterday.year && this!.month == yesterday.month && this!.day == yesterday.day;
  }
}

/// 本地化数字格式化：用于人数、计数与金额。
extension NumX on num {
  String humanizedCount({int? decimalDigits, String? locale}) {
    return NumberFormat.decimalPatternDigits(
      locale: locale,
      decimalDigits: decimalDigits,
    ).format(this);
  }

  String humanizedCurrency(String code, {String? locale}) {
    return NumberFormat.simpleCurrency(
      locale: locale,
      name: code,
    ).format(this);
  }

  String humanizedCompact({String? locale}) {
    return NumberFormat.compact(locale: locale).format(this);
  }
}
