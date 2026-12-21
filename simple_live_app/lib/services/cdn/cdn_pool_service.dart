import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/services/cdn/cdn_host_pool.dart';
import 'package:simple_live_app/services/cdn/douyin_builtin_cdn_hosts.dart';
import 'package:simple_live_app/services/local_storage_service.dart';

/// 独立于 `settingsBox` 的 Hive 存储后端，不会进入 WebDAV 同步与配置导出。
class HiveCdnPoolStore implements CdnPoolStore {
  HiveCdnPoolStore(this._key, {Box<String>? Function()? boxProvider})
      : _boxProvider = boxProvider ?? (() => LocalStorageService.instance.cdnPoolBox);

  final String _key;
  final Box<String>? Function() _boxProvider;

  @override
  String read() {
    try {
      return _boxProvider()?.get(_key) ?? '';
    } catch (e) {
      Log.logPrint(e);
      return '';
    }
  }

  @override
  void write(String value) {
    try {
      final box = _boxProvider();
      if (box == null) return;
      box.put(_key, value);
    } catch (e) {
      Log.logPrint(e);
    }
  }
}

/// 平台 CDN 主机池注册中心。
///
/// 本轮只为抖音注册平台池与被动学习；其它平台调用 [observe] / [poolFor]
/// 都是零开销空操作，不会误套抖音规则。
class CdnPoolService {
  CdnPoolService._();

  static final CdnPoolService instance = CdnPoolService._();

  static const String _douyinStoreKey = 'pool:douyin:v1';

  final Map<String, CdnHostPool> _pools = <String, CdnHostPool>{};
  CdnPoolStore? _storeOverride;
  DateTime Function()? _clockOverride;

  /// 获取平台对应的 CDN 主机池；当前未接入的平台返回 null。
  CdnHostPool? poolFor(String platformId) {
    if (platformId != Constant.kDouyin) {
      return null;
    }
    return _pools.putIfAbsent(
      platformId,
      () => CdnHostPool(
        platformId: Constant.kDouyin,
        classifier: const DouyinCdnHostClassifier(),
        store: _storeOverride ?? HiveCdnPoolStore(_douyinStoreKey),
        builtinHosts: kDouyinBuiltinCdnHosts,
        clock: _clockOverride,
      ),
    );
  }

  /// 从正常取流已有的数据中被动学习新主机。
  ///
  /// 即使「起播 CDN 优选」和「卡顿时自动优选」都关闭，也只做本地解析和去重保存：
  /// 不发请求、不测速、不评分、不改变线路顺序、不触发换线或提示。
  List<String> observe(String platformId, Iterable<String> urls) {
    final pool = poolFor(platformId);
    if (pool == null) {
      return const [];
    }
    return pool.observe(urls);
  }

  /// 统计一组地址所属的去重 CDN 节点组数量（未接入平台返回空集合）。
  Set<String> familiesOfUrls(String platformId, Iterable<String> urls) {
    final pool = poolFor(platformId);
    if (pool == null) {
      return const {};
    }
    final result = <String>{};
    for (final raw in urls) {
      final host = Uri.tryParse(raw.trim())?.host.toLowerCase() ?? '';
      if (host.isEmpty || !pool.classifier.accepts(host)) continue;
      result.add(pool.classifier.familyOf(host));
    }
    return result;
  }

  /// 池中是否存在当前房间地址集合尚未覆盖的节点组。
  bool hasSupplementalFamily(String platformId, Iterable<String> currentUrls) {
    final pool = poolFor(platformId);
    if (pool == null) {
      return false;
    }
    final current = familiesOfUrls(platformId, currentUrls);
    return pool.families.any((family) => !current.contains(family));
  }

  @visibleForTesting
  void configureForTest({
    CdnPoolStore? store,
    DateTime Function()? clock,
  }) {
    _pools.clear();
    _storeOverride = store;
    _clockOverride = clock;
  }

  @visibleForTesting
  void resetForTest() {
    _pools.clear();
    _storeOverride = null;
    _clockOverride = null;
  }
}
