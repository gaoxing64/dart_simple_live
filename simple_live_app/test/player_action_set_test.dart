import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/modules/live_room/player/player_action_views.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';

Set<PlayerActionId> _all(PlayerActionLayout l) => l.all.map((e) => e.id).toSet();

/// 平铺件（顶簇 + 底栏）——「沉进 ⋮ 之前有没有位置」问的是这个并集。
Set<PlayerActionId> _flat(PlayerActionLayout l) => {
      ...l.topBar.map((e) => e.id),
      ...l.bar.map((e) => e.id),
    };

void main() {
  group('跨宿主一致性', () {
    // 换台仅在全屏出现，窗口化与全屏其余动作全集保持一致。
    test('桌面窗口化与全屏的动作全集只差「换台」，其余相同', () {
      final w = _all(
        resolvePlayerActions(host: PlayerHost.windowed, availableWidth: 1200),
      );
      final f = _all(
        resolvePlayerActions(host: PlayerHost.fullscreen, availableWidth: 1200),
      );
      expect(f.difference(w), {PlayerActionId.pick});
      expect(w.difference(f), isEmpty, reason: '窗口化不该有全屏没有的动作');
    });

    test('结构项独立于动作清单，四个宿主默认都有返回', () {
      for (final host in PlayerHost.values) {
        final layout = resolvePlayerActions(host: host, availableWidth: 1200);
        for (final actions in [
          layout.all,
          layout.topBar,
          layout.bar,
          layout.overflow,
        ]) {
          for (final id in [
            PlayerActionId.title,
            PlayerActionId.back,
            PlayerActionId.more,
          ]) {
            expect(
              actions.map((a) => a.id),
              isNot(contains(id)),
              reason: '$host 把 $id 混进了动作清单',
            );
          }
        }
        expect(
          layout.topLeft.map((a) => a.id).toList(),
          host == PlayerHost.fullscreen ? [PlayerActionId.back, PlayerActionId.title] : [PlayerActionId.back],
          reason: '$host 的左上角',
        );
        // 默认永远画「更多」；用户把 more 从自定义布局里删掉才为 false。
        expect(layout.showMore, isTrue, reason: '$host');
      }
    });

    test('换台只在全屏与格子在场，窗口化／小窗没有这颗', () {
      expect(
        _all(
          resolvePlayerActions(host: PlayerHost.windowed, availableWidth: 4000),
        ),
        isNot(contains(PlayerActionId.pick)),
      );
      expect(
        _all(
          resolvePlayerActions(
            host: PlayerHost.smallWindow,
            availableWidth: 4000,
          ),
        ),
        isNot(contains(PlayerActionId.pick)),
      );
      for (final host in [PlayerHost.fullscreen, PlayerHost.tile]) {
        expect(
          _all(resolvePlayerActions(host: host, availableWidth: 4000)),
          contains(PlayerActionId.pick),
          reason: '$host 少了换台',
        );
      }
    });

    // 顶栏右上簇：窗口化为截图/录制/小窗，全屏额外包含换台，共有项顺序一致。
    test('右上那一簇：窗口化＝截图／录制／小窗，全屏再多一颗换台', () {
      expect(
        resolvePlayerActions(
          host: PlayerHost.windowed,
          availableWidth: 1200,
        ).topBar.map((e) => e.id).toList(),
        [
          PlayerActionId.screenshot,
          PlayerActionId.record,
          PlayerActionId.smallWindow,
        ],
      );
      expect(
        resolvePlayerActions(
          host: PlayerHost.fullscreen,
          availableWidth: 1200,
        ).topBar.map((e) => e.id).toList(),
        [
          PlayerActionId.screenshot,
          PlayerActionId.record,
          PlayerActionId.pick,
          PlayerActionId.smallWindow,
        ],
      );
    });

    test('紧凑宿主也有独立顶栏', () {
      for (final host in [PlayerHost.tile, PlayerHost.smallWindow]) {
        final layout = resolvePlayerActions(host: host, availableWidth: 240);
        expect(
          layout.topBar.single.id,
          host == PlayerHost.tile ? PlayerActionId.pick : PlayerActionId.smallWindow,
        );
      }
    });

    test('截图／画面尺寸／小窗在窗口化与全屏都必须在场', () {
      for (final host in [PlayerHost.windowed, PlayerHost.fullscreen]) {
        final ids = _all(
          resolvePlayerActions(host: host, availableWidth: 1200),
        );
        expect(
          ids,
          containsAll(<PlayerActionId>{
            PlayerActionId.screenshot,
            PlayerActionId.scale,
            PlayerActionId.smallWindow,
          }),
          reason: '$host 少动作',
        );
      }
    });

    test('窄窗口不会把动作吃掉，只会沉进 ⋮', () {
      final wide = resolvePlayerActions(
        host: PlayerHost.windowed,
        availableWidth: 1200,
      );
      final narrow = resolvePlayerActions(
        host: PlayerHost.windowed,
        availableWidth: 240,
      );
      expect(_all(narrow), _all(wide));
      expect(narrow.bar.length, lessThan(wide.bar.length));
    });

    test('优先保证音量，空间允许时保留换台', () {
      // 音量与全屏换台保持平铺，不随窄宽收纳进 ⋮。
      for (final host in PlayerHost.values) {
        for (final width in [0.0, 120.0, 240.0, 320.0, 400.0, 1200.0]) {
          final l = resolvePlayerActions(host: host, availableWidth: width);
          expect(
            _flat(l),
            contains(PlayerActionId.volume),
            reason: '$host 宽 $width 时音量被收进了 ⋮',
          );
          if (host == PlayerHost.fullscreen && width >= 120) {
            expect(
              _flat(l),
              contains(PlayerActionId.pick),
              reason: '$host 宽 $width 时换台被收进了 ⋮',
            );
            expect(
              l.overflow.map((e) => e.id),
              isNot(contains(PlayerActionId.pick)),
              reason: '$host 宽 $width 时 pick 落进了抽屉',
            );
          }
        }
      }
    });
  });

  group('格子', () {
    test('多开每路默认可播放与关闭', () {
      final layout = resolvePlayerActions(
        host: PlayerHost.tile,
        availableWidth: 240,
      );
      expect(layout.bar.first.id, PlayerActionId.playPause);
      expect(layout.topLeft.single.id, PlayerActionId.back);
      expect(
        PlayerActionId.values.map((a) => a.name),
        isNot(contains('closeTile')),
      );
    });
    test('格子永不给窗口级动作', () {
      final ids = _all(
        resolvePlayerActions(host: PlayerHost.tile, availableWidth: 240),
      );
      expect(ids.contains(PlayerActionId.smallWindow), isFalse);
      expect(ids.contains(PlayerActionId.fullscreenToggle), isTrue);
      // 返回键、标题与锁定属于容器结构，不建模为动作。
      expect(PlayerActionId.values.map((e) => e.name), isNot(contains('exit')));
      expect(PlayerActionId.values.map((e) => e.name), isNot(contains('lock')));
    });

    test('格子平铺 core 五件（含 ▾ 换台），低频动作全在 ⋮ 里', () {
      final l = resolvePlayerActions(
        host: PlayerHost.tile,
        availableWidth: 240,
      );
      expect(l.bar.map((e) => e.id).toSet(), {
        PlayerActionId.danmakuSettings,
        PlayerActionId.volume,
        PlayerActionId.playPause,
        PlayerActionId.scale,
      });
      expect(l.overflow.map((e) => e.id), contains(PlayerActionId.refresh));
      expect(l.overflow.map((e) => e.id), contains(PlayerActionId.quality));
      expect(
        l.overflow.map((e) => e.id),
        contains(PlayerActionId.fullscreenToggle),
      );
    });
  });

  group('小窗（PiP）', () {
    test('小窗态平铺恰好五件，其余进 ⋮', () {
      final l = resolvePlayerActions(
        host: PlayerHost.smallWindow,
        availableWidth: 360,
      );
      expect(l.bar.map((e) => e.id).toSet(), {
        PlayerActionId.fullscreenToggle,
        PlayerActionId.danmakuSettings,
        PlayerActionId.volume,
        PlayerActionId.scale,
      });
      expect(l.hasOverflow, isTrue);
      expect(l.overflow.map((e) => e.id), contains(PlayerActionId.screenshot));
    });
  });

  group('常驻兜底与收纳', () {
    test('宽屏默认只保留一个清晰度与线路入口，左侧保留播放与弹幕设置', () {
      final layout = resolvePlayerActions(
        host: PlayerHost.fullscreen,
        availableWidth: 1200,
      );
      expect(
        layout.bar.where((action) => action.rightSide).map((action) => action.id),
        containsAll([PlayerActionId.quality]),
      );
      expect(
        layout.bar.map((action) => action.id),
        isNot(contains(PlayerActionId.line)),
      );
      expect(
        layout.bar.where((action) => !action.rightSide).map((action) => action.id),
        containsAll([PlayerActionId.playPause, PlayerActionId.danmakuSettings]),
      );
    });

    test('标准宽度下保留主要控件', () {
      const core = {
        PlayerActionId.playPause,
        PlayerActionId.danmakuSettings,
        PlayerActionId.volume,
        PlayerActionId.fullscreenToggle,
        PlayerActionId.refresh,
      };
      for (final width in [200.0, 400.0, 1200.0, 4000.0]) {
        final ids = resolvePlayerActions(
          host: PlayerHost.windowed,
          availableWidth: width,
        ).bar.map((e) => e.id).toSet();
        expect(ids, containsAll(core), reason: '宽 $width 时常驻件被收进了 ⋮');
      }
    });

    // 播放/暂停位于条带最左，刷新紧随其后。
    test('播放/暂停在条带最左，刷新紧随其后', () {
      final bar = resolvePlayerActions(
        host: PlayerHost.windowed,
        availableWidth: 1200,
      ).bar;
      expect(bar.take(2).map((e) => e.id).toList(), [
        PlayerActionId.playPause,
        PlayerActionId.refresh,
      ]);
    });

    test('竖屏主播时清晰度/线路降到 ⋮ 而不是消失', () {
      final l = resolvePlayerActions(
        host: PlayerHost.windowed,
        availableWidth: 1200,
        isVertical: true,
      );
      expect(l.bar.map((e) => e.id), isNot(contains(PlayerActionId.quality)));
      expect(l.overflow.map((e) => e.id), contains(PlayerActionId.quality));
    });

    test('没有清晰度/线路数据时该动作不提供', () {
      final l = resolvePlayerActions(
        host: PlayerHost.windowed,
        availableWidth: 1200,
        hasQuality: false,
        hasLine: false,
      );
      // 两个 id 都得同时从 bar 和 overflow 里消失：只查一侧会放过「把 quality 留在
      // bar、只把 line 挪走」这类镜像 bug，所以取全集 _all 来断言。
      final ids = _all(l);
      expect(ids, isNot(contains(PlayerActionId.quality)));
      expect(ids, isNot(contains(PlayerActionId.danmakuToggle)));
      expect(ids, isNot(contains(PlayerActionId.line)));
    });

    // 宽度充足时，仅 menuOnly 动作收纳在 ⋮ 中。
    test('装得下时没有动作是被宽度挤进 ⋮ 的', () {
      final l = resolvePlayerActions(
        host: PlayerHost.windowed,
        availableWidth: 4000,
      );
      expect(l.overflow.map((e) => e.id).toSet(), {
        PlayerActionId.share,
        PlayerActionId.copyUrl,
        PlayerActionId.openApp,
        PlayerActionId.debugInfo,
        PlayerActionId.autoExit,
      });
      expect(l.hasOverflow, isTrue);
    });

    test('条带顺序与 _kAllActions 声明顺序一致（左簇在前、右簇在后）', () {
      final bar = resolvePlayerActions(
        host: PlayerHost.windowed,
        availableWidth: 1200,
      ).bar;
      // 真正要锁的性质是「最后一个左簇项的索引 < 第一个右簇项的索引」。
      // （旧断言 bar.last.id == right.last 只证明最右那颗属于右簇，整条簇被反接
      // 也照样通过，压根测不到标题说的「左簇在前、右簇在后」。）
      final lastLeftIndex = bar.lastIndexWhere((e) => !e.rightSide);
      final firstRightIndex = bar.indexWhere((e) => e.rightSide);
      expect(lastLeftIndex, greaterThanOrEqualTo(0), reason: '左簇为空，该断言失去意义');
      expect(firstRightIndex, greaterThanOrEqualTo(0), reason: '右簇为空，该断言失去意义');
      expect(lastLeftIndex, lessThan(firstRightIndex));
    });
  });

  group('窗口化 OSD「更多」', () {
    // 窗口化宿主的 `⋮` 把 `layout.all` 整份递给 `showActionMenu`（页级 AppBar 那颗
    // 「更多」已并入这里），抽屉真正列出的行由 `actionableMenuItems` 这一处判定。钉四条：
    // ① 内容＝全集（OSD 菜单是该场景唯一的完整入口，不受条带宽度与顶簇/底栏拆分的影响）；
    // ② 每个动作只一行——原页级菜单那颗「小窗播放」曾包着 `Visibility(Platform.isAndroid)`
    //    被隐藏、视频区条带另给一份，同源后两份都要来自同一个清单，必须只剩一行；
    // ③ 抽屉里没有死行（`volume` 是悬停锚定件、`closeTile` 要格子的 index，
    //    两者在 `invokePlayerAction` 里是 no-op）；
    // ④ 没有换台——它按宿主只在全屏／格子在场，窗口化这份清单里本来就没有这条。
    test('给足宽度时抽屉列出全集，且每个动作只一行', () {
      final l = resolvePlayerActions(
        host: PlayerHost.windowed,
        availableWidth: 4000,
      );
      final rows = actionableMenuItems(l.all);
      expect(rows.map((e) => e.id).toList(), [
        PlayerActionId.playPause,
        PlayerActionId.refresh,
        PlayerActionId.danmakuSettings,
        PlayerActionId.screenshot,
        PlayerActionId.record,
        PlayerActionId.quality,
        PlayerActionId.scale,
        PlayerActionId.smallWindow,
        PlayerActionId.fullscreenToggle,
        PlayerActionId.debugInfo,
        PlayerActionId.autoExit,
        PlayerActionId.share,
        PlayerActionId.copyUrl,
        PlayerActionId.openApp,
      ]);
      expect(
        rows.map((e) => e.id),
        isNot(contains(PlayerActionId.pick)),
        reason: '窗口化「更多」的清单里，换台只在全屏',
      );
      expect(
        rows.where((e) => e.id == PlayerActionId.smallWindow).length,
        1,
        reason: '桌面「小窗播放」只能有一个入口',
      );
      expect(
        rows.map((e) => e.id),
        isNot(contains(PlayerActionId.volume)),
        reason: '音量是悬停锚定件，进抽屉就是点了没反应的死行',
      );
      // 原页级菜单的措辞一字不改地保留：合流只换清单来源，不换文案。
      expect(rows.map((e) => e.title).toList(), [
        "播放/暂停",
        "刷新",
        "弹幕设置",
        "截图",
        "录制",
        "清晰度与线路",
        "画面尺寸",
        "小窗播放",
        "全屏",
        "播放信息",
        "定时关闭",
        "分享直播间",
        "复制链接",
        "APP 中打开",
      ]);
    });

    // 窗口化宿主的 `⋮` 恒列全集（`PlayerActionBar.menuItems = layout.all`），只要
    // showMore 为真就一定会画出来。自定义布局把全部动作都摆进槽位时 hidden 为空，
    // 若预算仍按「没有 ⋮」算，顶簇会超出可用宽 40px。
    test('窗口化 ⋮ 恒列全集：hidden 为空时预算仍给它留位', () {
      final base = resolvePlayerActions(
        host: PlayerHost.windowed,
        availableWidth: 1200,
      );
      final ids = [for (final a in base.all) a.id];
      final total = base.all.fold<double>(0, (sum, a) => sum + a.slotWidth);
      final custom = resolvePlayerActions(
        host: PlayerHost.windowed,
        availableWidth: total,
        customLayout: {
          PlayerLayoutSlot.topRight: [...ids, PlayerActionId.more],
        },
      );
      expect(
        custom.topBar.length,
        ids.length - 1,
        reason: '宽度恰好等于控件总和时，少的 40px 就是那颗恒在的 ⋮',
      );
      expect(
        custom.overflow.map((e) => e.id),
        contains(PlayerActionId.openApp),
        reason: '被挤出来的是尾件，且它必须留在可打开的 overflow 里',
      );
    });
  });

  // 容器判据：跨端统一按视口几何决定（横屏右侧面板、竖屏底部抽屉）。
  group('容器判据', () {
    test('横屏视口（W > H）一律使用右侧面板', () {
      for (final size in const [
        Size(1920, 1080),
        Size(1280, 720),
        Size(1024, 768),
        Size(851, 393),
        Size(667, 375),
        Size(480, 270),
      ]) {
        expect(
          usesRightPanelSurface(viewportSize: size),
          isTrue,
          reason: '$size 横屏应使用右侧面板',
        );
      }
    });

    test('竖屏与方形视口（W <= H）回退底部抽屉', () {
      for (final size in const [
        Size(390, 844),
        Size(360, 640),
        Size(600, 700),
        Size(600, 600),
        Size(270, 480),
      ]) {
        expect(
          usesRightPanelSurface(viewportSize: size),
          isFalse,
          reason: '$size 竖屏应回退底部抽屉',
        );
      }
    });
  });

  // 触屏格子的「静音这一路」：音量颗的点击在触屏上是「弹滑条」（没 hover），
  // 静音需要另一个入口，就收进 ⋮ 这一行。桌面不传 isTouch，清单必须一个字节都没变。
  group('触屏静音入口', () {
    test('muteTile 只在 tile + 触屏在场，且恒进 ⋮ 不平铺', () {
      final touch = resolvePlayerActions(
        host: PlayerHost.tile,
        availableWidth: 240,
        isTouch: true,
      );
      expect(
        touch.overflow.map((e) => e.id),
        contains(PlayerActionId.muteTile),
      );
      expect(
        touch.bar.map((e) => e.id),
        isNot(contains(PlayerActionId.muteTile)),
        reason: '胶囊只有 224px 可用，这颗只能待在 ⋮ 里',
      );
      // 抽屉里必须真画得出这一行（actionableMenuItems 别把它误滤掉）
      expect(
        actionableMenuItems(touch.overflow).map((e) => e.id),
        contains(PlayerActionId.muteTile),
      );
    });

    test('isTouch 默认 false：四宿主的产物与触屏适配前逐字相同', () {
      for (final host in PlayerHost.values) {
        final desktop = resolvePlayerActions(host: host, availableWidth: 400);
        final explicit = resolvePlayerActions(
          host: host,
          availableWidth: 400,
          isTouch: false,
        );
        expect(
          [
            ...desktop.topBar,
            ...desktop.bar,
            ...desktop.overflow,
          ].map((e) => e.id),
          [
            ...explicit.topBar,
            ...explicit.bar,
            ...explicit.overflow,
          ].map((e) => e.id),
        );
        expect(
          _all(desktop),
          isNot(contains(PlayerActionId.muteTile)),
          reason: '$host 在桌面上不该冒出这颗',
        );
      }
      // 非格子的触屏宿主也不给：只有 tile 的音量颗会因触屏改语义
      expect(
        _all(
          resolvePlayerActions(
            host: PlayerHost.windowed,
            availableWidth: 400,
            isTouch: true,
          ),
        ),
        isNot(contains(PlayerActionId.muteTile)),
      );
    });
  });

  test('动作标题与 id 一一对应，没有重复 id', () {
    final l = resolvePlayerActions(
      host: PlayerHost.windowed,
      availableWidth: 4000,
    );
    final ids = [...l.bar, ...l.overflow].map((e) => e.id).toList();
    expect(ids.toSet().length, ids.length);
    for (final a in [...l.bar, ...l.overflow]) {
      expect(a.title, isNotEmpty);
    }
  });
}
