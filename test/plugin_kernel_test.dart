import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/plugin_kernel.dart';

void main() {
  group('PluginKernel', () {
    GridKernelFixture buildFixture({Map<String, bool>? overrides}) {
      final clock = gridFeature(
        'timetable.clock',
        '课表时钟',
        install: (i) => i.contribute(Slots.timetableOverlay, 'clock'),
      );
      final timetable = gridModule(
        'timetable',
        '课表',
        options: [toggle('showWeekend', '显示周末')],
        children: [clock],
        install: (i) {
          i.contribute(Slots.navTab, 'tab:timetable');
          if (i.option('showWeekend')) {
            i.contribute(Slots.homeCard, 'card:weekend');
          }
        },
      );
      final kernel = PluginKernel(
        roots: [timetable],
        store: MemoryFlagStore(overrides),
      );
      return GridKernelFixture(kernel);
    }

    test('挂载主干与子插件，并读取槽位贡献', () {
      final f = buildFixture();
      final k = f.kernel;
      expect(k.isEnabled('timetable'), isTrue);
      expect(k.isEnabled('timetable.clock'), isTrue);
      expect(k.slot<String>(Slots.navTab), ['tab:timetable']);
      expect(k.slot<String>(Slots.homeCard), ['card:weekend']);
      expect(k.slot<String>(Slots.timetableOverlay), ['clock']);
      k.dispose();
    });

    test('小开关关闭后重新安装贡献，关掉大插件整棵子树停用', () async {
      final f = buildFixture();
      final k = f.kernel;
      await k.setOption('timetable', 'showWeekend', false);
      expect(k.option('timetable', 'showWeekend'), isFalse);
      expect(k.slot<String>(Slots.homeCard), isEmpty);
      expect(k.slot<String>(Slots.navTab), ['tab:timetable']);

      await k.setEnabled('timetable', false);
      expect(k.isEnabled('timetable'), isFalse);
      expect(k.isEnabled('timetable.clock'), isFalse);
      expect(k.option('timetable', 'showWeekend'), isFalse);
      expect(k.slot<String>(Slots.navTab), isEmpty);
      expect(k.slot<String>(Slots.timetableOverlay), isEmpty);

      await k.setEnabled('timetable', true);
      expect(k.slot<String>(Slots.navTab), ['tab:timetable']);
      expect(k.slot<String>(Slots.timetableOverlay), ['clock']);
      // 选项覆盖值保留
      expect(k.option('timetable', 'showWeekend'), isFalse);
      k.dispose();
    });

    test('依赖缺失或安装抛错的插件被隔离，不影响其它插件', () {
      final bad = gridFeature('bad', '坏插件', install: (_) => throw StateError('boom'));
      final needs = gridFeature('needs', '缺依赖', requires: ['not.there']);
      final good = gridFeature(
        'good',
        '好插件',
        install: (i) => i.contribute(Slots.aiTool, 'ok'),
      );
      final k = PluginKernel(roots: [bad, needs, good]);
      expect(k.failures.containsKey('bad'), isTrue);
      expect(k.failures.containsKey('needs'), isTrue);
      expect(k.isEnabled('bad'), isFalse);
      expect(k.isEnabled('needs'), isFalse);
      expect(k.isEnabled('good'), isTrue);
      expect(k.slot<String>(Slots.aiTool), ['ok']);
      k.dispose();
    });

    test('开关覆盖写入 FlagStore，重启内核后仍生效', () async {
      final store = MemoryFlagStore();
      final k = buildFixture().kernel;
      k.dispose();
      final k2 = PluginKernel(
        roots: [
          gridModule('timetable', '课表',
              options: [toggle('showWeekend', '显示周末')]),
        ],
        store: store,
      );
      await k2.setOption('timetable', 'showWeekend', false);
      expect(store.read()[FlagKeys.option('timetable', 'showWeekend')], isFalse);
      final k3 = PluginKernel(
        roots: [
          gridModule('timetable', '课表',
              options: [toggle('showWeekend', '显示周末')]),
        ],
        store: store,
      );
      expect(k3.option('timetable', 'showWeekend'), isFalse);
      k2.dispose();
      k3.dispose();
    });

    test('重复插件 id 直接报错', () {
      expect(
        () => PluginKernel(roots: [
          gridFeature('dup', 'A'),
          gridFeature('dup', 'B'),
        ]),
        throwsArgumentError,
      );
    });
  });
}

class GridKernelFixture {
  GridKernelFixture(this.kernel);
  final PluginKernel kernel;
}
