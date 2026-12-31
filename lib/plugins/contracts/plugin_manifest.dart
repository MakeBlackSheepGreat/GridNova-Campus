/// P1 外部声明式插件探针：清单、语义版本与权限声明。
///
/// 该库只处理不可信清单数据，不执行插件提供的代码。P1 冻结后，
/// 字段变更必须提升 schemaVersion，并按 ADR-002 迁移。
library;

import '../plugin_descriptor.dart';
import '../../school/school_profile.dart';
import 'plugin_primitives.dart';

enum PluginCapability {
  networkRequest('network.request'),
  browserSession('browser.session'),

  /// 从应用内浏览器导入统一身份认证会话：只声明导出 Cookie 的精确源，
  /// 不授予任何抓取能力（抓取仍走 `network.request`）。
  importSession('session.import'),
  storagePlugin('storage.plugin'),
  dataRead('data.read'),
  dataWrite('data.write');

  const PluginCapability(this.wireName);
  final String wireName;

  static PluginCapability? fromWire(String value) {
    for (final capability in values) {
      if (capability.wireName == value) return capability;
    }
    return null;
  }
}

class PluginFailure implements Exception {
  const PluginFailure(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'PluginFailure($code): $message';
}

/// 声明式请求的权限范围。网络能力只接受精确 HTTPS 源，不支持通配符。
class PermissionRequest {
  const PermissionRequest({required this.capability, this.origins = const []});

  final PluginCapability capability;
  final List<String> origins;
}

class ExternalPluginManifest {
  const ExternalPluginManifest({
    required this.id,
    required this.name,
    this.description = '',
    this.functionType = PluginFunctionType.unspecified,
    this.category = PluginCategory.unspecified,
    required this.version,
    required this.hostRange,
    required this.license,
    required this.permissions,
    required this.dependencies,
    required this.flowsEntry,
    required this.viewsEntry,
    required this.contributes,
    this.features = const [],
    this.authEntry,
    this.requestBudget,
    this.schemaVersion = 1,
  });

  final int schemaVersion;
  final String id;
  final String name;
  final String description;
  final PluginFunctionType functionType;
  final PluginCategory category;
  final String version;
  final String hostRange;
  final String license;
  final List<PermissionRequest> permissions;
  final List<PluginDependency> dependencies;
  final String flowsEntry;
  final String viewsEntry;
  final List<PluginContribution> contributes;

  /// 插件向用户展示的子功能列表；只影响管理界面展示，不替代宿主权限检查。
  final List<String> features;

  /// 可选：`session.import` 的应用内认证入口（例如带 `service` 参数的统一身份
  /// 认证地址）。学校域名属于校本内容，只能在清单里声明，宿主不内置。
  final String? authEntry;

  /// 可选：页面动作/同步运行的网络请求预算上限（1..200）；缺省由宿主按 16 处理。
  final int? requestBudget;

