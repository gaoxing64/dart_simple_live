import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/glyph.dart';
import 'package:remixicon/remixicon.dart';
import 'package:simple_live_app/app/prism/app_glyphs.dart';

class Constant {
  static const String kUpdateFollow = 'UpdateFollow';
  static const String kUpdateHistory = 'UpdateHistory';
  static const String kUpdateAccount = 'UpdateAccount';

  static final Map<String, HomePageItem> allHomePages = {
    'recommend': HomePageItem(
      iconData: Remix.home_smile_line,
      glyph: AppGlyphs.home,
      title: '首页',
      index: 0,
    ),
    'follow': HomePageItem(
      iconData: Remix.heart_line,
      glyph: AppGlyphs.follow,
      title: '关注',
      index: 1,
    ),
    'category': HomePageItem(
      iconData: Remix.apps_line,
      glyph: AppGlyphs.category,
      title: '分类',
      index: 2,
    ),
    'user': HomePageItem(
      iconData: Remix.user_smile_line,
      glyph: AppGlyphs.mine,
      title: '我的',
      index: 3,
    ),
  };

  static const String kBiliBili = 'bilibili';
  static const String kDouyu = 'douyu';
  static const String kHuya = 'huya';
  static const String kDouyin = 'douyin';
  static const String kTwitch = 'twitch';
}

class HomePageItem {
  final IconData iconData;
  final Glyph glyph;
  final String title;
  final int index;
  HomePageItem({
    required this.iconData,
    required this.glyph,
    required this.title,
    required this.index,
  });
}

enum DownloadState {
  notDownloaded,
  downloading,
  downloaded,
}

enum SortMethod {
  watchDuration,
  siteId,
  recently,
  online,
  tag,
}

extension SortMethodStore on SortMethod {
  String get storeValue => name;
  static SortMethod fromStore(String? v) {
    if (v == null) return SortMethod.watchDuration;
    return SortMethod.values.firstWhere(
      (e) => e.name == v,
      orElse: () => SortMethod.watchDuration,
    );
  }
}
