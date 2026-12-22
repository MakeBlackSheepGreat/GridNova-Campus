part of 'plugin_kernel.dart';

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