  static ExternalPluginManifest parse(Object? input) {
    final json = _object(input, 'manifest');
    _onlyKeys(json, const {
      'schemaVersion',
      'id',
      'name',
      'description',
      'functionType',
      'category',
      'version',
      'hostRange',
      'license',
      'permissions',
      'dependencies',
      'entry',
      'contributes',
      'features',
      'authEntry',
      'requestBudget',
    }, 'manifest');
    final rawSchemaVersion = json['schemaVersion'];
    if (rawSchemaVersion != 1 && rawSchemaVersion != 2) {
      throw const PluginFailure(
        'MANIFEST_SCHEMA_UNSUPPORTED',
        '只接受 schemaVersion 1 或 2',
      );
    }
    final schemaVersion = rawSchemaVersion as int;
    final id = _string(json, 'id', 'manifest');
    if (!isValidPluginId(id)) {
      throw const PluginFailure('MANIFEST_ID_INVALID', 'id 须为至少三段的稳定小写标识');
    }
    final name = _string(json, 'name', 'manifest');
    final version = _string(json, 'version', 'manifest');
    if (SemVer.tryParse(version) == null) {
      throw const PluginFailure('MANIFEST_VERSION_INVALID', 'version 须为语义版本');
    }
    final hostRange = _string(json, 'hostRange', 'manifest');
    if (!SemVerRange.isValid(hostRange)) {
      throw const PluginFailure(
        'MANIFEST_HOST_RANGE_INVALID',
        'hostRange 格式无效',
      );
    }
    final license = _string(json, 'license', 'manifest');
    if (name.trim().isEmpty || license.trim().isEmpty) {
      throw const PluginFailure('MANIFEST_INVALID', 'name 与 license 须为非空文本');
    }
    final rawDescription = json['description'];
    if (rawDescription != null &&
        (rawDescription is! String || rawDescription.length > 200)) {
      throw const PluginFailure(
        'MANIFEST_INVALID',
        'description 须为不超过 200 字的文本',
      );
    }
    final rawFunctionType = json['functionType'];
    PluginFunctionType functionType = PluginFunctionType.unspecified;
    if (rawFunctionType != null) {
      if (rawFunctionType is! String) {
        throw const PluginFailure(
          'MANIFEST_DESCRIPTOR_INVALID',
          'functionType 须为文本',
        );
      }
      final parsed = PluginFunctionType.fromWire(rawFunctionType);
      if (parsed == null || parsed == PluginFunctionType.unspecified) {
        throw const PluginFailure('MANIFEST_DESCRIPTOR_INVALID', '未知的插件功能类型');
      }
      functionType = parsed;
    }
    final rawCategory = json['category'];
    PluginCategory category = PluginCategory.unspecified;
    if (rawCategory != null) {
      if (rawCategory is! String) {
        throw const PluginFailure(
          'MANIFEST_DESCRIPTOR_INVALID',
          'category 须为文本',
        );
      }
      final parsed = PluginCategory.fromWire(rawCategory);
      if (parsed == null || parsed == PluginCategory.unspecified) {
        throw const PluginFailure('MANIFEST_DESCRIPTOR_INVALID', '未知的插件所属分类');
      }
      category = parsed;
    }
    final entry = _object(json['entry'], 'manifest.entry');
    _onlyKeys(entry, const {'flows', 'views'}, 'manifest.entry');
    final flowsEntry = _relativeEntry(entry, 'flows');
    final viewsEntry = _relativeEntry(entry, 'views');

    final rawPermissions = json['permissions'];
    if (rawPermissions is! List) {
      throw const PluginFailure('MANIFEST_INVALID', 'permissions 须为数组');
    }
    final permissions = <PermissionRequest>[];
    for (var i = 0; i < rawPermissions.length; i++) {
      final p = _object(rawPermissions[i], 'permissions[$i]');
      _onlyKeys(p, const {'capability', 'origins'}, 'permissions[$i]');
      final capability = PluginCapability.fromWire(
        _string(p, 'capability', 'permissions[$i]'),
      );
      if (capability == null) {
        throw PluginFailure('PERMISSION_UNKNOWN', '未知能力：${p['capability']}');
      }
      final rawOrigins = p['origins'];
      final origins = <String>[];
      if (rawOrigins != null) {
        if (rawOrigins is! List) {
          throw const PluginFailure(
            'PERMISSION_ORIGIN_INVALID',
            'origins 须为数组',
          );
        }
        for (final origin in rawOrigins) {
          if (origin is! String) {
            throw const PluginFailure(
              'PERMISSION_ORIGIN_INVALID',
              'origin 须为文本',
            );
          }
          origins.add(normalizeHttpsOrigin(origin));
        }
      }
      if (capability == PluginCapability.networkRequest ||
          capability == PluginCapability.browserSession ||
          capability == PluginCapability.importSession) {
        if (origins.isEmpty) {
          throw const PluginFailure(
            'PERMISSION_ORIGIN_REQUIRED',
            '网络、浏览器或会话导入权限须声明 HTTPS 源',
          );
        }
      } else if (origins.isNotEmpty) {
        throw const PluginFailure('PERMISSION_ORIGIN_INVALID', '存储或数据权限不声明网络源');
      }
      permissions.add(
        PermissionRequest(
          capability: capability,
          origins: List.unmodifiable(origins),
        ),
      );
    }

    final rawDependencies = json['dependencies'];
    if (rawDependencies is! List) {
      throw const PluginFailure('MANIFEST_INVALID', 'dependencies 须为数组');
    }
    final dependencies = <PluginDependency>[];
    final dependencyIds = <String>{};
    for (var i = 0; i < rawDependencies.length; i++) {
      final dep = PluginDependency.parse(
        rawDependencies[i],
        'dependencies[$i]',
      );
      if (dep.id == id) {
        throw const PluginFailure('MANIFEST_DEPENDENCY_INVALID', '插件不得依赖自身');
      }
      if (!dependencyIds.add(dep.id)) {
        throw const PluginFailure('MANIFEST_DEPENDENCY_INVALID', '依赖 id 重复');
      }
      dependencies.add(dep);
    }

    final rawContributions = json['contributes'];
    if (rawContributions is! List || rawContributions.isEmpty) {
      throw const PluginFailure('MANIFEST_INVALID', 'contributes 须为非空数组');
    }
    final contributions = <PluginContribution>[];
    for (var i = 0; i < rawContributions.length; i++) {
      contributions.add(
        PluginContribution.parse(
          rawContributions[i],
          'contributes[$i]',
          schemaVersion: schemaVersion,
        ),
      );
    }

    final backgroundModes = <String>{};
    var schoolProfiles = 0;
    for (final contribution in contributions) {
      if (contribution.slot == 'school.profile') {
        schoolProfiles++;
        if (schoolProfiles > 1) {
          throw const PluginFailure(
            'MANIFEST_INVALID',
            '同一清单只能声明一份 school.profile',
          );
        }
      }
      if (contribution.slot != 'background.sync') continue;
      if (contribution.id == null) {
        throw const PluginFailure(
          'MANIFEST_INVALID',
          'background.sync 须声明稳定 id',
        );
      }
      if (!backgroundModes.add(contribution.mode ?? 'light')) {
        throw const PluginFailure(
          'MANIFEST_INVALID',
          'background.sync 同一档位只能声明一项',
        );
      }
    }

    final rawFeatures = json['features'];
    final features = <String>[];
    if (rawFeatures != null) {
      if (rawFeatures is! List || rawFeatures.length > 20) {
        throw const PluginFailure(
          'MANIFEST_INVALID',
          'features 须为不超过 20 项的功能名称数组',
        );
      }
      for (final raw in rawFeatures) {
        if (raw is! String) {
          throw const PluginFailure('MANIFEST_INVALID', 'features 每项须为文本');
        }
        final text = raw.trim();
        if (text.isEmpty || text.length > 80) {
          throw const PluginFailure(
            'MANIFEST_INVALID',
            'features 每项须为 1..80 字的功能名称',
          );
        }
        if (!features.contains(text)) features.add(text);
      }
    }

    final authEntry = _authEntry(json['authEntry']);
    final rawBudget = json['requestBudget'];
    int? requestBudget;
    if (rawBudget != null) {
      if (rawBudget is! int || rawBudget < 1 || rawBudget > 200) {
        throw PluginFailure('MANIFEST_INVALID', 'requestBudget 须为 1..200 整数');
      }
      requestBudget = rawBudget;
    }

    return ExternalPluginManifest(
      id: id,
      name: name,
      description: rawDescription as String? ?? '',
      functionType: functionType,
      category: category,
      version: version,
      hostRange: hostRange,
      license: license,
      permissions: List.unmodifiable(permissions),
      dependencies: List.unmodifiable(dependencies),
      flowsEntry: flowsEntry,
      viewsEntry: viewsEntry,
      contributes: List.unmodifiable(contributions),
      features: List.unmodifiable(features),
      authEntry: authEntry,
      requestBudget: requestBudget,
      schemaVersion: schemaVersion,
    );
  }

