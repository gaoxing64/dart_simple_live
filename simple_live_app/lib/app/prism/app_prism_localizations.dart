import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/l10n.dart';

/// `prism_ui` 组件内置交互文案的简体中文本地化实现。
class AppPrismLocalizations extends UiLocalizations {
  AppPrismLocalizations();

  static const LocalizationsDelegate<UiLocalizations> delegate = _AppPrismLocalizationsDelegate();

  @override
  String get back => '返回';

  @override
  String get cancel => '取消';

  @override
  String get clearSearch => '清除搜索';

  @override
  String get close => '关闭';

  @override
  String get copy => '复制';

  @override
  String get cut => '剪切';

  @override
  String get dialog => '对话框';

  @override
  String get hidePassword => '隐藏密码';

  @override
  String get more => '更多';

  @override
  String get noSearchResults => '无搜索结果';

  @override
  String get paste => '粘贴';

  @override
  String get reset => '重置';

  @override
  String get select => '选择';

  @override
  String get search => '搜索';

  @override
  String get selectAll => '全选';

  @override
  String get showLess => '收起';

  @override
  String get showMore => '展开';

  @override
  String get showPassword => '显示密码';

  @override
  String get sort => '排序';

  @override
  String get submit => '确定';
}

class _AppPrismLocalizationsDelegate extends LocalizationsDelegate<UiLocalizations> {
  const _AppPrismLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<UiLocalizations> load(Locale locale) => SynchronousFuture<UiLocalizations>(AppPrismLocalizations());

  @override
  bool shouldReload(_AppPrismLocalizationsDelegate old) => false;
}
