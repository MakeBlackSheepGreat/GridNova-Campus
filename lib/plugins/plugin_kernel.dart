/// 格新校园插件内核（P2）。
///
/// 主干树 + 两级开关 + 显式依赖图 + 串行增量生命周期 + 类型化命令/事件。
/// 纯 Dart/Flutter 基础层，不依赖具体业务、数据仓储和 UI。
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'host_capabilities.dart';
import 'plugin_descriptor.dart';

export 'host_capabilities.dart';
export 'plugin_descriptor.dart';

/// 功能选项开关的声明。
@immutable
class ToggleSpec {
  const ToggleSpec(
    this.id,
    this.title, {
    this.description = '',
    this.defaultValue = true,
    this.risky = false,
  });

  final String id;
  final String title;
  final String description;
  final bool defaultValue;
  final bool risky;
}

/// 一个插件节点：大插件与小插件使用相同接口。
///
/// [install] 只做轻量声明与注册；重资源放在 onEnabled/onDisabled。
/// 新代码的异步生命周期覆盖 [onEnabledAsync]/[onDisabledAsync]；只覆盖
/// 同步旧钩子的插件仍通过默认桥接被调用。
abstract class GridPlugin {
  const GridPlugin();

  String get id;
  String get title;
  String get description => '';
  String get group => '';

  /// 插件自行声明的功能类型；生产插件必须明确声明，未声明仅用于旧测试夹具兼容。
  PluginFunctionType get functionType => PluginFunctionType.unspecified;

  /// 插件自行声明的所属分类，用于分组与排版。
  PluginCategory get category => PluginCategory.unspecified;
  List<String> get requires => const [];
  List<HostPermissionRequest> get permissions => const [];
  List<ToggleSpec> get options => const [];
  List<GridPlugin> get children => const [];

  void install(PluginInstaller installer) {}
  void onEnabled() {}
  void onDisabled() {}

  FutureOr<void> onEnabledAsync() {
    onEnabled();
  }

  FutureOr<void> onDisabledAsync() {
    onDisabled();
  }
}

/// 槽位命名常量：主干定义扩展点，插件只往槽位里放类型化贡献。
abstract final class Slots {
  static const navTab = 'ui.nav.tab';
  static const route = 'ui.route';
  static const settingsSection = 'ui.settings.section';
  static const settingsEntry = 'ui.settings.entry';
  static const homeCard = 'ui.home.card';
  static const timetableOverlay = 'ui.timetable.overlay';
  static const aiTool = 'ai.tool';
  static const syncStep = 'sync.step';
  static const migration = 'data.migration';
  static const startupTask = 'lifecycle.startup';
  static const platformAction = 'platform.action';
  static const browserToolbarAction = 'ui.browser.toolbar';
  static const browserMenuItem = 'ui.browser.menu';
}

/// 安装期句柄。插件只能使用该句柄声明贡献、命令、事件与服务访问。
class PluginInstaller {
  PluginInstaller._(this._kernel, this.pluginId);

  final PluginKernel _kernel;
  final String pluginId;

  void contribute<T extends Object>(String slot, T value) {
    _kernel._contribute(pluginId, slot, value);
  }

  bool option(String optionId) =>
      _kernel._optionDuringInstall(pluginId, optionId);

  void onDispose(void Function() dispose) =>
      _kernel._addDisposer(pluginId, dispose);

  void onAsyncDispose(FutureOr<void> Function() dispose) =>
      _kernel._addDisposer(pluginId, dispose);

  /// 获取宿主已提供、本插件已声明且被授权的能力服务。
  T service<T extends Object>(String serviceId) =>
      _kernel._service<T>(pluginId, serviceId);

  void registerCommand<A, R>(String id, FutureOr<R> Function(A args) handler) =>
      _kernel._registerCommand<A, R>(pluginId, id, handler);

  void publish(String topic, {Object? payload}) =>
      _kernel.publishEvent(topic, payload: payload, sourceId: pluginId);

  void onEvent<T>(String topic, void Function(T payload) handler) =>
      _kernel._subscribeEvent<T>(pluginId, topic, handler);
}

class PluginException implements Exception {
  PluginException(this.pluginId, this.message, [this.cause]);
  final String pluginId;
  final String message;
  final Object? cause;