  bool supportsHost(String hostVersion) {
    final host = SemVer.tryParse(hostVersion);
    if (host == null) return false;
    return SemVerRange.parse(hostRange).allows(host);
  }

  Map<String, Object?> toJson() => {
    'schemaVersion': schemaVersion,
    'id': id,
    'name': name,
    if (description.isNotEmpty) 'description': description,
    'version': version,
    'hostRange': hostRange,
    'license': license,
    'permissions': [
      for (final p in permissions)
        {
          'capability': p.capability.wireName,
          if (p.origins.isNotEmpty) 'origins': p.origins,
        },
    ],
    'dependencies': [for (final d in dependencies) d.toJson()],
    'entry': {'flows': flowsEntry, 'views': viewsEntry},
    'contributes': [for (final c in contributes) c.toJson()],
    if (features.isNotEmpty) 'features': features,
    if (authEntry != null) 'authEntry': authEntry,
    if (requestBudget != null) 'requestBudget': requestBudget,
  };
}

class PluginDependency {
  const PluginDependency({required this.id, required this.range});

  final String id;
  final String range;

  static PluginDependency parse(Object? input, String path) {
    final json = _object(input, path);
    _onlyKeys(json, const {'id', 'range'}, path);
    final id = _string(json, 'id', path);
    if (!isValidPluginId(id)) {
      throw PluginFailure('MANIFEST_DEPENDENCY_INVALID', '$path.id 无效');
    }
    final range = _string(json, 'range', path);
    if (!SemVerRange.isValid(range)) {
      throw PluginFailure('MANIFEST_DEPENDENCY_INVALID', '$path.range 无效');
    }
    return PluginDependency(id: id, range: range);
  }

