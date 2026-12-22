part of 'plugin_kernel.dart';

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
