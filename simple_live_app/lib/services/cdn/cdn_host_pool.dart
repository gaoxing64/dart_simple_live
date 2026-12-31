import 'dart:convert';

import 'package:simple_live_app/app/log.dart';

/// 平台 CDN 主机识别规则。
///
/// 各平台自行实现：抖音的 `pull-flv-*` / `pull-hls-*` 命名规则不能套到其它平台。
abstract class CdnHostClassifier {
  const CdnHostClassifier();

  /// 是否属于该平台的拉流主机（图片、接口等其它域名不进池）。
  bool accepts(String host);

  /// 归并同一组边缘节点的不同协议入口（如 FLV / HLS），返回节点组名。
  String familyOf(String host);
}

/// 抖音拉流主机识别。
///
/// 只认 `pull-*.douyincdn.com` / `pull-*.douyinliving.com` 这类拉流主机；
/// FLV、HLS、低延迟（lls）入口归到同一节点组。主机名里的字母编号具体对应哪家 CDN
/// 厂商无法从取流结果确认，因此只记录节点组，不猜厂商。
class DouyinCdnHostClassifier extends CdnHostClassifier {
  const DouyinCdnHostClassifier();

  static final RegExp _pullHost = RegExp(r'^pull-[a-z0-9\-]+\.(douyincdn|douyinliving)\.com$');

  @override
  bool accepts(String host) {
    final normalized = host.trim().toLowerCase();
    // `-admin` 主机只出现在 SDK 参数里；`lls`（低延迟）不在 App 播放入口范围。
    return _pullHost.hasMatch(normalized) &&
        !normalized.contains('-admin.') &&
        !normalized.startsWith('pull-lls-') &&
        !normalized.contains('-lls.');
  }

  @override
  String familyOf(String host) {
    final normalized = host.trim().toLowerCase();
    return normalized
        .replaceFirst(RegExp(r'^pull-(?:flv|hls|lls)-'), 'pull-')
        .replaceFirst(RegExp(r'-(?:hls|lls)\.'), '.');
  }
}

/// 一条 CDN 主机记录。只保存主机级信息，不含房间号、签名直链或请求头。
class CdnHostRecord {
  const CdnHostRecord({
    required this.host,
    required this.family,
    required this.protocols,
    required this.firstSeenAt,
    required this.lastSeenAt,
    this.builtin = false,
  });

  final String host;

  /// 节点组（同一组的 FLV / HLS 入口）。
  final String family;

  /// 观察到的协议：`flv` / `hls` / `other`。
  final Set<String> protocols;
  final DateTime firstSeenAt;
  final DateTime lastSeenAt;

  /// 随应用发布的初始清单（不参与淘汰、不落盘）。
  final bool builtin;

  CdnHostRecord copyWith({Set<String>? protocols, DateTime? lastSeenAt}) {
    return CdnHostRecord(
      host: host,
      family: family,
      protocols: protocols ?? this.protocols,
      firstSeenAt: firstSeenAt,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
      builtin: builtin,
    );
  }

  Map<String, Object> toJson() => <String, Object>{
        'p': protocols.toList()..sort(),
        'f': firstSeenAt.millisecondsSinceEpoch,
        'l': lastSeenAt.millisecondsSinceEpoch,
      };
}

/// CDN 池的持久化后端（独立于设置表，不进入 WebDAV 同步与配置导出）。
abstract class CdnPoolStore {
  String read();
  void write(String value);
}

/// 内存实现，测试与存储不可用时使用。
class MemoryCdnPoolStore implements CdnPoolStore {
  String value = '';
  int writes = 0;

  @override
  String read() => value;

  @override
  void write(String value) {
    writes++;
    this.value = value;
  }
}

/// 某个平台的 CDN 主机池：内置初始清单 + 本机从正常取流结果中学到的主机。
///
/// 学习是**被动**的：只解析已经拿到的播放地址，不发请求、不测速、不评分、
/// 不改变线路顺序。长期未再出现的动态记录会被淘汰。
class CdnHostPool {
  CdnHostPool({
    required this.platformId,
    required this.classifier,
    required CdnPoolStore store,
    Iterable<String> builtinHosts = const [],
    DateTime Function()? clock,
    this.retention = const Duration(days: 30),
    this.maxLearned = 300,
    this.touchInterval = const Duration(hours: 12),
  })  : _store = store,
        _clock = clock ?? DateTime.now {
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    for (final raw in builtinHosts) {
      final host = raw.trim().toLowerCase();
      if (!classifier.accepts(host)) continue;
      _builtin[host] = CdnHostRecord(
        host: host,
        family: classifier.familyOf(host),
        protocols: {_protocolOfHost(host)},
        firstSeenAt: epoch,
        lastSeenAt: epoch,
        builtin: true,
      );
    }
  }

  final String platformId;
  final CdnHostClassifier classifier;
  final Duration retention;
  final int maxLearned;