  Map<String, Object?> toJson() => {'id': id, 'range': range};
}

class PluginContribution {
  const PluginContribution({
    required this.slot,
    this.flow,
    this.view,
    this.id,
    this.label,
    this.icon,
    this.order,
    this.showAppBar = true,
    this.description,
    this.inputSchema,
    this.intervalMinutes,
    this.mode,
    this.maxRequests,
    this.schoolProfile,
  });

  final String slot;
  final String? flow;
  final String? view;

  /// v2 可选：导航/设置等宿主槽位使用的稳定 id、标题、图标与排序。
  final String? id;
  final String? label;
  final String? icon;
  final int? order;
  final bool showAppBar;

  /// v2 可选：AI 工具用途说明与 JSON Schema 输入描述。
  final String? description;
  final Map<String, Object?>? inputSchema;

  /// v2 可选：background.sync 调度间隔（分钟）。
  final int? intervalMinutes;

  /// v2 可选：background.sync 同步档位，`light` 为轻量、`full` 为全量。
  final String? mode;

  /// v2 可选：background.sync 单轮请求预算；缺省由宿主按 8 处理。
  final int? maxRequests;

  /// v2 可选：`school.profile` 的通用档案数据。
  final SchoolProfile? schoolProfile;

  static PluginContribution parse(
    Object? input,
    String path, {
    int schemaVersion = 1,
  }) {
    final json = _object(input, path);
    _onlyKeys(json, const {
      'slot',
      'flow',
      'view',
      'id',
      'label',
      'icon',
      'order',
      'showAppBar',
      'description',
      'inputSchema',
      'intervalMinutes',
      'mode',
      'maxRequests',
      'profile',
    }, path);
    final slot = _string(json, 'slot', path);
    if (!RegExp(r'^[a-z][a-zA-Z0-9]*(\.[a-z][a-zA-Z0-9]*)+$').hasMatch(slot)) {
      throw PluginFailure('MANIFEST_INVALID', '$path.slot 格式无效');
    }
    String? id;
    String? label;
    String? icon;
    int? order;
    var showAppBar = true;
    String? description;
    Map<String, Object?>? inputSchema;
    int? intervalMinutes;
    String? mode;
    int? maxRequests;
    SchoolProfile? schoolProfile;
    if (schemaVersion >= 2) {
      final rawId = json['id'];
      if (rawId != null) {
        if (rawId is! String ||
            !RegExp(r'^[a-z][a-zA-Z0-9_.-]{0,63}$').hasMatch(rawId)) {
          throw PluginFailure('MANIFEST_INVALID', '$path.id 须为稳定小写标识');
        }
        id = rawId;
      }
      final rawLabel = json['label'];
      if (rawLabel != null) {
        if (rawLabel is! String ||
            rawLabel.trim().isEmpty ||
            rawLabel.length > 16) {
          throw PluginFailure('MANIFEST_INVALID', '$path.label 须为 1..16 字文本');
        }
        label = rawLabel;
      }
      final rawIcon = json['icon'];
      if (rawIcon != null) {
        if (rawIcon is! String ||
            !RegExp(r'^[a-z][a-zA-Z0-9]{0,31}$').hasMatch(rawIcon)) {
          throw PluginFailure('MANIFEST_INVALID', '$path.icon 无效');
        }
        icon = rawIcon;
      }
      final rawOrder = json['order'];
      if (rawOrder != null) {
        if (rawOrder is! int || rawOrder < -10000 || rawOrder > 10000) {
          throw PluginFailure('MANIFEST_INVALID', '$path.order 须为整数');
        }
        order = rawOrder;
      }
      final rawShowAppBar = json['showAppBar'];
      if (rawShowAppBar != null) {
        if (rawShowAppBar is! bool) {
          throw PluginFailure('MANIFEST_INVALID', '$path.showAppBar 须为布尔值');
        }
        showAppBar = rawShowAppBar;
      }
      final rawDescription = json['description'];
      if (rawDescription != null) {
        if (rawDescription is! String ||
            rawDescription.trim().isEmpty ||
            rawDescription.length > 200) {
          throw PluginFailure(
            'MANIFEST_INVALID',
            '$path.description 须为 1..200 字文本',
          );
        }
        description = rawDescription;
      }
      final rawSchema = json['inputSchema'];
      if (rawSchema != null) {
        inputSchema = Map.unmodifiable(_object(rawSchema, '$path.inputSchema'));
      }
      final rawInterval = json['intervalMinutes'];
      if (rawInterval != null) {
        if (rawInterval is! int || rawInterval < 1 || rawInterval > 1440) {
          throw PluginFailure(
            'MANIFEST_INVALID',
            '$path.intervalMinutes 须为 1..1440 整数',
          );
        }
        intervalMinutes = rawInterval;
      }
      final rawMode = json['mode'];
      if (rawMode != null) {
        if (slot != 'background.sync') {
          throw PluginFailure(
            'MANIFEST_INVALID',
            '$path.mode 仅 background.sync 支持',
          );
        }
        if (rawMode != 'light' && rawMode != 'full') {
          throw PluginFailure('MANIFEST_INVALID', '$path.mode 须为 light 或 full');
        }
        mode = rawMode as String;
      }
      final rawMaxRequests = json['maxRequests'];
      if (rawMaxRequests != null) {
        if (slot != 'background.sync') {
          throw PluginFailure(
            'MANIFEST_INVALID',
            '$path.maxRequests 仅 background.sync 支持',
          );
        }
        if (rawMaxRequests is! int ||
            rawMaxRequests < 1 ||
            rawMaxRequests > 32) {
          throw PluginFailure(
            'MANIFEST_INVALID',
            '$path.maxRequests 须为 1..32 整数',
          );
        }
        maxRequests = rawMaxRequests;
      }
      final rawProfile = json['profile'];
      if (slot == 'school.profile') {
        if (rawProfile == null) {
          throw PluginFailure(
            'MANIFEST_INVALID',
            '$path.profile 为 school.profile 的必填字段',
          );
        }
        if (json.containsKey('flow') || json.containsKey('view')) {
          throw PluginFailure(
            'MANIFEST_INVALID',
            '$path 的 school.profile 不接受 flow/view',
          );
        }
        schoolProfile = SchoolProfile.fromJson(rawProfile, '$path.profile');
      } else if (rawProfile != null) {
        throw PluginFailure(
          'MANIFEST_INVALID',
          '$path.profile 仅 school.profile 支持',
        );
      }
    }
    if (slot == 'school.profile' && schemaVersion < 2) {
      throw const PluginFailure(
        'MANIFEST_SCHEMA_UNSUPPORTED',
        'school.profile 需要 schemaVersion 2',
      );
    }
    if (slot != 'school.profile') {
      if (json['flow'] == null || json['view'] == null) {
        throw PluginFailure(
          'MANIFEST_INVALID',
          '$path.flow 与 view 为非档案贡献的必填字段',
        );
      }
    }
    return PluginContribution(
      slot: slot,
      flow: slot == 'school.profile' ? null : _string(json, 'flow', path),
      view: slot == 'school.profile' ? null : _string(json, 'view', path),
      id: id,
      label: label,
      icon: icon,
      order: order,
      showAppBar: showAppBar,
      description: description,
      inputSchema: inputSchema,
      intervalMinutes: intervalMinutes,
      mode: mode,
      maxRequests: maxRequests,
      schoolProfile: schoolProfile,
    );
  }

