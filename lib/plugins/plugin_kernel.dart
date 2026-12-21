/// 格新校园插件内核（Phase 0）。
///
/// 主干树 + 插件节点 + 两级开关（节点启用 / 节点内功能选项）。
/// 纯 Dart/Flutter foundation，不依赖具体业务与 UI。
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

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

  /// 在所属插件内唯一。
  final String id;
  final String title;
  final String description;
  final bool defaultValue;

  /// 关闭可能造成数据不可见/需要重启等，UI 上应加重提示。
  final bool risky;
}

/// 一个插件节点：可以是主干（大插件），也可以是它下面的小功能。
///
/// 约定：
/// - [id] 全局唯一且稳定，会写入用户设置，发布后不改名。
/// - 大插件与小插件是同一套接口，[children] 只是嵌套。
/// - [install] 只做声明式注册（向槽位贡献内容、注册命令/迁移），
///   必须轻量、幂等、可重复调用；重资源放在 onEnabled/onDisabled。
abstract class GridPlugin {
  const GridPlugin();

  String get id;
  String get title;
  String get description => '';
  String get group => '';
  List<String> get requires => const [];

  /// 这个插件自己的选项开关（大插件里的小开关）。
  List<ToggleSpec> get options => const [];

  List<GridPlugin> get children => const [];

  /// 启用时调用，可向 [PluginInstaller] 注册贡献。
  void install(PluginInstaller installer) {}

  /// 从关闭 -> 开启时调用（首次挂载不调用），用于订阅、定时器等。
  void onEnabled() {}

  /// 从开启 -> 关闭 / 内核销毁时调用。
  void onDisabled() {}
}

/// 槽位命名常量：主干定义扩展点，插件只往槽位里放东西。
abstract final class Slots {
  static const navTab = 'ui.nav.tab'; // 底部/侧边导航
  static const route = 'ui.route'; // 命名路由
  static const settingsSection = 'ui.settings.section'; // 设置页分组
  static const homeCard = 'ui.home.card'; // 首页卡片
  static const timetableOverlay = 'ui.timetable.overlay'; // 课表叠层
  static const aiTool = 'ai.tool'; // AI 可调用工具
  static const syncStep = 'sync.step'; // 同步流程步骤
  static const migration = 'data.migration'; // 数据迁移
  static const startupTask = 'lifecycle.startup'; // 启动任务
  static const platformAction = 'platform.action'; // 平台原生能力
}

/// 安装期句柄。只允许声明贡献；生命周期回调放到插件上。
class PluginInstaller {
  PluginInstaller._(this._kernel, this.pluginId);

  final PluginKernel _kernel;
  final String pluginId;

  /// 向槽位贡献一个值。重建/停用该插件时自动移除。
  void contribute<T extends Object>(String slot, T value) {
    _kernel._contribute(pluginId, slot, value);
  }

  /// 读取本插件某个选项的当前有效值。
  bool option(String optionId) => _kernel.option(pluginId, optionId);

  /// 注册任意清理函数（重复安装时会被调用）。
  void onDispose(void Function() dispose) {
    _kernel._disposables.add(dispose);
  }
}

class PluginException implements Exception {
  PluginException(this.pluginId, this.message, [this.cause]);
  final String pluginId;
  final String message;
  final Object? cause;
  @override
  String toString() => 'PluginException($pluginId): $message';
}

/// 开关持久化。业务侧可用保险库/SharedPreferences 实现。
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

class _Contribution {
  _Contribution(this.pluginId, this.slot, this.value);
  final String pluginId;
  final String slot;
  final Object value;
}

/// 内核：持有主干树、解析有效开关、挂载贡献、隔离故障。
class PluginKernel extends ChangeNotifier {
  PluginKernel({
    required List<GridPlugin> roots,
    FlagStore? store,
  })  : _roots = List.unmodifiable(roots),
        _store = store ?? MemoryFlagStore() {
    _walk(_roots, null);
    _overrides = Map.of(_store.read());
    _mountAll();
  }

  final List<GridPlugin> _roots;
  final FlagStore _store;
  late Map<String, bool> _overrides;