  @override
  String toString() => 'PluginException($pluginId): $message';
}

/// 开关覆盖持久化。实现必须保证 write 失败时原持久值保持有效。
abstract class FlagStore {
  Map<String, bool> read();
  Future<void> write(Map<String, bool> overrides);
}

class MemoryFlagStore implements FlagStore {
  MemoryFlagStore([Map<String, bool>? initial])
    : _data = Map.of(initial ?? const {});
  final Map<String, bool> _data;

  @override
  Map<String, bool> read() => Map.unmodifiable(_data);

  @override
  Future<void> write(Map<String, bool> overrides) async {
    _data
      ..clear()
      ..addAll(overrides);
  }
}

abstract final class FlagKeys {
  static String enabled(String pluginId) => '$pluginId.enabled';
  static String option(String pluginId, String optionId) =>
      '$pluginId.option.$optionId';
}

class PluginEvent {
  const PluginEvent({
    required this.topic,
    required this.payload,
    this.sourceId,
  });
  final String topic;
  final Object? payload;
  final String? sourceId;
}

class _Contribution {
  const _Contribution(this.pluginId, this.slot, this.value);
  final String pluginId;
  final String slot;
  final Object value;
}

class _CommandEntry {
  const _CommandEntry(this.pluginId, this.id, this.handler);
  final String pluginId;
  final String id;
  final Future<Object?> Function(Object? args) handler;
}

class _PluginRuntime {
  final List<FutureOr<void> Function()> disposers = [];
}

/// 内核：校验并求解插件图，按顺序串行协调生命周期与贡献。
class PluginKernel extends ChangeNotifier {
  PluginKernel({
    required List<GridPlugin> roots,
    FlagStore? store,
    Map<String, bool> defaults = const {},
    Map<String, HostGrant> hostGrants = const {},
    HostServiceRegistry? hostServices,
  }) : _roots = List.unmodifiable(roots),
       _store = store ?? MemoryFlagStore(),
       _defaults = Map.unmodifiable(defaults),
       _hostGrants = Map.unmodifiable(hostGrants),
       _hostServices = hostServices ?? HostServiceRegistry() {
    _walk(_roots, null);
    _buildOrder();
    _overrides = Map.of(_store.read());
    _mountInitial();
  }

  final List<GridPlugin> _roots;
  FlagStore _store;
  late Map<String, bool> _overrides;
  final Map<String, bool> _defaults;
  final Map<String, HostGrant> _hostGrants;
  final HostServiceRegistry _hostServices;

  final Map<String, GridPlugin> _plugins = {};
  final Map<String, String?> _parent = {};
  final Map<String, List<GridPlugin>> _children = {};
  final Map<String, _PluginRuntime> _runtimes = {};
  final List<String> _treeOrder = [];
  final Map<String, Object> _structuralFailures = {};
  List<String> _order = const [];

  final Map<String, Object> _failures = {};
  final Map<String, String> _blocked = {};
  final Map<String, List<_Contribution>> _slots = {};
  final Map<String, _CommandEntry> _commands = {};
  final List<String> _warnings = [];
  final Set<String> _activeIds = {};
  final Set<String> _installing = {};
  final StreamController<PluginEvent> _events =
      StreamController<PluginEvent>.broadcast(sync: true);

  Future<void> _tail = Future.value();
  bool _closed = false;
  bool _disposed = false;

  List<GridPlugin> get roots => _roots;
  Map<String, Object> get failures => Map.unmodifiable(_failures);
  Map<String, String> get blockedReasons => Map.unmodifiable(_blocked);
  List<String> get warnings => List.unmodifiable(_warnings);
  Map<String, bool> get flagOverrides => Map.unmodifiable(_overrides);
  Map<String, bool> get defaults => _defaults;
  Set<String> get activePluginIds => Set.unmodifiable(_activeIds);
  List<String> get activationOrder => List.unmodifiable(_order);
  Stream<PluginEvent> get events => _events.stream;