  Map<String, Object?> toJson() => {
    'slot': slot,
    if (flow != null) 'flow': flow,
    if (view != null) 'view': view,
    if (id != null) 'id': id,
    if (label != null) 'label': label,
    if (icon != null) 'icon': icon,
    if (order != null) 'order': order,
    if (!showAppBar) 'showAppBar': false,
    if (description != null) 'description': description,
    if (inputSchema != null) 'inputSchema': inputSchema,
    if (intervalMinutes != null) 'intervalMinutes': intervalMinutes,
    if (mode != null) 'mode': mode,
    if (maxRequests != null) 'maxRequests': maxRequests,
    if (schoolProfile != null) 'profile': schoolProfile!.toJson(),
  };
}

/// 用户明确授予宿主代理的能力。探针不在清单内自动授予权限。
class PluginGrant {
  PluginGrant._(this.capabilities, this.origins);

  final Set<PluginCapability> capabilities;
  final Map<PluginCapability, Set<String>> origins;

  factory PluginGrant.fromApproved(
    PluginCapability capability,
    Iterable<String> origins,
  ) {
    return PluginGrant._(
      {capability},
      {capability: origins.map(normalizeHttpsOrigin).toSet()},
    );
  }

  /// 宿主在向用户展示清单权限并取得确认后授予该清单请求的全部能力。
  /// 调用方负责记录/展示用户确认；插件自身不能调用此构造。
  factory PluginGrant.fromManifestApproved(ExternalPluginManifest manifest) =>
      PluginGrant.fromApprovedPermissions(manifest.permissions);