  final Map<String, GridPlugin> _plugins = {};
  final Map<String, String?> _parent = {};
  final Map<String, List<GridPlugin>> _children = {};
  final Map<String, Object> _failures = {};
  final Map<String, List<_Contribution>> _slots = {};
  final List<void Function()> _disposables = [];
  final List<String> _warnings = [];
  final Set<String> _installed = {};
  bool _disposed = false;

  List<GridPlugin> get roots => _roots;
  Map<String, Object> get failures => Map.unmodifiable(_failures);
  List<String> get warnings => List.unmodifiable(_warnings);

  void _walk(List<GridPlugin> list, String? parentId) {
    for (final p in list) {
      if (_plugins.containsKey(p.id)) {
        throw ArgumentError('插件 id 重复: ${p.id}');
      }
      _plugins[p.id] = p;
      _parent[p.id] = parentId;
      _children[p.id] = p.children;
      _walk(p.children, p.id);
    }
  }

  // ── 开关解析 ────────────────────────────────────────────

  String? parentOf(String pluginId) => _parent[pluginId];
  GridPlugin? plugin(String pluginId) => _plugins[pluginId];
  List<GridPlugin> childrenOf(String pluginId) =>
      List.unmodifiable(_children[pluginId] ?? const []);

  /// 节点自身的显式开关（未配置时默认 true）。
  bool enabledFlag(String pluginId) =>
      _overrides[FlagKeys.enabled(pluginId)] ?? true;

  /// 祖先链全部启用、自身未被关闭、依赖全部有效 → 节点有效。
  bool isEnabled(String pluginId) {
    final p = _plugins[pluginId];
    if (p == null) return false;
    if (_failures.containsKey(pluginId)) return false;
    String? cur = pluginId;
    while (cur != null) {
      if (!enabledFlag(cur)) return false;
      cur = _parent[cur];
    }
    for (final dep in p.requires) {
      if (!isEnabled(dep)) return false;
    }
    return true;
  }

  /// 选项的有效值：节点未启用时恒为 false；否则取用户覆盖值或声明默认值。
  bool option(String pluginId, String optionId) {
    final p = _plugins[pluginId];
    if (p == null) return false;
    ToggleSpec? spec;
    for (final o in p.options) {
      if (o.id == optionId) {
        spec = o;
        break;
      }
    }
    if (spec == null) {
      throw ArgumentError('插件 $pluginId 没有声明选项 $optionId');
    }
    if (!isEnabled(pluginId)) return false;
    return _overrides[FlagKeys.option(pluginId, optionId)] ?? spec.defaultValue;
  }

  Future<void> setEnabled(String pluginId, bool value) async {
    if (!_plugins.containsKey(pluginId)) {
      throw ArgumentError('未知插件 $pluginId');
    }
    _overrides[FlagKeys.enabled(pluginId)] = value;
    await _commit();
  }

  Future<void> setOption(String pluginId, String optionId, bool value) async {
    final p = _plugins[pluginId];
    if (p == null || !p.options.any((o) => o.id == optionId)) {
      throw ArgumentError('插件 $pluginId 没有声明选项 $optionId');
    }
    _overrides[FlagKeys.option(pluginId, optionId)] = value;
    await _commit();
  }

  Future<void> resetOverrides() async {
    _overrides = {};
    await _commit();
  }

  Future<void> _commit() async {
    await _store.write(_overrides);
    _remount();
    if (!_disposed) notifyListeners();
  }

  // ── 挂载与贡献 ──────────────────────────────────────────

  void _contribute(String pluginId, String slot, Object value) {
    _slots.putIfAbsent(slot, () => []).add(_Contribution(pluginId, slot, value));
  }

  void _mountAll() {
    _failures.clear();
    _slots.clear();
    _warnings.clear();
    final stale = List.of(_disposables);
    _disposables.clear();
    for (final d in stale) {
      try {
        d();
      } catch (e) {
        _warnings.add('dispose: $e');
      }
    }
    _installed.clear();
    for (final p in _plugins.values.toList()) {
      for (final dep in p.requires) {
        if (!_plugins.containsKey(dep)) {
          _failures[p.id] = 'requires unknown plugin $dep';
        }
      }
      if (!isEnabled(p.id)) continue;
      _mountOne(p);
    }
  }