  void _walk(List<GridPlugin> list, String? parentId) {
    final idPattern = RegExp(r'^[a-z][a-zA-Z0-9]*(\.[a-z][a-zA-Z0-9]*)*$');
    for (final p in list) {
      if (!idPattern.hasMatch(p.id)) throw ArgumentError('非法插件 id: ${p.id}');
      if (_plugins.containsKey(p.id)) throw ArgumentError('插件 id 重复: ${p.id}');
      final optionIds = <String>{};
      for (final option in p.options) {
        if (option.id.isEmpty || !optionIds.add(option.id)) {
          throw ArgumentError('插件 ${p.id} 的选项 id 为空或重复');
        }
      }
      _plugins[p.id] = p;
      _parent[p.id] = parentId;
      _children[p.id] = p.children;
      _runtimes[p.id] = _PluginRuntime();
      _treeOrder.add(p.id);
      _walk(p.children, p.id);
    }
  }

  void _buildOrder() {
    final index = {
      for (var i = 0; i < _treeOrder.length; i++) _treeOrder[i]: i,
    };
    final indegree = {for (final id in _treeOrder) id: 0};
    final edges = <String, Set<String>>{
      for (final id in _treeOrder) id: <String>{},
    };

    void addEdge(String from, String to) {
      if (edges[from]!.add(to)) indegree[to] = indegree[to]! + 1;
    }

    for (final id in _treeOrder) {
      final parent = _parent[id];
      if (parent != null) addEdge(parent, id);
      final p = _plugins[id]!;
      for (final dep in p.requires.toSet()) {
        if (dep == id) {
          _structuralFailures[id] = 'self dependency';
          continue;
        }
        if (!_plugins.containsKey(dep)) {
          _structuralFailures[id] = 'missing dependency: $dep';
          continue;
        }
        addEdge(dep, id);
      }
    }

    final ready = _treeOrder.where((id) => indegree[id] == 0).toList()
      ..sort((a, b) => index[a]!.compareTo(index[b]!));
    final ordered = <String>[];
    while (ready.isNotEmpty) {
      final id = ready.removeAt(0);
      ordered.add(id);
      final targets = edges[id]!.toList()
        ..sort((a, b) => index[a]!.compareTo(index[b]!));
      for (final next in targets) {
        indegree[next] = indegree[next]! - 1;
        if (indegree[next] == 0) {
          ready.add(next);
          ready.sort((a, b) => index[a]!.compareTo(index[b]!));
        }
      }
    }
    final orderedSet = ordered.toSet();
    for (final id in _treeOrder) {
      if (!orderedSet.contains(id) && !_structuralFailures.containsKey(id)) {
        _structuralFailures[id] = 'dependency cycle or unresolved order';
      }
    }
    _order = List.unmodifiable(ordered);
  }

  // ── 开关与诊断 ─────────────────────────────────────────

  String? parentOf(String pluginId) => _parent[pluginId];
  GridPlugin? plugin(String pluginId) => _plugins[pluginId];
  List<GridPlugin> childrenOf(String pluginId) =>
      List.unmodifiable(_children[pluginId] ?? const []);

  bool enabledFlag(String pluginId) =>
      _overrides[FlagKeys.enabled(pluginId)] ??
      _defaults[FlagKeys.enabled(pluginId)] ??
      true;

  bool isEnabled(String pluginId) => _activeIds.contains(pluginId);

  String? unavailableReason(String pluginId) {
    if (!_plugins.containsKey(pluginId)) return 'unknown plugin';
    final failure = _failures[pluginId];
    if (failure != null) return '$failure';
    if (_blocked[pluginId] != null) return _blocked[pluginId];
    if (_activeIds.contains(pluginId)) return null;
    if (!enabledFlag(pluginId)) return 'disabled by flag';
    String? cur = _parent[pluginId];
    while (cur != null) {
      if (!enabledFlag(cur)) return 'disabled by parent $cur';
      if (_failures.containsKey(cur)) return 'parent unavailable: $cur';
      cur = _parent[cur];
    }
    for (final dep in _plugins[pluginId]!.requires) {
      if (!_activeIds.contains(dep)) return 'requires active dependency $dep';
    }
    return 'inactive';
  }

  bool _optionRaw(String pluginId, String optionId) {
    final p = _plugins[pluginId];
    if (p == null) return false;
    ToggleSpec? spec;
    for (final option in p.options) {
      if (option.id == optionId) {
        spec = option;
        break;
      }
    }
    if (spec == null) throw ArgumentError('插件 $pluginId 没有声明选项 $optionId');
    final key = FlagKeys.option(pluginId, optionId);
    return _overrides[key] ?? _defaults[key] ?? spec.defaultValue;
  }

