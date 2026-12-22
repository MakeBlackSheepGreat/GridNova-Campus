import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/plugin_kernel.dart';

class _FlakyStore implements FlagStore {
  _FlakyStore([Map<String, bool>? initial]) : _inner = MemoryFlagStore(initial);
  final MemoryFlagStore _inner;
  bool failNext = false;

  @override
  Map<String, bool> read() => _inner.read();

  @override
  Future<void> write(Map<String, bool> overrides) async {
    if (failNext) {
      failNext = false;
      throw StateError('synthetic store failure');
    }
    await _inner.write(overrides);
  }
}

class _DemoVault {
  final Map<String, String> values = {};
}

class _ScopedVaultView {
  _ScopedVaultView(this.owner, this._backing);
  final String owner;
  final Map<String, Map<String, String>> _backing;

  Map<String, String> get values => _backing.putIfAbsent(owner, () => {});
}

void main() {
  group('P2 依赖求解与故障隔离', () {
    test('按依赖优先安装与启用，按相反顺序停用异步释放', () async {
      final installs = <String>[];
      final enables = <String>[];
      final disables = <String>[];
      final base = gridFeature(
        'base',
        '基础',
        install: (i) => installs.add('base'),
        onEnabledAsync: () async {
          await Future<void>.delayed(Duration.zero);
          enables.add('base');
        },
        onDisabledAsync: () async {
          await Future<void>.delayed(Duration.zero);
          disables.add('base');
        },
      );
      final feature = gridFeature(
        'feature',
        '功能',
        requires: ['base'],
        install: (i) => installs.add('feature'),
        onEnabledAsync: () async {
          await Future<void>.delayed(Duration.zero);
          enables.add('feature');
        },
        onDisabledAsync: () async {
          await Future<void>.delayed(Duration.zero);
          disables.add('feature');
        },
      );
      final kernel = PluginKernel(roots: [feature, base]);
      expect(kernel.activationOrder, ['base', 'feature']);
      expect(installs, ['base', 'feature']);
      expect(kernel.slot<String>(Slots.startupTask), isEmpty);
      expect(enables, isEmpty, reason: '首次挂载不调用 onEnabled');

      installs.clear();
      await kernel.setEnabled('base', false);
      expect(disables, ['feature', 'base']);
      expect(kernel.isEnabled('feature'), isFalse);
      expect(kernel.isEnabled('base'), isFalse);

      disables.clear();
      installs.clear();
      await kernel.setEnabled('base', true);
      expect(installs, ['base', 'feature']);
      expect(enables, ['base', 'feature']);
      expect(kernel.isEnabled('feature'), isTrue);
      await kernel.close();
    });

    test('依赖环、自依赖和缺失依赖被隔离，不拖垮独立插件', () {
      final a = gridFeature('a', 'A', requires: ['b']);
      final b = gridFeature('b', 'B', requires: ['a']);
      final c = gridFeature('c', 'C', requires: ['a']);
      final self = gridFeature('self', '自依赖', requires: ['self']);
      final missing = gridFeature('missing', '缺依赖', requires: ['ghost']);
      final good = gridFeature(
        'good',
        '正常',
        install: (i) => i.contribute(Slots.aiTool, 'ok'),
      );
      final kernel = PluginKernel(roots: [a, b, c, self, missing, good]);

      for (final id in ['a', 'b', 'c', 'self', 'missing']) {
        expect(kernel.isEnabled(id), isFalse, reason: id);
        expect(kernel.failures.containsKey(id), isTrue, reason: id);
      }
      expect(kernel.isEnabled('good'), isTrue);
      expect(kernel.slot<String>(Slots.aiTool), ['ok']);
      expect(kernel.unavailableReason('a'), contains('cycle'));
      expect(kernel.unavailableReason('missing'), contains('ghost'));
      kernel.dispose();
    });

    test('依赖安装失败时只阻断依赖者，并给出可读原因', () {
      final broken = gridFeature(
        'broken',
        '损坏',
        install: (_) => throw StateError('broken install'),
      );
      final dependent = gridFeature('dependent', '依赖者', requires: ['broken']);
      final good = gridFeature(
        'good',
        '正常',
        install: (i) => i.contribute(Slots.aiTool, 'ok'),
      );
      final kernel = PluginKernel(roots: [good, dependent, broken]);

      expect(kernel.isEnabled('broken'), isFalse);
      expect(kernel.isEnabled('dependent'), isFalse);
      expect(kernel.isEnabled('good'), isTrue);
      expect(kernel.failures['broken'], isA<StateError>());
      expect(kernel.failures.containsKey('dependent'), isFalse);
      expect(
        kernel.blockedReasons['dependent'],
        'requires active dependency broken',
      );
      kernel.dispose();
    });
  });

  group('P2 串行生命周期与失败回滚', () {
    test('连续开关串行执行，中间异步停用与末次启用各发生一次', () async {
      final events = <String>[];
      final worker = gridFeature(
        'worker',
        '任务',
        install: (i) => events.add('install'),
        onEnabledAsync: () async {
          events.add('enable:start');
          await Future<void>.delayed(const Duration(milliseconds: 10));
          events.add('enable:end');
        },
        onDisabledAsync: () async {
          events.add('disable:start');
          await Future<void>.delayed(const Duration(milliseconds: 10));
          events.add('disable:end');
        },
      );
      final kernel = PluginKernel(roots: [worker]);
      events.clear();
      final first = kernel.setEnabled('worker', false);
      final second = kernel.setEnabled('worker', true);
      final third = kernel.setEnabled('worker', true);
      await Future.wait([first, second, third]);
      expect(kernel.isEnabled('worker'), isTrue);
      expect(events.where((event) => event == 'disable:start'), hasLength(1));
      expect(events.where((event) => event == 'enable:start'), hasLength(1));
      expect(events.last, 'enable:end');
      expect(
        events.indexOf('disable:end'),
        lessThan(events.indexOf('enable:start')),
      );
      await kernel.close();
    });

    test('option 变更只重装目标插件的贡献与 disposer，不触发其他插件生命周期', () async {
      final log = <String>[];
      final a = gridFeature(
        'a',
        'A',
        options: [toggle('mode', '模式', defaultValue: true)],
        install: (i) {
          log.add('install:a:${i.option('mode')}');
          i.contribute(Slots.aiTool, i.option('mode') ? 'a:on' : 'a:off');
          i.onAsyncDispose(() async {
            await Future<void>.delayed(Duration.zero);
            log.add('dispose:a');
          });
        },
        onEnabled: () => log.add('enable:a'),
        onDisabled: () => log.add('disable:a'),
      );
      final b = gridFeature(
        'b',
        'B',
        install: (i) {
          log.add('install:b');
          i.contribute(Slots.aiTool, 'b');
          i.onDispose(() => log.add('dispose:b'));
        },
        onEnabled: () => log.add('enable:b'),
        onDisabled: () => log.add('disable:b'),
      );
      final kernel = PluginKernel(roots: [a, b]);
      log.clear();
      await kernel.setOption('a', 'mode', false);
      expect(kernel.slot<String>(Slots.aiTool), ['a:off', 'b']);
      expect(log, ['dispose:a', 'install:a:false']);
      expect(kernel.isEnabled('a'), isTrue);

      log.clear();
      await kernel.setEnabled('a', false);
      expect(log, ['disable:a', 'dispose:a']);
      expect(kernel.slot<String>(Slots.aiTool), ['b']);
      expect(kernel.isEnabled('b'), isTrue);
      await kernel.close();
    });

    test('安装抛错回滚槽位、命令与 disposer，其他插件继续可用', () async {
      var disposed = false;
      final bad = gridFeature(
        'bad',
        '坏插件',
        install: (i) {
          i.contribute(Slots.aiTool, 'partial');
          i.registerCommand<int, int>('bad.cmd', (args) => args + 1);
          i.onDispose(() => disposed = true);
          throw StateError('install failed after registering');
        },
      );
      final good = gridFeature(
        'good',
        '好插件',
        install: (i) => i.contribute(Slots.aiTool, 'good'),
      );
      final kernel = PluginKernel(roots: [bad, good]);
      expect(kernel.slot<String>(Slots.aiTool), ['good']);
      expect(kernel.failures['bad'], isA<StateError>());
      await expectLater(
        kernel.invokeCommand<int>('bad.cmd', 1),
        throwsStateError,
      );
      expect(disposed, isTrue);
      expect(kernel.isEnabled('good'), isTrue);
      await kernel.close();
    });

    test('onEnabledAsync 抛错会撤下安装结果并阻断依赖者', () async {
      final failing = gridFeature(
        'failing',
        '启用失败',
        install: (i) {
          i.contribute(Slots.aiTool, 'failing');
          i.onDispose(() {});
        },
        onEnabledAsync: () async {
          await Future<void>.delayed(Duration.zero);
          throw StateError('enable failed');
        },
      );
      final dependent = gridFeature('dependent', '依赖者', requires: ['failing']);
      final kernel = PluginKernel(
        roots: [failing, dependent],
        store: MemoryFlagStore({'failing.enabled': false}),
      );
      expect(kernel.isEnabled('failing'), isFalse);
      await kernel.setEnabled('failing', true);
      expect(kernel.isEnabled('failing'), isFalse);
      expect(kernel.isEnabled('dependent'), isFalse);
      expect(kernel.failures['failing'], isA<StateError>());
      expect(kernel.slot<String>(Slots.aiTool), isEmpty);
      expect(
        kernel.blockedReasons['dependent'],
        'requires active dependency failing',
      );
      await kernel.close();
    });

    test('依赖插件重装失败会撤下此前已启用的依赖者', () async {
      late PluginKernel kernel;
      final base = gridFeature(
        'base',
        '基础',
        options: [toggle('healthy', '健康检查', defaultValue: true)],
        install: (i) {
          if (!i.option('healthy')) throw StateError('bad option state');
          i.contribute(Slots.aiTool, 'base');
        },
      );
      final dependent = gridFeature('dependent', '依赖者', requires: ['base']);
      kernel = PluginKernel(roots: [dependent, base]);
      expect(kernel.isEnabled('dependent'), isTrue);

      await kernel.setOption('base', 'healthy', false);
      expect(kernel.isEnabled('base'), isFalse);
      expect(kernel.isEnabled('dependent'), isFalse);
      expect(kernel.slot<String>(Slots.aiTool), isEmpty);

      await kernel.setOption('base', 'healthy', true);
      expect(kernel.isEnabled('base'), isTrue);
      expect(kernel.isEnabled('dependent'), isTrue);
      expect(kernel.slot<String>(Slots.aiTool), ['base']);
      await kernel.close();
    });

    test('close 等待异步 onDisabled 与 disposer，关闭后拒绝新操作', () async {
      final log = <String>[];
      final feature = gridFeature(
        'feature',
        '功能',
        install: (i) {
          i.onAsyncDispose(() async {
            await Future<void>.delayed(const Duration(milliseconds: 5));
            log.add('dispose:done');
          });
        },
        onDisabledAsync: () async {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          log.add('disabled:done');
        },
      );
      final kernel = PluginKernel(roots: [feature]);
      await kernel.close();
      expect(log, ['disabled:done', 'dispose:done']);
      expect(kernel.isEnabled('feature'), isFalse);
      await expectLater(kernel.setEnabled('feature', false), throwsStateError);
      await kernel.close();
    });
  });

  group('P2 持久化覆盖、默认值与写入回滚', () {
    test('写入失败保留内存、贡献和旧持久值；恢复后重装生效', () async {
      final store = _FlakyStore();
      final plugin = gridFeature(
        'timetable',
        '课表',
        options: [toggle('showWeekend', '显示周末', defaultValue: true)],
        install: (i) {
          if (i.option('showWeekend')) i.contribute(Slots.homeCard, 'weekend');
          i.onDispose(() {});
        },
      );
      final kernel = PluginKernel(roots: [plugin], store: store);
      expect(kernel.slot<String>(Slots.homeCard), ['weekend']);
      store.failNext = true;
      await expectLater(
        kernel.setOption('timetable', 'showWeekend', false),
        throwsStateError,
      );
      expect(kernel.option('timetable', 'showWeekend'), isTrue);
      expect(kernel.slot<String>(Slots.homeCard), ['weekend']);
      expect(kernel.flagOverrides, isEmpty);
      expect(store.read(), isEmpty);

      await kernel.setOption('timetable', 'showWeekend', false);
      expect(kernel.option('timetable', 'showWeekend'), isFalse);
      expect(kernel.slot<String>(Slots.homeCard), isEmpty);
      expect(
        store.read()[FlagKeys.option('timetable', 'showWeekend')],
        isFalse,
      );

      final restarted = PluginKernel(roots: [plugin], store: store);
      expect(restarted.option('timetable', 'showWeekend'), isFalse);
      expect(restarted.slot<String>(Slots.homeCard), isEmpty);
      await kernel.close();
      await restarted.close();
    });

    test('内核默认值优先层级为 用户覆盖 > defaults > 声明默认，reset 回到默认', () async {
      final store = MemoryFlagStore();
      final debug = gridFeature('debug.feature', '调试功能');
      final appearance = gridFeature(
        'appearance.feature',
        '外观',
        options: [toggle('enabledLook', '启用外观', defaultValue: true)],
      );
      final kernel = PluginKernel(
        roots: [debug, appearance],
        store: store,
        defaults: const {
          'debug.feature.enabled': false,
          'appearance.feature.option.enabledLook': false,
        },
      );
      expect(kernel.isEnabled('debug.feature'), isFalse);
      expect(kernel.option('appearance.feature', 'enabledLook'), isFalse);
      expect(kernel.flagOverrides, isEmpty);

      await kernel.setEnabled('debug.feature', true);
      expect(kernel.isEnabled('debug.feature'), isTrue);
      expect(store.read()['debug.feature.enabled'], isTrue);
      final restarted = PluginKernel(
        roots: [debug, appearance],
        store: store,
        defaults: const {
          'debug.feature.enabled': false,
          'appearance.feature.option.enabledLook': false,
        },
      );
      expect(restarted.isEnabled('debug.feature'), isTrue);

      await restarted.resetOverrides();
      expect(restarted.isEnabled('debug.feature'), isFalse);
      expect(store.read(), isEmpty);
      await kernel.close();
      await restarted.close();
    });

    test('useStore 载入真实持久覆盖并触发重挂，detach 回到默认', () async {
      final store = MemoryFlagStore({'feature.enabled': false});
      final feature = gridFeature(
        'feature',
        '功能',
        install: (i) => i.contribute(Slots.aiTool, 'x'),
      );
      final kernel = PluginKernel(roots: [feature]);
      expect(kernel.isEnabled('feature'), isTrue);
      await kernel.useStore(store);
      expect(kernel.isEnabled('feature'), isFalse);
      expect(kernel.slot<String>(Slots.aiTool), isEmpty);
      await kernel.setEnabled('feature', true);
      expect(store.read()['feature.enabled'], isTrue);

      await kernel.detachStore();
      expect(kernel.isEnabled('feature'), isTrue);
      expect(kernel.flagOverrides, isEmpty);
      await kernel.close();
    });

    test('非法 id、重复选项 id 在校验期直接报错', () {
      expect(
        () => PluginKernel(roots: [gridFeature('Bad Id', '坏')]),
        throwsArgumentError,
      );
      expect(
        () => PluginKernel(
          roots: [
            gridFeature(
              'dup.option',
              '重复选项',
              options: [toggle('x', 'X'), toggle('x', 'Y')],
            ),
          ],
        ),
        throwsArgumentError,
      );
    });
  });

  group('P2 类型化命令、事件与宿主能力授权', () {
    test('命令按类型调用，参数或返回值不匹配及处理器异常被包装，停用撤销', () async {
      final calculator = gridFeature(
        'calculator',
        '计算',
        install: (i) {
          i.registerCommand<List<int>, int>('calc.sum', (numbers) {
            if (numbers.first == -1) throw ArgumentError('illegal input');
            return numbers.fold<int>(0, (int sum, int value) => sum + value);
          });
          i.contribute(Slots.aiTool, 'calc');
        },
      );
      final kernel = PluginKernel(roots: [calculator]);
      expect(await kernel.invokeCommand<int>('calc.sum', [2, 3, 5]), 10);
      await expectLater(
        kernel.invokeCommand<int>('calc.sum', 'bad'),
        throwsA(isA<PluginException>()),
      );
      await expectLater(
        kernel.invokeCommand<String>('calc.sum', [1, 2]),
        throwsA(isA<PluginException>()),
      );
      await expectLater(
        kernel.invokeCommand<int>('calc.sum', [-1]),
        throwsA(isA<PluginException>()),
      );

      await kernel.setEnabled('calculator', false);
      await expectLater(
        kernel.invokeCommand<int>('calc.sum', [1, 2]),
        throwsStateError,
      );
      await kernel.setEnabled('calculator', true);
      expect(await kernel.invokeCommand<int>('calc.sum', [1, 2]), 3);
      await kernel.close();
    });

    test('命令 id 全局唯一，后安装的同名命令失败并回滚，先安装的命令保留', () async {
      final first = gridFeature(
        'first',
        '先',
        install: (i) => i.registerCommand<int, int>('shared.cmd', (x) => x + 1),
      );
      final second = gridFeature(
        'second',
        '后',
        install: (i) => i.registerCommand<int, int>('shared.cmd', (x) => x + 2),
      );
      final kernel = PluginKernel(roots: [first, second]);
      expect(kernel.isEnabled('first'), isTrue);
      expect(kernel.isEnabled('second'), isFalse);
      expect(kernel.failures['second'], isA<ArgumentError>());
      expect(await kernel.invokeCommand<int>('shared.cmd', 10), 11);
      await kernel.close();
    });

    test('事件同步派发、类型过滤、异常记账，监听随插件停用撤销', () async {
      final seen = <int>[];
      final listener = gridFeature(
        'listener',
        '监听',
        install: (i) {
          i.onEvent<int>('grades.updated', (payload) {
            if (payload < 0) throw StateError('listener error');
            seen.add(payload);
          });
        },
      );
      final relayed = <int>[];
      final publisher = gridFeature(
        'publisher',
        '发布',
        install: (i) {
          i.onEvent<int>('grades.updated', relayed.add);
          i.registerCommand<int, bool>('publisher.publish', (value) {
            i.publish('grades.updated', payload: value);
            return true;
          });
        },
      );
      final kernel = PluginKernel(roots: [listener, publisher]);
      expect(await kernel.invokeCommand<bool>('publisher.publish', 42), isTrue);
      kernel.publishEvent('grades.updated', payload: 'wrong-type');
      kernel.publishEvent('grades.updated', payload: -1);
      expect(seen, [42]);
      expect(relayed, [42, -1]);
      expect(
        kernel.warnings.where((w) => w.contains('listener error')),
        hasLength(1),
      );

      await kernel.setEnabled('listener', false);
      seen.clear();
      expect(await kernel.invokeCommand<bool>('publisher.publish', 7), isTrue);
      expect(seen, isEmpty);
      expect(relayed, [42, -1, 7]);
      await kernel.close();
    });

    test('宿主授权按能力与已批准源精确匹配，未声明的原因不能借用', () {
      const request = HostPermissionRequest(
        HostCapability.networkRequest,
        origins: ['https://jw.demo.invalid'],
      );
      final grant = HostGrant.fromApproved(const [request]);
      expect(grant.allows(HostCapability.networkRequest), isTrue);
      expect(
        grant.allows(
          HostCapability.networkRequest,
          origin: 'https://jw.demo.invalid',
        ),
        isTrue,
      );
      expect(
        grant.allows(
          HostCapability.networkRequest,
          origin: 'https://other.demo.invalid',
        ),
        isFalse,
      );
      expect(grant.allows(HostCapability.browserSession), isFalse);
      expect(grant.approvedOrigins(HostCapability.networkRequest), {
        'https://jw.demo.invalid',
      });
      expect(
        HostGrant.none.approvedOrigins(HostCapability.networkRequest),
        isEmpty,
      );
    });

    test('宿主服务仅向已声明且获批的插件开放，未声明与未授权均隔离失败', () async {
      final services = HostServiceRegistry();
      final vault = _DemoVault();
      services.provide<_DemoVault>(
        'storage.vault',
        vault,
        capability: HostCapability.storageNamespace,
      );

      final granted = gridFeature(
        'granted',
        '获授权',
        permissions: const [
          HostPermissionRequest(HostCapability.storageNamespace),
        ],
        install: (i) {
          final store = i.service<_DemoVault>('storage.vault');
          i.registerCommand<String, String>(
            'granted.read',
            (key) => store.values[key] ?? '',
          );
          i.registerCommand<String, bool>('granted.write', (entry) {
            final parts = entry.split('=');
            store.values[parts[0]] = parts[1];
            return true;
          });
          i.contribute(Slots.aiTool, 'granted');
        },
      );
      final ungranted = gridFeature(
        'ungranted',
        '未授权',
        permissions: const [
          HostPermissionRequest(HostCapability.storageNamespace),
        ],
        install: (i) => i.service<_DemoVault>('storage.vault'),
      );
      final undeclared = gridFeature(
        'undeclared',
        '未声明',
        install: (i) => i.service<_DemoVault>('storage.vault'),
      );
      final wrongType = gridFeature(
        'wrongType',
        '类型不符',
        permissions: const [
          HostPermissionRequest(HostCapability.storageNamespace),
        ],
        install: (i) => i.service<String>('storage.vault'),
      );

      final kernel = PluginKernel(
        roots: [granted, ungranted, undeclared, wrongType],
        hostServices: services,
        hostGrants: {
          'granted': HostGrant.fromApproved(granted.permissions),
          'wrongType': HostGrant.fromApproved(wrongType.permissions),
        },
      );
      expect(kernel.isEnabled('granted'), isTrue);
      expect(kernel.slot<String>(Slots.aiTool), ['granted']);
      expect(
        await kernel.invokeCommand<bool>('granted.write', 'courses=2'),
        isTrue,
      );
      expect(
        await kernel.invokeCommand<String>('granted.read', 'courses'),
        '2',
      );
      expect(vault.values['courses'], '2');
      expect(kernel.isEnabled('ungranted'), isFalse);
      expect(
        kernel.failures['ungranted'].toString(),
        contains('host capability not granted'),
      );
      expect(kernel.isEnabled('undeclared'), isFalse);
      expect(
        kernel.failures['undeclared'].toString(),
        contains('needs declared capability'),
      );
      expect(kernel.isEnabled('wrongType'), isFalse);
      expect(
        kernel.failures['wrongType'].toString(),
        contains('type mismatch'),
      );
      await kernel.close();
    });

    test('作用域宿主服务为每个插件生成独立命名空间视图', () async {
      final services = HostServiceRegistry();
      final backing = <String, Map<String, String>>{};
      services.provide<_ScopedVaultView>(
        'storage.namespaced',
        _ScopedVaultView('host', backing),
        capability: HostCapability.storageNamespace,
        scopeFor: (pluginId) => _ScopedVaultView(pluginId, backing),
      );

      GridPlugin makePlugin(String id) => gridFeature(
        id,
        id,
        permissions: const [
          HostPermissionRequest(HostCapability.storageNamespace),
        ],
        install: (i) {
          final view = i.service<_ScopedVaultView>('storage.namespaced');
          i.contribute(Slots.aiTool, view.owner);
          i.registerCommand<String, bool>('$id.write', (entry) {
            final parts = entry.split('=');
            view.values[parts[0]] = parts[1];
            return true;
          });
          i.registerCommand<String, String>(
            '$id.read',
            (key) => view.values[key] ?? '',
          );
        },
      );
      final alpha = makePlugin('alpha');
      final beta = makePlugin('beta');
      final kernel = PluginKernel(
        roots: [alpha, beta],
        hostServices: services,
        hostGrants: {
          'alpha': HostGrant.fromApproved(alpha.permissions),
          'beta': HostGrant.fromApproved(beta.permissions),
        },
      );
      expect(kernel.slot<String>(Slots.aiTool), ['alpha', 'beta']);
      await kernel.invokeCommand<bool>('alpha.write', 'week=same');
      expect(await kernel.invokeCommand<String>('alpha.read', 'week'), 'same');
      expect(await kernel.invokeCommand<String>('beta.read', 'week'), isEmpty);
      expect(backing['alpha'], {'week': 'same'});
      expect(backing['beta'], isEmpty);
      expect(identical(backing['alpha'], backing['beta']), isFalse);
      await kernel.close();
    });
  });
}
