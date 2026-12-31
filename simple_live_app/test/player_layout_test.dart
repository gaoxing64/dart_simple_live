// 播放器控制项布局（自定义 OSD）的规则回归。
//
// 三层各钉一段：
// * 默认布局必须与 resolver 产物逐位一致（设置页展示的就是此刻真正生效的那份）；
// * 自定义 resolver 的落位/去重/兜底（移除不等于丢功能，宽度不够仍会收进 ⋮）；
// * 一份通用布局 + 场景例外：投影、折叠、编解码迁移与控制器语义。
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/controller/app_settings_controller.dart';
import 'package:simple_live_app/modules/live_room/player/player_actions.dart';
import 'package:simple_live_app/modules/live_room/player/player_layout.dart';
import 'package:simple_live_app/services/local_storage_service.dart';

List<PlayerActionId> _ids(Iterable<PlayerAction> actions) => [
      for (final a in actions) a.id,
    ];

class _FakeStorage extends LocalStorageService {
  final Map<dynamic, dynamic> values = {};

  @override
  T getValue<T>(dynamic key, T defaultValue) => values.containsKey(key) ? values[key] as T : defaultValue;

  @override
  Future setValue<T>(dynamic key, T value) async {
    values[key] = value;
  }
}

class _FakeSettings extends AppSettingsController {
  @override
  // ignore: must_call_super
  Future<void> onInit() async {}
}