  /// 已知主机再次出现时，最近出现时间至少隔这么久才落盘，避免每次进房都写存储。
  final Duration touchInterval;

  final CdnPoolStore _store;
  final DateTime Function() _clock;
  final Map<String, CdnHostRecord> _builtin = {};
  final Map<String, CdnHostRecord> _learned = {};
  bool _loaded = false;

  /// 动态学到的记录（不含内置清单）。
  List<CdnHostRecord> get learnedRecords {
    _ensureLoaded();
    return List.unmodifiable(_learned.values);
  }

  /// 内置 + 动态记录，按主机去重（动态记录优先，带真实的出现时间）。
  List<CdnHostRecord> get records {
    _ensureLoaded();
    return List.unmodifiable(<String, CdnHostRecord>{..._builtin, ..._learned}.values);
  }

  /// 池中全部节点组。
  Set<String> get families => records.map((e) => e.family).toSet();

  bool containsHost(String host) {
    _ensureLoaded();
    final normalized = host.trim().toLowerCase();
    return _learned.containsKey(normalized) || _builtin.containsKey(normalized);
  }

  bool containsFamily(String family) => families.contains(family);

  String familyOf(String host) => classifier.familyOf(host);

  /// 从正常取流结果中被动学习。返回本次新增的主机。
  List<String> observe(Iterable<String> urls) {
    _ensureLoaded();
    final now = _clock();
    final added = <String>[];
    var dirty = false;
    for (final url in urls) {
      final uri = Uri.tryParse(url.trim());
      final host = uri?.host.toLowerCase() ?? '';
      if (host.isEmpty || !classifier.accepts(host)) continue;
      final protocol = _protocolOfPath(uri!.path);
      final existing = _learned[host];
      if (existing == null) {
        _learned[host] = CdnHostRecord(
          host: host,
          family: classifier.familyOf(host),
          protocols: {protocol},
          firstSeenAt: now,
          lastSeenAt: now,
        );
        if (!_builtin.containsKey(host)) added.add(host);
        dirty = true;
        continue;
      }
      final newProtocol = !existing.protocols.contains(protocol);
      final stale = now.difference(existing.lastSeenAt) >= touchInterval;
      if (newProtocol || stale) {
        _learned[host] = existing.copyWith(
          protocols: newProtocol ? {...existing.protocols, protocol} : null,
          lastSeenAt: now,
        );
        dirty = true;
      }
    }
    if (_prune(now)) dirty = true;
    if (dirty) _persist();
    return added;
  }

  /// 淘汰长期未出现的动态记录；超过上限时先丢最久未出现的。
  bool _prune(DateTime now) {
    final before = _learned.length;
    _learned.removeWhere((_, record) => now.difference(record.lastSeenAt) > retention);
    if (_learned.length > maxLearned) {
      final sorted = _learned.values.toList()..sort((a, b) => a.lastSeenAt.compareTo(b.lastSeenAt));
      for (final record in sorted.take(_learned.length - maxLearned)) {
        _learned.remove(record.host);
      }
    }
    return _learned.length != before;
  }

  void _ensureLoaded() {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = _store.read();
      if (raw.isEmpty) return;
      final decoded = json.decode(raw);
      if (decoded is! Map) return;
      final hosts = decoded['hosts'];
      if (hosts is! Map) return;
      hosts.forEach((key, value) {
        if (key is! String || value is! Map) return;
        final host = key.toLowerCase();
        if (!classifier.accepts(host)) return;
        final first = (value['f'] as num?)?.toInt();
        final last = (value['l'] as num?)?.toInt();
        final protocols = (value['p'] as List?)?.whereType<String>().toSet() ?? <String>{};
        if (first == null || last == null) return;
        _learned[host] = CdnHostRecord(
          host: host,
          family: classifier.familyOf(host),
          protocols: protocols.isEmpty ? {_protocolOfHost(host)} : protocols,
          firstSeenAt: DateTime.fromMillisecondsSinceEpoch(first),
          lastSeenAt: DateTime.fromMillisecondsSinceEpoch(last),
        );
      });
      if (_prune(_clock())) _persist();
    } catch (e) {
      // 池坏了只影响候选补充，不影响播放：丢弃并从内置清单重新开始。
      Log.logPrint(e);
    }
  }

  void _persist() {
    try {
      _store.write(json.encode(<String, Object>{
        'v': 1,
        'platform': platformId,
        'hosts': <String, Object>{
          for (final record in _learned.values) record.host: record.toJson(),
        },
      }));
    } catch (e) {
      Log.logPrint(e);
    }
  }

  static String _protocolOfPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.flv')) return 'flv';
    if (lower.endsWith('.m3u8')) return 'hls';
    return 'other';
  }

  static String _protocolOfHost(String host) {
    if (host.startsWith('pull-flv-')) return 'flv';
    if (host.startsWith('pull-hls-') || host.contains('-hls.')) return 'hls';
    return 'other';
  }
}