  bool option(String pluginId, String optionId) {
    if (!_plugins.containsKey(pluginId)) return false;
    if (!_activeIds.contains(pluginId)) return false;
    return _optionRaw(pluginId, optionId);
  }

  bool _optionDuringInstall(String pluginId, String optionId) =>
      _optionRaw(pluginId, optionId);

  void _ensureOpen() {
    if (_closed || _disposed) throw StateError('PluginKernel 已关闭');
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  Future<void> setEnabled(String pluginId, bool value) => _enqueue(() async {
    _ensureOpen();
    if (!_plugins.containsKey(pluginId)) throw ArgumentError('未知插件 $pluginId');
    final next = Map<String, bool>.of(_overrides);
    next[FlagKeys.enabled(pluginId)] = value;
    await _store.write(Map.unmodifiable(next));
    _overrides = next;
    await _reconcile(dirty: const {});
    _notify();
  });

  Future<void> setOption(String pluginId, String optionId, bool value) =>
      _enqueue(() async {
        _ensureOpen();
        final p = _plugins[pluginId];
        if (p == null || !p.options.any((option) => option.id == optionId)) {
          throw ArgumentError('插件 $pluginId 没有声明选项 $optionId');
        }
        final next = Map<String, bool>.of(_overrides);
        next[FlagKeys.option(pluginId, optionId)] = value;
        await _store.write(Map.unmodifiable(next));
        _overrides = next;
        await _reconcile(dirty: {pluginId});
        _notify();
      });

  Future<void> resetOverrides() => _enqueue(() async {
    _ensureOpen();
    const next = <String, bool>{};
    await _store.write(next);
    _overrides = Map.of(next);
    await _reconcile(dirty: _treeOrder.toSet());
    _notify();
  });

  /// 绑定真实设置存储并载入其中覆盖值。
  Future<void> useStore(FlagStore store) => _enqueue(() async {
    _ensureOpen();
    final loaded = Map<String, bool>.of(store.read());
    _store = store;
    _overrides = loaded;
    await _reconcile(dirty: _treeOrder.toSet());
    _notify();
  });

  Future<void> detachStore() => _enqueue(() async {
    _ensureOpen();
    _store = MemoryFlagStore();
    _overrides = <String, bool>{};
    await _reconcile(dirty: _treeOrder.toSet());
    _notify();
  });

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ── 图求解与生命周期协调 ───────────────────────────────

  Map<String, bool> _computeDesired() {
    final desired = <String, bool>{};
    for (final id in _order) {
      var ok = !_structuralFailures.containsKey(id) && enabledFlag(id);
      if (ok) {
        String? cur = _parent[id];
        while (cur != null) {
          if (!enabledFlag(cur) || _structuralFailures.containsKey(cur)) {
            ok = false;
            break;
          }
          cur = _parent[cur];
        }
      }
      if (ok) {
        for (final dep in _plugins[id]!.requires) {
          if (desired[dep] != true) {
            ok = false;
            break;
          }
        }
      }
      desired[id] = ok;
    }
    return desired;
  }

  String? _runtimeDependencyBlock(String id) {
    String? cur = _parent[id];
    while (cur != null) {
      if (!_activeIds.contains(cur)) return 'requires active parent $cur';
      cur = _parent[cur];
    }
    for (final dep in _plugins[id]!.requires) {
      if (!_activeIds.contains(dep)) return 'requires active dependency $dep';
    }
    return null;
  }

  void _mountInitial() {
    _failures
      ..clear()
      ..addAll(_structuralFailures);
    _warnings.clear();
    final desired = _computeDesired();
    for (final id in _order) {
      if (desired[id] != true) continue;
      final block = _runtimeDependencyBlock(id);
      if (block != null) {
        _blocked[id] = block;
        continue;
      }
      final p = _plugins[id]!;
      _installing.add(id);
      try {
        p.install(PluginInstaller._(this, id));
        _installing.remove(id);
        _activeIds.add(id);
      } catch (error) {
        _installing.remove(id);
        _failures[id] = error;
        _removeContributions(id);
        _removeCommands(id);
        unawaited(_runDisposers(id));
      }
    }
  }

  Future<void> _reconcile({required Set<String> dirty}) async {
    _warnings.clear();
    _failures
      ..clear()
      ..addAll(_structuralFailures);
    _blocked.clear();
    final desired = _computeDesired();

    for (final id in _order.reversed) {
      if (_activeIds.contains(id) && desired[id] != true) {
        await _deactivate(id);
      }
    }

    for (final id in _order) {
      if (desired[id] != true) continue;
      final block = _runtimeDependencyBlock(id);
      if (block != null) {
        if (_activeIds.contains(id)) await _deactivate(id);
        _blocked[id] = block;
        continue;
      }
      final wasActive = _activeIds.contains(id);
      if (wasActive && !dirty.contains(id)) continue;

      _removeContributions(id);
      _removeCommands(id);
      await _runDisposers(id);
      _activeIds.remove(id);

      final p = _plugins[id]!;
      _installing.add(id);
      try {
        p.install(PluginInstaller._(this, id));
      } catch (error) {
        _installing.remove(id);
        _failures[id] = error;
        _removeContributions(id);
        _removeCommands(id);
        await _runDisposers(id);
        if (wasActive) {
          try {
            await p.onDisabledAsync();
          } catch (stopError) {
            _warnings.add('onDisabled $id: $stopError');
          }
        }
        continue;
      }
      _installing.remove(id);
      _activeIds.add(id);

      if (!wasActive) {
        try {
          await p.onEnabledAsync();
        } catch (error) {
          _failures[id] = error;
          await _deactivate(id);
        }
      }
    }
  }

  Future<void> _deactivate(String id) async {
    final wasActive = _activeIds.remove(id);
    final p = _plugins[id]!;
    _removeContributions(id);
    _removeCommands(id);
    if (wasActive) {
      try {
        await p.onDisabledAsync();
      } catch (error) {
        _warnings.add('onDisabled $id: $error');
      }
    }
    await _runDisposers(id);
  }

  Future<void> _runDisposers(String id) async {
    final runtime = _runtimes[id];
    if (runtime == null) return;
    final pending = List<FutureOr<void> Function()>.of(
      runtime.disposers.reversed,
    );
    runtime.disposers.clear();
    for (final dispose in pending) {
      try {
        await dispose();
      } catch (error) {
        _warnings.add('dispose $id: $error');
      }
    }
  }

  // ── 贡献、命令、事件与宿主服务 ─────────────────────────

  void _contribute(String pluginId, String slot, Object value) {
    if (!_activeIds.contains(pluginId) && !_installing.contains(pluginId)) {
      throw PluginException(pluginId, 'inactive plugin writes to slot $slot');
    }
    _slots
        .putIfAbsent(slot, () => [])
        .add(_Contribution(pluginId, slot, value));
  }

  void _removeContributions(String pluginId) {
    for (final list in _slots.values) {
      list.removeWhere((contribution) => contribution.pluginId == pluginId);
    }
  }

  void _addDisposer(String pluginId, FutureOr<void> Function() dispose) {
    if (!_activeIds.contains(pluginId) && !_installing.contains(pluginId)) {
      throw PluginException(pluginId, 'inactive plugin registers disposer');
    }
    _runtimes[pluginId]!.disposers.add(dispose);
  }

  void _registerCommand<A, R>(
    String pluginId,
    String id,
    FutureOr<R> Function(A args) handler,
  ) {
    if (!_activeIds.contains(pluginId) && !_installing.contains(pluginId)) {
      throw PluginException(pluginId, 'inactive plugin registers command $id');
    }
    if (id.isEmpty || _commands.containsKey(id)) {
      throw ArgumentError('插件命令 id 为空或重复: $id');
    }
    _commands[id] = _CommandEntry(pluginId, id, (Object? raw) async {
      if (raw is! A) throw ArgumentError('命令 $id 参数类型不匹配');
      return await handler(raw);
    });
  }

  void _removeCommands(String pluginId) {
    _commands.removeWhere((_, entry) => entry.pluginId == pluginId);
  }

  Future<R> invokeCommand<R>(String id, [Object? arguments]) async {
    final entry = _commands[id];
    if (entry == null || !_activeIds.contains(entry.pluginId)) {
      throw StateError('插件命令未激活: $id');
    }
    try {
      final result = await entry.handler(arguments);
      if (result is! R) throw StateError('插件命令 $id 返回值类型不匹配');
      return result;
    } on PluginException {
      rethrow;
    } catch (error) {
      throw PluginException(
        entry.pluginId,
        'command $id failed: $error',
        error,
      );
    }
  }

  void publishEvent(String topic, {Object? payload, String? sourceId}) {
    if (topic.isEmpty) throw ArgumentError('事件主题不得为空');
    if (_closed || _events.isClosed) return;
    _events.add(
      PluginEvent(topic: topic, payload: payload, sourceId: sourceId),
    );
  }

  void _subscribeEvent<T>(
    String pluginId,
    String topic,
    void Function(T payload) handler,
  ) {
    if (!_activeIds.contains(pluginId) && !_installing.contains(pluginId)) {
      throw PluginException(
        pluginId,
        'inactive plugin subscribes event $topic',
      );
    }
    late final StreamSubscription<PluginEvent> subscription;
    subscription = _events.stream.where((event) => event.topic == topic).listen(
      (event) {
        final payload = event.payload;
        if (payload is! T) return;
        try {
          handler(payload);
        } catch (error) {
          _warnings.add('event $topic in $pluginId: $error');
        }
      },
    );
    _runtimes[pluginId]!.disposers.add(subscription.cancel);
  }

  T _service<T extends Object>(String pluginId, String serviceId) {
    if (!_activeIds.contains(pluginId) && !_installing.contains(pluginId)) {
      throw PluginException(
        pluginId,
        'inactive plugin requests service $serviceId',
      );
    }
    final capability = _hostServices.capabilityOf(serviceId);
    if (capability == null) {
      throw PluginException(
        pluginId,
        'host service not registered: $serviceId',
      );
    }
    final declared = _plugins[pluginId]!.permissions.any(
      (permission) => permission.capability == capability,
    );
    if (!declared) {
      throw PluginException(
        pluginId,
        'host service $serviceId needs declared capability ${capability.wireName}',
      );
    }
    final hostGrant = _hostGrants[pluginId];
    if (hostGrant == null || !hostGrant.allows(capability)) {
      throw PluginException(
        pluginId,
        'host capability not granted: ${capability.wireName}',
      );
    }
    final service = _hostServices.resolve<T>(serviceId, pluginId: pluginId);
    if (service == null) {
      throw PluginException(pluginId, 'host service type mismatch: $serviceId');
    }
    return service;
  }

  // ── 只读查询 ───────────────────────────────────────────

  List<_Contribution> _orderedContributions(String slot) {
    final entries = (_slots[slot] ?? const <_Contribution>[])
        .asMap()
        .entries
        .toList();
    final positions = {for (var i = 0; i < _order.length; i++) _order[i]: i};
    entries.sort((left, right) {
      final l = positions[left.value.pluginId] ?? 1 << 30;
      final r = positions[right.value.pluginId] ?? 1 << 30;
      final byPlugin = l.compareTo(r);
      return byPlugin != 0 ? byPlugin : left.key.compareTo(right.key);
    });
    return [for (final entry in entries) entry.value];
  }

  List<T> slot<T extends Object>(String slot) => _orderedContributions(slot)
      .map((contribution) => contribution.value)
      .whereType<T>()
      .toList(growable: false);

  List<T> slotOf<T extends Object>(String slot, String pluginId) =>
      _orderedContributions(slot)
          .where((contribution) => contribution.pluginId == pluginId)
          .map((contribution) => contribution.value)
          .whereType<T>()
          .toList(growable: false);

  Future<void> close() {
    if (_closed) return _tail;
    _closed = true;
    return _enqueue(() async {
      for (final id in _order.reversed.toList()) {
        if (_activeIds.contains(id)) await _deactivate(id);
      }
      _commands.clear();
      if (!_events.isClosed) await _events.close();
      _notify();
    });
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(close());
    super.dispose();
  }
}

// ── 声明式语法糖 ─────────────────────────────────────────

ToggleSpec toggle(
  String id,
  String title, {
  String description = '',
  bool defaultValue = true,
  bool risky = false,
}) => ToggleSpec(
  id,
  title,
  description: description,
  defaultValue: defaultValue,
  risky: risky,
);

typedef PluginInstall = void Function(PluginInstaller installer);

GridPlugin gridModule(
  String id,
  String title, {
  String description = '',
  String group = '',
  PluginFunctionType functionType = PluginFunctionType.unspecified,
  PluginCategory category = PluginCategory.unspecified,
  List<String> requires = const [],
  List<HostPermissionRequest> permissions = const [],
  List<ToggleSpec> options = const [],
  List<GridPlugin> children = const [],
  PluginInstall? install,
  void Function()? onEnabled,
  void Function()? onDisabled,
  FutureOr<void> Function()? onEnabledAsync,
  FutureOr<void> Function()? onDisabledAsync,
}) => _DeclarativePlugin(
  id: id,
  title: title,
  description: description,
  group: group,
  functionType: functionType,
  category: category,
  requires: requires,
  permissions: permissions,
  options: options,
  children: children,
  install: install,
  onEnabled: onEnabled,
  onDisabled: onDisabled,
  onEnabledAsync: onEnabledAsync,
  onDisabledAsync: onDisabledAsync,
);

GridPlugin gridFeature(
  String id,
  String title, {
  String description = '',
  String group = '',
  PluginFunctionType functionType = PluginFunctionType.unspecified,
  PluginCategory category = PluginCategory.unspecified,
  List<String> requires = const [],
  List<HostPermissionRequest> permissions = const [],
  List<ToggleSpec> options = const [],
  List<GridPlugin> children = const [],
  PluginInstall? install,
  void Function()? onEnabled,
  void Function()? onDisabled,
  FutureOr<void> Function()? onEnabledAsync,
  FutureOr<void> Function()? onDisabledAsync,
}) => gridModule(
  id,
  title,
  description: description,
  group: group,
  functionType: functionType,
  category: category,
  requires: requires,
  permissions: permissions,
  options: options,
  children: children,
  install: install,
  onEnabled: onEnabled,
  onDisabled: onDisabled,
  onEnabledAsync: onEnabledAsync,
  onDisabledAsync: onDisabledAsync,
);

class _DeclarativePlugin extends GridPlugin {
  const _DeclarativePlugin({
    required this.id,
    required this.title,
    this.description = '',
    this.group = '',
    this.functionType = PluginFunctionType.unspecified,
    this.category = PluginCategory.unspecified,
    this.requires = const [],
    this.permissions = const [],
    this.options = const [],
    this.children = const [],
    PluginInstall? install,
    void Function()? onEnabled,
    void Function()? onDisabled,
    FutureOr<void> Function()? onEnabledAsync,
    FutureOr<void> Function()? onDisabledAsync,
  }) : _install = install,
       _onEnabled = onEnabled,
       _onDisabled = onDisabled,
       _onEnabledAsync = onEnabledAsync,
       _onDisabledAsync = onDisabledAsync;

  @override
  final String id;
  @override
  final String title;
  @override
  final String description;
  @override
  final String group;
  @override
  final PluginFunctionType functionType;
  @override
  final PluginCategory category;
  @override
  final List<String> requires;
  @override
  final List<HostPermissionRequest> permissions;
  @override
  final List<ToggleSpec> options;
  @override
  final List<GridPlugin> children;
  final PluginInstall? _install;
  final void Function()? _onEnabled;
  final void Function()? _onDisabled;
  final FutureOr<void> Function()? _onEnabledAsync;
  final FutureOr<void> Function()? _onDisabledAsync;

  @override
  void install(PluginInstaller installer) => _install?.call(installer);
  @override
  void onEnabled() => _onEnabled?.call();
  @override
  void onDisabled() => _onDisabled?.call();
  @override
  FutureOr<void> onEnabledAsync() {
    final asyncHook = _onEnabledAsync;
    if (asyncHook != null) return asyncHook();
    _onEnabled?.call();
  }

  @override
  FutureOr<void> onDisabledAsync() {
    final asyncHook = _onDisabledAsync;
    if (asyncHook != null) return asyncHook();
    _onDisabled?.call();
  }
}