void main() {
  group('默认布局', () {
    test('四个宿主的默认槽位与 resolver 产物逐位一致', () {
      for (final host in kPlayerLayoutHostOrder) {
        final expected = resolvePlayerActions(
          host: host,
          availableWidth: double.infinity,
          isTouch: host == PlayerHost.tile,
        );
        final slots = playerLayoutDefaultFor(host);
        // 「更多」是结构项，不在 resolver 的动作清单里；默认布局把它补在宿主
        // 自己的右簇末尾（有顶栏在右上，没有在右下）。
        final topRight = [
          ..._ids(expected.topBar),
          PlayerActionId.more,
        ];
        final barRight = [
          ..._ids(expected.bar.where((a) => a.rightSide)),
        ];
        expect(
          slots[PlayerLayoutSlot.topLeft],
          _ids(expected.topLeft),
          reason: '$host 左上角',
        );
        expect(
          slots[PlayerLayoutSlot.topRight],
          topRight,
          reason: '$host 顶簇',
        );
        expect(
          slots[PlayerLayoutSlot.barLeft],
          _ids(expected.bar.where((a) => !a.rightSide)),
          reason: '$host 左簇',
        );
        expect(
          slots[PlayerLayoutSlot.barRight],
          barRight,
          reason: '$host 右簇',
        );
      }
    });

    // 编辑器的「可添加」与默认布局必须和运行时能力同口径：桌面格子没有
    // 「静音这一路」（触屏专属），iOS 没有系统小窗。两处各用一份默认值，
    // 就会出现「编辑器里能摆、条带上永远不画」的孤儿。
    test('能力参数贯穿可用项与默认布局', () {
      expect(
        playerLayoutAvailableFor(PlayerHost.tile, isTouch: false),
        isNot(contains(PlayerActionId.muteTile)),
      );
      expect(
        playerLayoutAvailableFor(PlayerHost.tile, isTouch: true),
        contains(PlayerActionId.muteTile),
      );
      final iosFullscreen = playerLayoutDefaultFor(
        PlayerHost.fullscreen,
        canSmallWindow: false,
      );
      expect(
        iosFullscreen[PlayerLayoutSlot.topRight],
        isNot(contains(PlayerActionId.smallWindow)),
      );
      expect(
        playerLayoutDefaultFor(PlayerHost.fullscreen)[PlayerLayoutSlot.topRight],
        contains(PlayerActionId.smallWindow),
      );
    });

    test('四个场景都有返回和四分区，全屏默认显示标题', () {
      expect(
        playerLayoutDefaultFor(PlayerHost.fullscreen)[PlayerLayoutSlot.topLeft],
        [PlayerActionId.back, PlayerActionId.title],
      );
      for (final host in [
        PlayerHost.windowed,
        PlayerHost.smallWindow,
        PlayerHost.tile,
      ]) {
        expect(
          playerLayoutDefaultFor(host)[PlayerLayoutSlot.topLeft],
          [PlayerActionId.back],
        );
      }
      expect(
        playerLayoutSlotsFor(PlayerHost.windowed),
        contains(PlayerLayoutSlot.topLeft),
      );
      expect(
        playerLayoutSlotsFor(PlayerHost.fullscreen),
        contains(PlayerLayoutSlot.topLeft),
      );
      for (final host in [PlayerHost.smallWindow, PlayerHost.tile]) {
        expect(
          playerLayoutSlotsFor(host),
          contains(PlayerLayoutSlot.topLeft),
        );
      }
    });

    test('标题/返回/更多按宿主出现在可添加项里', () {
      for (final host in [PlayerHost.windowed, PlayerHost.fullscreen]) {
        expect(
          playerLayoutAvailableFor(host),
          contains(PlayerActionId.title),
          reason: '$host 应能加标题',
        );
      }
      for (final host in [PlayerHost.smallWindow, PlayerHost.tile]) {
        expect(
          playerLayoutAvailableFor(host),
          isNot(contains(PlayerActionId.title)),
          reason: '$host 没有左上角',
        );
      }
      expect(
        playerLayoutAvailableFor(PlayerHost.fullscreen),
        contains(PlayerActionId.back),
      );
      for (final host in [
        PlayerHost.windowed,
        PlayerHost.smallWindow,
        PlayerHost.tile,
      ]) {
        expect(
          playerLayoutAvailableFor(host),
          contains(PlayerActionId.back),
        );
      }
      for (final host in PlayerHost.values) {
        expect(
          playerLayoutAvailableFor(host),
          contains(PlayerActionId.more),
          reason: '$host 都应该能移除/添加「更多」',
        );
      }
    });

    test('落点规则：返回/标题只进左上，更多只进宿主自己的右簇', () {
      expect(
        playerLayoutCanPlace(
          PlayerHost.fullscreen,
          PlayerLayoutSlot.topLeft,
          PlayerActionId.back,
        ),
        isTrue,
      );
      expect(
        playerLayoutCanPlace(
          PlayerHost.windowed,
          PlayerLayoutSlot.topLeft,
          PlayerActionId.back,
        ),
        isTrue,
      );
      expect(
        playerLayoutCanPlace(
          PlayerHost.fullscreen,
          PlayerLayoutSlot.topRight,
          PlayerActionId.back,
        ),
        isFalse,
      );
      expect(
        playerLayoutCanPlace(
          PlayerHost.tile,
          PlayerLayoutSlot.topRight,
          PlayerActionId.more,
        ),
        isTrue,
      );
      expect(
        playerLayoutCanPlace(
          PlayerHost.tile,
          PlayerLayoutSlot.barLeft,
          PlayerActionId.more,
        ),
        isFalse,
      );
      expect(
        playerLayoutCanPlace(
          PlayerHost.windowed,
          PlayerLayoutSlot.topRight,
          PlayerActionId.more,
        ),
        isTrue,
      );
      expect(
        playerLayoutCanPlace(
          PlayerHost.windowed,
          PlayerLayoutSlot.barRight,
          PlayerActionId.more,
        ),
        isFalse,
      );
      expect(
        playerLayoutCanPlace(
          PlayerHost.windowed,
          PlayerLayoutSlot.topRight,
          PlayerActionId.screenshot,
        ),
        isTrue,
      );
    });

    test('点击素材的推荐落点：返回/标题左上、更多右簇、顶栏件右上、右侧件右下、其余左下', () {
      expect(
        playerLayoutRecommendedSlot(
          PlayerHost.fullscreen,
          PlayerActionId.title,
        ),
        PlayerLayoutSlot.topLeft,
      );
      expect(
        playerLayoutRecommendedSlot(
          PlayerHost.fullscreen,
          PlayerActionId.back,
        ),
        PlayerLayoutSlot.topLeft,
      );
      expect(
        playerLayoutRecommendedSlot(
          PlayerHost.fullscreen,
          PlayerActionId.more,
        ),
        PlayerLayoutSlot.topRight,
      );
      expect(
        playerLayoutRecommendedSlot(
          PlayerHost.tile,
          PlayerActionId.more,
        ),
        PlayerLayoutSlot.topRight,
      );
      expect(
        playerLayoutRecommendedSlot(
          PlayerHost.windowed,
          PlayerActionId.screenshot,
        ),
        PlayerLayoutSlot.topRight,
      );
      expect(
        playerLayoutRecommendedSlot(
          PlayerHost.fullscreen,
          PlayerActionId.screenshot,
        ),
        PlayerLayoutSlot.topRight,
      );
      // 没有顶栏的宿主：原本去右上簇的窗口级动作改落右下。
      expect(
        playerLayoutRecommendedSlot(
          PlayerHost.smallWindow,
          PlayerActionId.screenshot,
        ),
        PlayerLayoutSlot.topRight,
      );
      expect(
        playerLayoutRecommendedSlot(
          PlayerHost.windowed,
          PlayerActionId.volume,
        ),
        PlayerLayoutSlot.barRight,
      );
      expect(
        playerLayoutRecommendedSlot(
          PlayerHost.windowed,
          PlayerActionId.refresh,
        ),
        PlayerLayoutSlot.barLeft,
      );
    });

    test('可添加的控制项按宿主过滤：关闭这一路/静音只在格子，小窗不在格子', () {
      expect(
        playerLayoutAvailableFor(PlayerHost.tile),
        containsAll([
          PlayerActionId.back,
          PlayerActionId.muteTile,
        ]),
      );
      expect(
        playerLayoutAvailableFor(PlayerHost.windowed),
        isNot(contains(PlayerActionId.muteTile)),
      );
      // `_available` 本来就不给窗口化／小窗换台：编辑器不能加一条画不出来的配置。
      expect(
        playerLayoutAvailableFor(PlayerHost.windowed),
        isNot(contains(PlayerActionId.pick)),
      );
      expect(
        playerLayoutAvailableFor(PlayerHost.tile),
        isNot(contains(PlayerActionId.smallWindow)),
      );
    });
  });

  group('自定义布局', () {
    test('按槽位原样落位，左/右簇由槽位而不是清单里的静态旗标决定', () {
      final layout = resolvePlayerActions(
        host: PlayerHost.fullscreen,
        availableWidth: 2000,
        customLayout: {
          PlayerLayoutSlot.topRight: [
            PlayerActionId.copyUrl,
            PlayerActionId.screenshot,
          ],
          PlayerLayoutSlot.barLeft: [
            PlayerActionId.fullscreenToggle,
            PlayerActionId.refresh,
          ],
          PlayerLayoutSlot.barRight: [PlayerActionId.volume],
        },
      );

      expect(_ids(layout.topBar), [
        PlayerActionId.copyUrl,
        PlayerActionId.screenshot,
      ]);
      expect(_ids(layout.bar), [
        PlayerActionId.fullscreenToggle,
        PlayerActionId.refresh,
        PlayerActionId.volume,
      ]);
      // refresh 原本在左簇，这里仍在左；volume 在右。
      expect(layout.bar[1].rightSide, isFalse);
      expect(layout.bar[2].rightSide, isTrue);
      // 顶簇的件必须带 placeInTopBar，否则 renderer 会把它们再排进底栏。
      expect(layout.topBar.every((a) => a.placeInTopBar), isTrue);
    });

    test('没进任何槽位的动作沉进 ⋮（有「更多」时仍可打开）', () {
      final layout = resolvePlayerActions(
        host: PlayerHost.fullscreen,
        availableWidth: 2000,
        customLayout: {
          PlayerLayoutSlot.topRight: [PlayerActionId.more],
          PlayerLayoutSlot.barLeft: [PlayerActionId.refresh],
          PlayerLayoutSlot.barRight: const [],
        },
      );

      expect(_ids(layout.bar), [PlayerActionId.refresh]);
      expect(layout.showMore, isTrue);
      // 「更多」本身不是可派发动作，不占顶簇/底栏的位置。
      expect(_ids(layout.topBar), isEmpty);
      expect(
        _ids(layout.overflow),
        containsAll([
          PlayerActionId.quality,
          PlayerActionId.scale,
          PlayerActionId.share,
        ]),
      );
      // OSD「更多」仍列全集，被移出条带的动作还能从这里直达。
      expect(
        _ids(layout.all),
        containsAll([
          PlayerActionId.quality,
          PlayerActionId.share,
        ]),
      );
    });

    test('把「更多」从布局里移除后 showMore 为 false，其余动作仍留在 overflow 数据里', () {
      final layout = resolvePlayerActions(
        host: PlayerHost.fullscreen,
        availableWidth: 2000,
        customLayout: {
          PlayerLayoutSlot.topRight: const [],
          PlayerLayoutSlot.barLeft: [PlayerActionId.refresh],
          PlayerLayoutSlot.barRight: const [],
        },
      );

      expect(layout.showMore, isFalse);
      expect(_ids(layout.topBar), isEmpty);
      expect(
        _ids(layout.overflow),
        contains(PlayerActionId.quality),
      );
    });

    test('重复配置只认第一处，运行时不可用的动作直接跳过', () {
      final layout = resolvePlayerActions(
        host: PlayerHost.windowed,
        availableWidth: 2000,
        customLayout: {
          // 顶栏里放一份，底栏里再放一份：只能出现一次。
          PlayerLayoutSlot.topRight: [PlayerActionId.refresh],
          PlayerLayoutSlot.barLeft: [
            PlayerActionId.refresh,
            // 换台不在窗口化，同样过滤。
            PlayerActionId.pick,
          ],
          PlayerLayoutSlot.barRight: const [],
        },
      );

      expect(_ids(layout.topBar), [PlayerActionId.refresh]);
      expect(layout.bar, isEmpty);
      expect(_ids(layout.overflow), isNot(contains(PlayerActionId.pick)));
    });

    test('标题/返回/更多是结构项：不占全集/收纳/宽度预算', () {
      final layout = resolvePlayerActions(
        host: PlayerHost.fullscreen,
        availableWidth: 2000,
        customLayout: {
          PlayerLayoutSlot.topLeft: [
            PlayerActionId.back,
            PlayerActionId.title,
          ],
          PlayerLayoutSlot.topRight: [PlayerActionId.more],
          PlayerLayoutSlot.barLeft: [PlayerActionId.refresh],
          PlayerLayoutSlot.barRight: const [],
        },
      );

      expect(_ids(layout.topLeft), [
        PlayerActionId.back,
        PlayerActionId.title,
      ]);
      expect(layout.showMore, isTrue);
      for (final actions in [
        layout.all,
        layout.overflow,
        layout.topBar,
        layout.bar,
      ]) {
        expect(_ids(actions), isNot(contains(PlayerActionId.title)));
        expect(_ids(actions), isNot(contains(PlayerActionId.back)));
        expect(_ids(actions), isNot(contains(PlayerActionId.more)));
      }
      expect(_ids(layout.bar), [PlayerActionId.refresh]);
    });

    test('左上角顺序按用户配置：返回在标题后面也照画', () {
      final layout = resolvePlayerActions(
        host: PlayerHost.fullscreen,
        availableWidth: 2000,
        customLayout: {
          PlayerLayoutSlot.topLeft: [
            PlayerActionId.title,
            PlayerActionId.back,
          ],
          PlayerLayoutSlot.topRight: [PlayerActionId.more],
          PlayerLayoutSlot.barLeft: const [],
          PlayerLayoutSlot.barRight: const [],
        },
      );

      expect(_ids(layout.topLeft), [
        PlayerActionId.title,
        PlayerActionId.back,
      ]);
    });

    test('窗口化也支持返回，但只接受左上角', () {
      final windowed = resolvePlayerActions(
        host: PlayerHost.windowed,
        availableWidth: 2000,
        customLayout: {
          PlayerLayoutSlot.topLeft: [PlayerActionId.back],
          PlayerLayoutSlot.topRight: [PlayerActionId.more],
          PlayerLayoutSlot.barLeft: const [],
          PlayerLayoutSlot.barRight: const [],
        },
      );
      expect(_ids(windowed.topLeft), [PlayerActionId.back]);

      final misplaced = resolvePlayerActions(
        host: PlayerHost.fullscreen,
        availableWidth: 2000,
        customLayout: {
          PlayerLayoutSlot.topLeft: const [],
          PlayerLayoutSlot.topRight: [
            PlayerActionId.more,
            PlayerActionId.back,
          ],
          PlayerLayoutSlot.barLeft: const [],
          PlayerLayoutSlot.barRight: const [],
        },
      );
      expect(misplaced.topLeft, isEmpty);
      expect(_ids(misplaced.topBar), isNot(contains(PlayerActionId.back)));
      expect(_ids(misplaced.all), isNot(contains(PlayerActionId.back)));
    });

    test('标题错位：放到其它槽位、或没有顶栏的宿主，都直接丢弃', () {
      final misplaced = resolvePlayerActions(
        host: PlayerHost.windowed,
        availableWidth: 2000,
        customLayout: {
          PlayerLayoutSlot.topRight: const [],
          PlayerLayoutSlot.barLeft: [PlayerActionId.title, PlayerActionId.refresh],
          PlayerLayoutSlot.barRight: const [],
        },
      );
      expect(misplaced.topLeft, isEmpty);
      expect(_ids(misplaced.bar), [PlayerActionId.refresh]);
      expect(_ids(misplaced.all), isNot(contains(PlayerActionId.title)));

      final pip = resolvePlayerActions(
        host: PlayerHost.smallWindow,
        availableWidth: 2000,
        customLayout: {
          PlayerLayoutSlot.topLeft: [PlayerActionId.title],
          PlayerLayoutSlot.barLeft: const [],
          PlayerLayoutSlot.barRight: const [],
        },
      );
      expect(pip.topLeft, isEmpty);
      // 标题不是可派发动作，也不会被并进底栏或 ⋮。
      expect(_ids(pip.bar), isNot(contains(PlayerActionId.title)));
      expect(_ids(pip.overflow), isNot(contains(PlayerActionId.title)));
    });

    test('自定义布局的左上角可以加标题（窗口化默认没有，加了才出现）', () {
      final without = resolvePlayerActions(
        host: PlayerHost.windowed,
        availableWidth: 2000,
        customLayout: {
          PlayerLayoutSlot.topLeft: const [],
          PlayerLayoutSlot.topRight: [PlayerActionId.screenshot],
          PlayerLayoutSlot.barLeft: [PlayerActionId.refresh],
          PlayerLayoutSlot.barRight: const [],
        },
      );
      expect(without.topLeft, isEmpty);

      final withTitle = resolvePlayerActions(
        host: PlayerHost.windowed,
        availableWidth: 2000,
        customLayout: {
          PlayerLayoutSlot.topLeft: [PlayerActionId.title],
          PlayerLayoutSlot.topRight: const [],
          PlayerLayoutSlot.barLeft: [PlayerActionId.refresh],
          PlayerLayoutSlot.barRight: const [],
        },
      );
      expect(_ids(withTitle.topLeft), [PlayerActionId.title]);
    });

    test('默认 resolver 的任何宽度下结构项都不进动作清单', () {
      for (final host in PlayerHost.values) {
        for (final width in [0.0, 240.0, 1200.0]) {
          final layout = resolvePlayerActions(
            host: host,
            availableWidth: width,
          );
          for (final actions in [
            layout.topBar,
            layout.bar,
            layout.all,
            layout.overflow,
          ]) {
            for (final id in [
              PlayerActionId.title,
              PlayerActionId.back,
              PlayerActionId.more,
            ]) {
              expect(
                _ids(actions),
                isNot(contains(id)),
                reason: '$host 宽 $width 时 $id 混进了动作清单',
              );
            }
          }
          expect(
            layout.topLeft.map((a) => a.id).toList(),
            host == PlayerHost.fullscreen ? [PlayerActionId.back, PlayerActionId.title] : [PlayerActionId.back],
            reason: '$host 宽 $width 的左上角',
          );
          // 默认布局恒有「更多」；收纳/画不画由渲染层的按钮自己判。
          expect(layout.showMore, isTrue, reason: '$host 宽 $width');
        }
      }
    });

    test('小窗按四区布局保留顶栏', () {
      final layout = resolvePlayerActions(
        host: PlayerHost.smallWindow,
        availableWidth: 2000,
        customLayout: {
          PlayerLayoutSlot.topRight: [
            PlayerActionId.screenshot,
            PlayerActionId.smallWindow,
          ],
          PlayerLayoutSlot.barLeft: [PlayerActionId.refresh],
          PlayerLayoutSlot.barRight: const [],
        },
      );

      expect(_ids(layout.topBar), [PlayerActionId.screenshot, PlayerActionId.smallWindow]);
      expect(_ids(layout.bar), [PlayerActionId.refresh]);
      expect(layout.bar.every((a) => !a.placeInTopBar), isTrue);
    });

    test('宽度装不下时从右往左沉进 ⋮，不会 RenderFlex 溢出', () {
      final layout = resolvePlayerActions(
        host: PlayerHost.fullscreen,
        availableWidth: 100,
        customLayout: {
          PlayerLayoutSlot.topRight: [PlayerActionId.more],
          PlayerLayoutSlot.barLeft: [
            PlayerActionId.refresh,
            PlayerActionId.screenshot,
            PlayerActionId.danmakuSettings,
          ],
          PlayerLayoutSlot.barRight: const [],
        },
      );

      expect(layout.showMore, isTrue);
      expect(_ids(layout.bar), [
        PlayerActionId.refresh,
        PlayerActionId.danmakuSettings,
      ]);
      expect(
        _ids(layout.overflow),
        contains(PlayerActionId.screenshot),
      );
    });

    test('移动端竖屏也有顶栏，清晰度收进更多', () {
      final layout = resolvePlayerActions(
        host: PlayerHost.windowed,
        availableWidth: 400,
        isVertical: true,
      );

      expect(layout.showMore, isTrue);
      expect(
        _ids(layout.topBar),
        containsAll([
          PlayerActionId.screenshot,
          PlayerActionId.smallWindow,
        ]),
      );
      // 竖屏的清晰度/线路仍在 ⋮ 里，没有消失。
      expect(
        _ids(layout.overflow),
        contains(PlayerActionId.quality),
      );
    });

    test('没有系统小窗的那一端不摆小窗按钮', () {
      final layout = resolvePlayerActions(
        host: PlayerHost.fullscreen,
        availableWidth: 2000,
        canSmallWindow: false,
      );

      expect(_ids(layout.all), isNot(contains(PlayerActionId.smallWindow)));
      expect(_ids(layout.overflow), isNot(contains(PlayerActionId.smallWindow)));
      expect(_ids(layout.topBar), isNot(contains(PlayerActionId.smallWindow)));
    });
  });

  group('通用布局与场景例外', () {
    test('投影把 more 落到目标自己的右簇，⋮ 不消失', () {
      final forTile = projectPlayerLayoutFor(
        PlayerHost.tile,
        playerLayoutDefaultFor(PlayerHost.windowed),
      );
      expect(forTile[PlayerLayoutSlot.topRight], contains(PlayerActionId.more));
      final tileLayout = resolvePlayerActions(
        host: PlayerHost.tile,
        availableWidth: 224,
        customLayout: forTile,
      );
      expect(tileLayout.showMore, isTrue);

      final forWindowed = projectPlayerLayoutFor(
        PlayerHost.windowed,
        playerLayoutDefaultFor(PlayerHost.tile),
      );
      expect(forWindowed[PlayerLayoutSlot.topRight], contains(PlayerActionId.more));
      expect(forWindowed[PlayerLayoutSlot.barRight], isNot(contains(PlayerActionId.more)));
      final windowedLayout = resolvePlayerActions(
        host: PlayerHost.windowed,
        availableWidth: 900,
        customLayout: forWindowed,
      );
      expect(windowedLayout.showMore, isTrue);
      // 格子专属的动作在窗口化里没有落点，投影后直接丢掉。
      expect(
        windowedLayout.bar.map((e) => e.id),
        isNot(contains(PlayerActionId.pick)),
      );
    });

    test('状态编解码：通用布局 + 场景例外往返', () {
      final state = PlayerLayoutState(
        base: {
          PlayerLayoutSlot.barLeft: [PlayerActionId.refresh],
        },
        exceptions: {
          PlayerHost.tile: {
            PlayerLayoutSlot.topRight: [PlayerActionId.more],
          },
        },
      );
      final back = decodePlayerLayoutState(encodePlayerLayoutState(state));
      expect(back.base![PlayerLayoutSlot.barLeft], [PlayerActionId.refresh]);
      expect(back.exceptions[PlayerHost.tile]![PlayerLayoutSlot.topRight], [
        PlayerActionId.more,
      ]);
      expect(back.isEmpty, isFalse);
    });

    test('旧版关闭、更多和全屏隐藏返回迁移，二次读取不再补回已移除按钮', () {
      final state = decodePlayerLayoutState(
          '{"base":{"barLeft":["refresh"]},"exceptions":{"tile":{"barRight":["closeTile","more","volume"]},"fullscreen":{"topLeft":["title"]}}}');
      expect(state.base![PlayerLayoutSlot.topLeft], [PlayerActionId.back]);
      final tile = state.exceptions[PlayerHost.tile]!;
      expect(tile[PlayerLayoutSlot.topLeft], [PlayerActionId.back]);
      expect(tile[PlayerLayoutSlot.topRight], [PlayerActionId.more]);
      expect(tile[PlayerLayoutSlot.barRight], [PlayerActionId.volume]);
      expect(state.exceptions[PlayerHost.fullscreen]![PlayerLayoutSlot.topLeft], [PlayerActionId.title]);
      tile[PlayerLayoutSlot.topLeft]!.clear();
      expect(
          decodePlayerLayoutState(encodePlayerLayoutState(state))
              .exceptions[PlayerHost.tile]![PlayerLayoutSlot.topLeft],
          isEmpty);
    });
    test('旧格式（顶层宿主表）迁移成场景例外', () {
      final back = decodePlayerLayoutState(
        encodePlayerLayout({
          PlayerHost.smallWindow: {
            PlayerLayoutSlot.barLeft: [PlayerActionId.refresh],
          },
        }),
      );
      expect(back.base, isNull);
      expect(back.exceptions.containsKey(PlayerHost.smallWindow), isTrue);
      expect(
        back.exceptions[PlayerHost.smallWindow]![PlayerLayoutSlot.barLeft],
        [PlayerActionId.refresh],
      );
    });

    test('旧格式（layouts + follows）折叠后效果一致', () {
      final back = decodePlayerLayoutState(
        '{"layouts":{"windowed":{"barLeft":["copyUrl"]}},'
        '"follows":{"fullscreen":"windowed","smallWindow":"fullscreen"}}',
      );
      expect(back.base, isNotNull);
      // 跟随链末端是窗口化的自定义布局，折叠后这些场景都该看到 copyUrl。
      for (final host in [
        PlayerHost.windowed,
        PlayerHost.fullscreen,
        PlayerHost.smallWindow,
      ]) {
        expect(
          effectivePlayerLayout(host, back)[PlayerLayoutSlot.barLeft],
          contains(PlayerActionId.copyUrl),
        );
      }
      // 没配过也没跟随的格子保留它原来的默认布局，作为例外存下来。
      expect(back.exceptions.containsKey(PlayerHost.tile), isTrue);
    });

    test('坏数据一律回落默认，不让设置页/播放器打不开', () {
      expect(decodePlayerLayoutState('not-json').isEmpty, isTrue);
      expect(
        decodePlayerLayoutState(
          '{"exceptions":{"windowed":{"bogus":["refresh"]}}}',
        ).isEmpty,
        isTrue,
      );
      expect(
        decodePlayerLayoutState(
          '{"layouts":{},"follows":{"windowed":"windowed","tile":"nope"}}',
        ).isEmpty,
        isTrue,
      );
    });

    test('foldLayoutIntoBase：无顶栏宿主删掉的动作从通用布局全局移除', () {
      final base = playerLayoutDefaultFor(PlayerHost.windowed);
      final projected = projectPlayerLayoutFor(PlayerHost.tile, base);
      final edited = {
        for (final entry in projected.entries)
          entry.key: [
            for (final id in entry.value)
              if (id != PlayerActionId.screenshot) id,
          ],
      };
      final folded = foldLayoutIntoBase(PlayerHost.tile, edited, base);
      expect(
        folded.values.expand((e) => e),
        isNot(contains(PlayerActionId.screenshot)),
      );
      // 原本在右上的项仍在通用布局的 topRight，没被拆下来。
      expect(folded[PlayerLayoutSlot.topRight], isNotEmpty);
    });
  });

  group('覆盖表编解码', () {
    test('v2 布局把独立弹幕开关和线路折叠到合并入口，并保留已有入口的位置', () {
      const raw = '{"version":2,"base":{"barLeft":["refresh","danmakuToggle"],'
          '"barRight":["quality","line"]},"exceptions":{'
          '"tile":{"barLeft":["danmakuSettings","danmakuToggle"],"barRight":["line","volume"]},'
          '"fullscreen":{"barRight":["quality","line","danmakuToggle","danmakuSettings"]}}}';
      final state = decodePlayerLayoutState(raw);
      expect(state.base![PlayerLayoutSlot.barLeft], [PlayerActionId.refresh, PlayerActionId.danmakuSettings]);
      expect(state.base![PlayerLayoutSlot.barRight], [PlayerActionId.quality]);
      expect(state.exceptions[PlayerHost.tile]![PlayerLayoutSlot.barLeft], [PlayerActionId.danmakuSettings]);
      expect(state.exceptions[PlayerHost.tile]![PlayerLayoutSlot.barRight],
          [PlayerActionId.quality, PlayerActionId.volume]);
      expect(
        state.exceptions[PlayerHost.fullscreen]![PlayerLayoutSlot.barRight],
        [PlayerActionId.quality, PlayerActionId.danmakuSettings],
      );
      expect(encodePlayerLayoutState(state), contains('"version":3'));
    });

    test('只写改过的宿主，读回逐项一致', () {
      final overrides = {
        PlayerHost.windowed: {
          PlayerLayoutSlot.topRight: [PlayerActionId.screenshot],
          PlayerLayoutSlot.barLeft: [
            PlayerActionId.refresh,
            PlayerActionId.danmakuSettings,
          ],
        },
      };
      final raw = encodePlayerLayout(overrides);
      final back = decodePlayerLayout(raw);

      expect(back.keys, overrides.keys);
      expect(
        back[PlayerHost.windowed]![PlayerLayoutSlot.topRight],
        overrides[PlayerHost.windowed]![PlayerLayoutSlot.topRight],
      );
      expect(
        back[PlayerHost.windowed]![PlayerLayoutSlot.barLeft],
        overrides[PlayerHost.windowed]![PlayerLayoutSlot.barLeft],
      );
      expect(encodePlayerLayout({}), isEmpty);
    });

    test('结构项随槽位往返；错位的结构项与非左上普通项读回时丢掉', () {
      final raw = encodePlayerLayout({
        PlayerHost.fullscreen: {
          PlayerLayoutSlot.topLeft: [
            PlayerActionId.back,
            PlayerActionId.title,
          ],
          PlayerLayoutSlot.topRight: [
            PlayerActionId.screenshot,
            PlayerActionId.more,
          ],
        },
      });
      final back = decodePlayerLayout(raw);
      expect(
        back[PlayerHost.fullscreen]![PlayerLayoutSlot.topLeft],
        [PlayerActionId.back, PlayerActionId.title],
      );
      expect(
        back[PlayerHost.fullscreen]![PlayerLayoutSlot.topRight],
        [PlayerActionId.screenshot, PlayerActionId.more],
      );

      final bad = decodePlayerLayout(
        '{"fullscreen":{"topLeft":["screenshot","title"],'
        '"topRight":["back"],'
        '"barLeft":["title","refresh"],'
        '"barRight":["more"]}}',
      );
      // 左上角只认返回/标题；返回不在左上、更多不在右上、标题不在左侧栏，
      // 错位项全部丢掉。
      expect(
        bad[PlayerHost.fullscreen]![PlayerLayoutSlot.topLeft],
        [PlayerActionId.title],
      );
      expect(
        bad[PlayerHost.fullscreen]![PlayerLayoutSlot.topRight],
        isEmpty,
      );
      expect(
        bad[PlayerHost.fullscreen]![PlayerLayoutSlot.barLeft],
        [PlayerActionId.refresh],
      );
      expect(
        bad[PlayerHost.fullscreen]![PlayerLayoutSlot.barRight],
        isEmpty,
      );
    });

    test('坏数据一律跳过并回落默认，不让设置页/播放器打不开', () {
      expect(decodePlayerLayout("not-json"), isEmpty);

      final back = decodePlayerLayout(
        '{"windowed":{"topRight":["screenshot","noSuchAction","screenshot"],'
        '"nope":["refresh"]},"nope":{"barLeft":["refresh"]}}',
      );
      // 未知动作与重复项被丢掉，未知槽位/宿主整段跳过。
      expect(
        back[PlayerHost.windowed]![PlayerLayoutSlot.topRight],
        [PlayerActionId.screenshot],
      );
      expect(back.containsKey(PlayerHost.windowed), isTrue);
      expect(back.length, 1);
    });

    // 槽位名全部未知时 `effective` 为空。若仍把宿主存成 `{}`，渲染层会把它当成
    // 「用户接管了布局且把所有控制项都删了」（非空覆盖＝用户接管），整个 OSD 消失。
    // 这种条目必须整段跳过、回落默认；真正的「全部移除」由编辑器写出，恒带槽位键。
    test('槽位名全部未知的宿主条目被跳过，不会变成空覆盖', () {
      expect(
        decodePlayerLayout('{"windowed":{"bogus":["refresh"]}}'),
        isEmpty,
      );
      // 对照：合法的「全部移除」带着槽位键，必须保留。
      final removed = decodePlayerLayout(
        '{"windowed":{"topLeft":[],"topRight":[],"barLeft":[],"barRight":[]}}',
      );
      expect(removed[PlayerHost.windowed], isNotNull);
      expect(removed[PlayerHost.windowed]!.values.expand((e) => e), isEmpty);
    });
  });

  group('控制器语义', () {
    late _FakeStorage storage;
    late _FakeSettings settings;

    setUp(() {
      Get.testMode = true;
      storage = _FakeStorage();
      Get.put<LocalStorageService>(storage);
      settings = _FakeSettings();
      Get.put<AppSettingsController>(settings);
    });
    tearDown(Get.reset);

    test('改一簇：其余槽位沿用默认，并且落盘', () {
      settings.setPlayerLayoutSlot(
        PlayerHost.windowed,
        PlayerLayoutSlot.topRight,
        [PlayerActionId.copyUrl],
      );

      expect(settings.playerLayoutOverrideFor(PlayerHost.windowed), isNotNull);
      expect(
        settings.playerLayoutSlot(
          PlayerHost.windowed,
          PlayerLayoutSlot.topRight,
        ),
        [PlayerActionId.copyUrl],
      );
      // 没动过的槽位必须还是默认值，而不是被清空。
      expect(
        settings.playerLayoutSlot(
          PlayerHost.windowed,
          PlayerLayoutSlot.barLeft,
        ),
        playerLayoutDefaultFor(PlayerHost.windowed)[PlayerLayoutSlot.barLeft],
      );
      expect(
        storage.values[LocalStorageService.kPlayerLayout],
        isNotEmpty,
      );
    });

    test('同一宿主内加进另一槽位＝移动，不会两处重复', () {
      settings.setPlayerLayoutSlot(
        PlayerHost.windowed,
        PlayerLayoutSlot.barLeft,
        [PlayerActionId.danmakuSettings],
      );
      settings.setPlayerLayoutSlot(
        PlayerHost.windowed,
        PlayerLayoutSlot.barRight,
        [PlayerActionId.danmakuSettings],
      );

      expect(
        settings.playerLayoutSlot(
          PlayerHost.windowed,
          PlayerLayoutSlot.barRight,
        ),
        [PlayerActionId.danmakuSettings],
      );
      expect(
        settings.playerLayoutSlot(
          PlayerHost.windowed,
          PlayerLayoutSlot.barLeft,
        ),
        isNot(contains(PlayerActionId.danmakuSettings)),
      );
    });

    test('setPlayerLayout 归一化：去重、丢弃不可用项、结构项按落点校验', () {
      settings.setPlayerLayout(PlayerHost.windowed, {
        PlayerLayoutSlot.topLeft: [
          PlayerActionId.title,
          PlayerActionId.screenshot,
          PlayerActionId.back,
        ],
        PlayerLayoutSlot.topRight: [
          PlayerActionId.screenshot,
          PlayerActionId.screenshot,
          PlayerActionId.more,
          // 窗口化没有换台，配置里残留也要过滤掉。
          PlayerActionId.pick,
        ],
        PlayerLayoutSlot.barLeft: [
          PlayerActionId.title,
          // 「更多」只认右上，不放左下。
          PlayerActionId.more,
        ],
        PlayerLayoutSlot.barRight: const [],
      });

      expect(
        settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.topLeft),
        [PlayerActionId.title, PlayerActionId.back],
      );
      expect(
        settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.topRight),
        [PlayerActionId.screenshot, PlayerActionId.more],
      );
      expect(
        settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft),
        isEmpty,
      );
      // 空槽位也是用户确认过的布局，不能被当成「没配」退回默认。
      expect(
        settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barRight),
        isEmpty,
      );
      expect(
        settings.playerLayoutOverrideFor(PlayerHost.windowed)!.keys,
        containsAll(playerLayoutSlotsFor(PlayerHost.windowed)),
      );
    });

    test('setPlayerLayout 允许把左上角清空，也允许只留返回', () {
      settings.setPlayerLayout(PlayerHost.fullscreen, {
        PlayerLayoutSlot.topLeft: [PlayerActionId.back],
        PlayerLayoutSlot.topRight: [PlayerActionId.more],
        PlayerLayoutSlot.barLeft: const [],
        PlayerLayoutSlot.barRight: const [],
      });

      expect(
        settings.playerLayoutSlot(PlayerHost.fullscreen, PlayerLayoutSlot.topLeft),
        [PlayerActionId.back],
      );
      expect(
        settings.playerLayoutSlot(PlayerHost.fullscreen, PlayerLayoutSlot.topRight),
        [PlayerActionId.more],
      );

      settings.setPlayerLayout(PlayerHost.fullscreen, {
        for (final slot in playerLayoutSlotsFor(PlayerHost.fullscreen)) slot: const <PlayerActionId>[],
      });
      expect(
        settings.playerLayoutSlot(PlayerHost.fullscreen, PlayerLayoutSlot.topLeft),
        isEmpty,
      );
      expect(
        settings.playerLayoutSlot(PlayerHost.fullscreen, PlayerLayoutSlot.topRight),
        isEmpty,
      );
    });

    test('通用态编辑写进 base，四个场景同时生效', () {
      settings.setPlayerLayout(PlayerHost.windowed, {
        PlayerLayoutSlot.barLeft: [PlayerActionId.copyUrl],
      });

      expect(settings.playerLayoutBase.value, isNotNull);
      expect(settings.playerLayoutScenes.value, isEmpty);
      for (final host in kPlayerLayoutHostOrder) {
        expect(
          settings.playerLayoutSlot(host, PlayerLayoutSlot.barLeft),
          [PlayerActionId.copyUrl],
          reason: '$host 应共享同一份通用布局',
        );
      }
    });

    test('单簇恢复默认只回滚这一簇，整个宿主恢复默认删掉覆盖项', () {
      settings.setPlayerLayoutSlot(
        PlayerHost.windowed,
        PlayerLayoutSlot.topRight,
        [PlayerActionId.copyUrl],
      );
      settings.setPlayerLayoutSlot(
        PlayerHost.windowed,
        PlayerLayoutSlot.barRight,
        [PlayerActionId.volume],
      );

      settings.resetPlayerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.topRight);
      expect(
        settings.playerLayoutSlot(
          PlayerHost.windowed,
          PlayerLayoutSlot.topRight,
        ),
        playerLayoutDefaultFor(PlayerHost.windowed)[PlayerLayoutSlot.topRight],
      );
      expect(
        settings.playerLayoutSlot(
          PlayerHost.windowed,
          PlayerLayoutSlot.barRight,
        ),
        [PlayerActionId.volume],
      );

      settings.resetPlayerLayout(PlayerHost.windowed);
      expect(settings.playerLayoutOverrideFor(PlayerHost.windowed), isNull);
    });

    test('全部恢复默认清空覆盖表，未改过的宿主始终读默认', () {
      expect(
        settings.playerLayoutSlot(PlayerHost.tile, PlayerLayoutSlot.barLeft),
        playerLayoutDefaultFor(PlayerHost.tile)[PlayerLayoutSlot.barLeft],
      );

      settings.setPlayerLayoutSlot(
        PlayerHost.tile,
        PlayerLayoutSlot.barLeft,
        [PlayerActionId.refresh],
      );
      settings.setPlayerLayoutSlot(
        PlayerHost.fullscreen,
        PlayerLayoutSlot.barLeft,
        [PlayerActionId.refresh],
      );
      settings.resetAllPlayerLayouts();

      expect(settings.playerLayoutBase.value, isNull);
      expect(settings.playerLayoutScenes.value, isEmpty);
      expect(settings.hasCustomPlayerLayout, isFalse);
    });

    test('单独设置：fork 后改动只影响这个场景', () {
      settings.setPlayerLayout(PlayerHost.windowed, {
        PlayerLayoutSlot.barLeft: [PlayerActionId.copyUrl],
      });
      expect(
        settings.setPlayerLayoutScope(PlayerHost.fullscreen, scoped: true),
        isTrue,
      );
      expect(settings.playerLayoutIsScoped(PlayerHost.fullscreen), isTrue);

      settings.setPlayerLayoutSlot(
        PlayerHost.fullscreen,
        PlayerLayoutSlot.barLeft,
        [PlayerActionId.refresh],
      );
      expect(
        settings.playerLayoutSlot(PlayerHost.fullscreen, PlayerLayoutSlot.barLeft),
        [PlayerActionId.refresh],
      );
      expect(
        settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft),
        [PlayerActionId.copyUrl],
      );
      expect(
        settings.playerLayoutSlot(PlayerHost.tile, PlayerLayoutSlot.barLeft),
        [PlayerActionId.copyUrl],
      );
    });

    test('恢复通用：丢掉场景例外，重新共享通用布局', () {
      settings.setPlayerLayout(PlayerHost.windowed, {
        PlayerLayoutSlot.barLeft: [PlayerActionId.copyUrl],
      });
      settings.setPlayerLayoutScope(PlayerHost.smallWindow, scoped: true);
      settings.setPlayerLayoutSlot(
        PlayerHost.smallWindow,
        PlayerLayoutSlot.barLeft,
        [PlayerActionId.refresh],
      );
      expect(
        settings.setPlayerLayoutScope(PlayerHost.smallWindow, scoped: false),
        isTrue,
      );
      expect(settings.playerLayoutIsScoped(PlayerHost.smallWindow), isFalse);
      expect(
        settings.playerLayoutSlot(PlayerHost.smallWindow, PlayerLayoutSlot.barLeft),
        [PlayerActionId.copyUrl],
      );
    });

    test('渲染层：没配过返回 null，配过拿到投影后的布局', () {
      expect(settings.playerLayoutOverrideFor(PlayerHost.tile), isNull);
      settings.setPlayerLayout(PlayerHost.windowed, {
        PlayerLayoutSlot.barLeft: [PlayerActionId.copyUrl],
      });
      final layout = settings.playerLayoutOverrideFor(PlayerHost.tile)!;
      expect(layout[PlayerLayoutSlot.barRight], isNotNull);
      expect(layout[PlayerLayoutSlot.topRight], isEmpty);
      expect(layout[PlayerLayoutSlot.barLeft], [PlayerActionId.copyUrl]);
    });

    test('作用域与通用布局会落盘并读回', () {
      settings.setPlayerLayout(PlayerHost.windowed, {
        PlayerLayoutSlot.barLeft: [PlayerActionId.copyUrl],
      });
      settings.setPlayerLayoutScope(PlayerHost.tile, scoped: true);
      settings.setPlayerLayoutSlot(
        PlayerHost.tile,
        PlayerLayoutSlot.barLeft,
        [PlayerActionId.refresh],
      );
      expect(storage.values[LocalStorageService.kPlayerLayout], isNotEmpty);

      // 模拟重启：只清内存态，磁盘上的配置原样读回。
      settings.playerLayoutBase.value = null;
      settings.playerLayoutScenes.value = <PlayerHost, PlayerLayoutOverride>{};
      settings.loadPlayerLayout();

      expect(settings.playerLayoutBase.value, isNotNull);
      expect(settings.playerLayoutIsScoped(PlayerHost.tile), isTrue);
      expect(
        settings.playerLayoutSlot(PlayerHost.tile, PlayerLayoutSlot.barLeft),
        [PlayerActionId.refresh],
      );
      expect(
        settings.playerLayoutSlot(PlayerHost.windowed, PlayerLayoutSlot.barLeft),
        [PlayerActionId.copyUrl],
      );
    });

    test('loadPlayerLayout 能读回磁盘上的覆盖表', () {
      storage.values[LocalStorageService.kPlayerLayout] = encodePlayerLayout({
        PlayerHost.smallWindow: {
          PlayerLayoutSlot.barLeft: [PlayerActionId.copyUrl],
        },
      });

      settings.loadPlayerLayout();

      expect(
        settings.playerLayoutSlot(
          PlayerHost.smallWindow,
          PlayerLayoutSlot.barLeft,
        ),
        [PlayerActionId.copyUrl],
      );
    });
  });
}