  /// 按已确认的权限请求构造授权，只授予这些能力及其精确源。
  factory PluginGrant.fromApprovedPermissions(
    Iterable<PermissionRequest> requests,
  ) {
    final capabilities = <PluginCapability>{};
    final origins = <PluginCapability, Set<String>>{};
    for (final request in requests) {
      capabilities.add(request.capability);
      if (request.origins.isNotEmpty) {
        origins
            .putIfAbsent(request.capability, () => <String>{})
            .addAll(request.origins.map(normalizeHttpsOrigin));
      }
    }
    return PluginGrant._(capabilities, origins);
  }

  /// 仅用于合成夹具的一键授权；正式市场须展示清单后由用户逐项确认。
  factory PluginGrant.allRequestedForFixture(ExternalPluginManifest manifest) =>
      PluginGrant.fromApprovedPermissions(manifest.permissions);

  bool allows(PluginCapability capability, String origin) =>
      capabilities.contains(capability) &&
      (origins[capability]?.contains(origin) ?? false);
}

/// 仅解析精确的 HTTPS 源；用户信息、路径、查询、片段和通配符均被清退。
String normalizeHttpsOrigin(String raw) {
  final uri = Uri.tryParse(raw);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      (uri.path.isNotEmpty && uri.path != '/') ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.host.contains('*')) {
    throw const PluginFailure(
      'PERMISSION_ORIGIN_INVALID',
      '权限源须为不带路径或通配符的 HTTPS 源',
    );
  }
  final port = uri.port == 443 ? '' : ':${uri.port}';
  return 'https://${uri.host.toLowerCase()}$port';
}

String originOf(Uri uri) {
  if (uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
    throw const PluginFailure(
      'TRANSPORT_UNSAFE_URL',
      '宿主网络代理只接受无用户信息的 HTTPS 地址',
    );
  }
  final port = uri.port == 443 ? '' : ':${uri.port}';
  return 'https://${uri.host.toLowerCase()}$port';
}

class SemVer implements Comparable<SemVer> {
  const SemVer(this.major, this.minor, this.patch);
  final int major;
  final int minor;
  final int patch;

  static final RegExp _pattern = RegExp(
    r'^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$',
  );

  static SemVer? tryParse(String text) {
    final match = _pattern.firstMatch(text);
    if (match == null) return null;
    return SemVer(
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
    );
  }

  static SemVer parse(String text) {
    final version = tryParse(text);
    if (version == null) {
      throw PluginFailure('MANIFEST_HOST_RANGE_INVALID', '$text 不是有效版本');
    }
    return version;
  }

  @override
  int compareTo(SemVer other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  bool operator <(SemVer other) => compareTo(other) < 0;
  bool operator <=(SemVer other) => compareTo(other) <= 0;
  bool operator >(SemVer other) => compareTo(other) > 0;
  bool operator >=(SemVer other) => compareTo(other) >= 0;
}

/// v1 支持的宿主范围：空格分隔比较子，或单个 ^ / ~ 范围。
class SemVerRange {
  const SemVerRange._(this._tests);
  final List<bool Function(SemVer)> _tests;