  void _mountOne(GridPlugin p) {
    try {
      p.install(PluginInstaller._(this, p.id));
      _installed.add(p.id);
    } catch (e) {
      _failures[p.id] = e;
      for (final list in _slots.values) {
        list.removeWhere((c) => c.pluginId == p.id);
      }
    }
  }

  void _remount() {
    final before = Set.of(_installed);
    _mountAll();
    for (final p in _plugins.values) {
      final now = _installed.contains(p.id);
      final had = before.contains(p.id);
      if (now && !had) {
        try {
          p.onEnabled();
        } catch (e) {
          _warnings.add('onEnabled ${p.id}: $e');
        }
      } else if (!now && had) {
        try {
          p.onDisabled();
        } catch (e) {
          _warnings.add('onDisabled ${p.id}: $e');
        }
      }
    }
  }

  /// 读取某个槽位的全部贡献（按插件注册顺序）。
  List<T> slot<T extends Object>(String slot) =>
      (_slots[slot] ?? const <_Contribution>[])
          .map((c) => c.value)
          .whereType<T>()
          .toList(growable: false);

  /// 某插件对某槽位贡献的值（按模块过滤用）。
  List<T> slotOf<T extends Object>(String slot, String pluginId) =>
      (_slots[slot] ?? const <_Contribution>[])
          .where((c) => c.pluginId == pluginId)
          .map((c) => c.value)
          .whereType<T>()
          .toList(growable: false);

  @override
  void dispose() {
    _disposed = true;
    final stale = List.of(_disposables);
    _disposables.clear();
    for (final d in stale) {
      try {
        d();
      } catch (_) {}
    }
    for (final id in _installed) {
      try {
        _plugins[id]?.onDisabled();
      } catch (_) {}
    }
    super.dispose();
  }
}

// ── 声明式语法糖 ─────────────────────────────────────────

/// 选项开关声明糖。
ToggleSpec toggle(
  String id,
  String title, {
  String description = '',
  bool defaultValue = true,
  bool risky = false,
}) =>
    ToggleSpec(id, title,
        description: description, defaultValue: defaultValue, risky: risky);

/// 安装闭包类型。
typedef PluginInstall = void Function(PluginInstaller installer);

/// 大插件 / 小插件的统一声明糖。
GridPlugin gridModule(
  String id,
  String title, {
  String description = '',
  String group = '',
  List<String> requires = const [],
  List<ToggleSpec> options = const [],
  List<GridPlugin> children = const [],
  PluginInstall? install,
  void Function()? onEnabled,
  void Function()? onDisabled,
}) =>
    _DeclarativePlugin(
      id: id,
      title: title,
      description: description,
      group: group,
      requires: requires,
      options: options,
      children: children,
      install: install,
      onEnabled: onEnabled,
      onDisabled: onDisabled,
    );

GridPlugin gridFeature(
  String id,
  String title, {
  String description = '',
  String group = '',
  List<String> requires = const [],
  List<ToggleSpec> options = const [],
  List<GridPlugin> children = const [],
  PluginInstall? install,
  void Function()? onEnabled,
  void Function()? onDisabled,
}) =>
    gridModule(
      id,
      title,
      description: description,
      group: group,
      requires: requires,
      options: options,
      children: children,
      install: install,
      onEnabled: onEnabled,
      onDisabled: onDisabled,
    );

class _DeclarativePlugin extends GridPlugin {
  const _DeclarativePlugin({
    required this.id,
    required this.title,
    this.description = '',
    this.group = '',
    this.requires = const [],
    this.options = const [],
    this.children = const [],
    PluginInstall? install,
    void Function()? onEnabled,
    void Function()? onDisabled,
  })  : _install = install,
        _onEnabled = onEnabled,
        _onDisabled = onDisabled;

  @override
  final String id;
  @override
  final String title;
  @override
  final String description;
  @override
  final String group;
  @override
  final List<String> requires;
  @override
  final List<ToggleSpec> options;
  @override
  final List<GridPlugin> children;
  final PluginInstall? _install;
  final void Function()? _onEnabled;
  final void Function()? _onDisabled;

  @override
  void install(PluginInstaller installer) => _install?.call(installer);
  @override
  void onEnabled() => _onEnabled?.call();
  @override
  void onDisabled() => _onDisabled?.call();
}
