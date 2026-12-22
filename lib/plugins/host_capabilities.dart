/// 内置插件的能力声明、宿主授权与类型化服务目录。
///
/// 声明只是最小权限清单；插件调用服务时由内核核对“已声明且已授权”。
/// 插件无法向目录注册或替换宿主服务。
library;

enum HostCapability {
  storageNamespace('storage.namespace'),
  networkRequest('network.request'),
  browserSession('browser.session'),
  localNotifications('notifications.local');

  const HostCapability(this.wireName);
  final String wireName;
}

class HostPermissionRequest {
  const HostPermissionRequest(this.capability, {this.origins = const []});

  final HostCapability capability;
  final List<String> origins;
}

/// 用户/宿主已批准的权限集合。空集合即无能力。
class HostGrant {
  const HostGrant._(this._capabilities, this._origins);

  factory HostGrant.fromApproved(Iterable<HostPermissionRequest> requests) {
    final capabilities = <HostCapability>{};
    final origins = <HostCapability, Set<String>>{};
    for (final request in requests) {
      capabilities.add(request.capability);
      if (request.origins.isNotEmpty) {
        origins
            .putIfAbsent(request.capability, () => <String>{})
            .addAll(request.origins);
      }
    }
    return HostGrant._(capabilities, origins);
  }

  static const HostGrant none = HostGrant._(<HostCapability>{}, {});

  final Set<HostCapability> _capabilities;
  final Map<HostCapability, Set<String>> _origins;

  bool allows(HostCapability capability, {String? origin}) {
    if (!_capabilities.contains(capability)) return false;
    if (origin == null) return true;
    return _origins[capability]?.contains(origin) ?? false;
  }

  /// 供宿主网络/浏览器代理在执行每个请求前核对的已批准源集合。
  Set<String> approvedOrigins(HostCapability capability) =>
      Set.unmodifiable(_origins[capability] ?? const <String>{});
}

class _HostServiceEntry {
  const _HostServiceEntry(this.instance, this.capability, this.scope);
  final Object instance;
  final HostCapability capability;
  final Object? Function(String pluginId)? scope;
}

/// 由应用装配层创建并注入内核的宿主服务目录。
class HostServiceRegistry {
  final Map<String, _HostServiceEntry> _entries = {};

  void provide<T extends Object>(
    String serviceId,
    T instance, {
    required HostCapability capability,
    T Function(String pluginId)? scopeFor,
  }) {
    if (serviceId.isEmpty || _entries.containsKey(serviceId)) {
      throw ArgumentError('宿主服务 id 为空或重复: $serviceId');
    }
    _entries[serviceId] = _HostServiceEntry(
      instance,
      capability,
      scopeFor == null ? null : (pluginId) => scopeFor(pluginId),
    );
  }

  HostCapability? capabilityOf(String serviceId) =>
      _entries[serviceId]?.capability;

  /// 有 scopeFor 时，每个插件获得独立的绑定对象（例如自己的存储命名空间）。
  T? resolve<T extends Object>(String serviceId, {String? pluginId}) {
    final entry = _entries[serviceId];
    if (entry == null) return null;
    final Object? instance = entry.scope != null && pluginId != null
        ? entry.scope!(pluginId)
        : entry.instance;
    return instance is T ? instance : null;
  }

  T? lookup<T extends Object>(String serviceId, HostCapability capability) {
    final entry = _entries[serviceId];
    if (entry == null || entry.capability != capability) return null;
    final instance = entry.instance;
    return instance is T ? instance : null;
  }
}