  static bool isValid(String text) {
    try {
      parse(text);
      return true;
    } on PluginFailure {
      return false;
    }
  }

  static SemVerRange parse(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw const PluginFailure('MANIFEST_HOST_RANGE_INVALID', '范围为空');
    }
    final tests = <bool Function(SemVer)>[];
    if (trimmed.startsWith('^') || trimmed.startsWith('~')) {
      final upperMode = trimmed[0];
      final base = SemVer.parse(trimmed.substring(1));
      tests.add((v) => v >= base);
      if (upperMode == '^') {
        final upper = base.major > 0
            ? SemVer(base.major + 1, 0, 0)
            : base.minor > 0
            ? SemVer(0, base.minor + 1, 0)
            : SemVer(0, 0, base.patch + 1);
        tests.add((v) => v < upper);
      } else {
        tests.add((v) => v < SemVer(base.major, base.minor + 1, 0));
      }
    } else {
      for (final part in trimmed.split(RegExp(r'\s+'))) {
        final match = RegExp(r'^(>=|<=|>|<|=)?(.+)$').firstMatch(part);
        if (match == null) {
          throw const PluginFailure('MANIFEST_HOST_RANGE_INVALID', '范围片段无效');
        }
        final base = SemVer.parse(match[2]!);
        tests.add(switch (match[1] ?? '=') {
          '>=' => (v) => v >= base,
          '<=' => (v) => v <= base,
          '>' => (v) => v > base,
          '<' => (v) => v < base,
          _ => (v) => v.compareTo(base) == 0,
        });
      }
    }
    return SemVerRange._(List.unmodifiable(tests));
  }

  bool allows(SemVer version) => _tests.every((test) => test(version));
}

Map<String, Object?> _object(Object? input, String path) {
  if (input is Map<String, Object?>) return input;
  if (input is Map) {
    return input.map((key, value) => MapEntry(key.toString(), value));
  }
  throw PluginFailure('MANIFEST_INVALID', '$path 须为对象');
}

String _string(Map<String, Object?> json, String key, String path) {
  final value = json[key];
  if (value is String && value.isNotEmpty) return value;
  throw PluginFailure('MANIFEST_INVALID', '$path.$key 须为非空文本');
}

String _relativeEntry(Map<String, Object?> entry, String key) {
  final value = _string(entry, key, 'manifest.entry');
  if (!isValidPluginEntryName(value)) {
    throw const PluginFailure('MANIFEST_ENTRY_INVALID', '入口仅可为包内相对 JSON 文件');
  }
  return value;
}

/// 认证入口：校本统一身份认证的完整 HTTPS 地址（可带路径与 `service` 参数）。
///
/// 只接受 HTTPS、不带用户信息与片段；宿主不为它做域名白名单——入口打到哪里由
/// 用户当场看见的内置浏览器地址栏决定，导入的 Cookie 仍受 `session.import` 的
/// 精确源约束。
String? _authEntry(Object? input) {
  if (input == null) return null;
  if (input is! String || input.trim().isEmpty || input.length > 2048) {
    throw const PluginFailure(
      'MANIFEST_AUTH_ENTRY_INVALID',
      'authEntry 须为不超过 2048 字的 HTTPS 地址',
    );
  }
  final uri = Uri.tryParse(input.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment ||
      uri.host.contains('*')) {
    throw const PluginFailure(
      'MANIFEST_AUTH_ENTRY_INVALID',
      'authEntry 须为不带用户信息与片段的 HTTPS 地址',
    );
  }
  return uri.toString();
}

void _onlyKeys(Map<String, Object?> json, Set<String> allowed, String path) {
  final unknown = onlyKeys(json, allowed);
  if (unknown.isNotEmpty) {
    throw PluginFailure(
      'MANIFEST_INVALID',
      '$path 含未知字段：${unknown.join(', ')}',
    );
  }
}

Map<String, Object?> decodeJsonObject(String source, String path, String code) {
  try {
    // 契约层原语判定失败时抛 PluginContractException，这里只做一行异常适配。
    return decodeStrictJson(source, code: code, message: '$path 须为有效 JSON 对象');
  } on PluginContractException catch (error) {
    throw PluginFailure(error.code, error.message);
  }
}
