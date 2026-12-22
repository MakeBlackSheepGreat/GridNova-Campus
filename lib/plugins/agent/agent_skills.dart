/// 内置 Agent skills 与 JSON 结构化资产加载器。
///
/// 所有技能都由宿主只读资源提供，不来自模型输出、网页或用户可编辑目录；
/// 技能只声明允许的工具与输出 schema，不能绕过宿主安全管线或插件权限。
library;

import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;

class AgentSkillException implements Exception {
  const AgentSkillException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => 'AgentSkillException($code): $message';
}

class AgentSkillDefinition {
  const AgentSkillDefinition({
    required this.id,
    required this.version,
    required this.title,
    required this.summary,
    required this.taskPreset,
    required this.allowedTools,
    required this.outputSchema,
    required this.templates,
    required this.instructions,
  });

  final String id;
  final String version;
  final String title;
  final String summary;
  final String taskPreset;
  final List<String> allowedTools;
  final String outputSchema;
  final List<String> templates;
  final List<String> instructions;

  factory AgentSkillDefinition.fromJson(Map<String, dynamic> json) {
    if (json['schemaVersion'] != 1) {
      throw const AgentSkillException(
        'SKILL_SCHEMA_UNSUPPORTED',
        '只接受 skills schemaVersion 1',
      );
    }
    String text(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        throw AgentSkillException('SKILL_INVALID', '技能缺少 $key');
      }
      return value.trim();
    }

    List<String> strings(String key, {bool allowEmpty = false}) {
      final value = json[key];
      if (value == null && allowEmpty) return const [];
      if (value is! List || (!allowEmpty && value.isEmpty)) {
        throw AgentSkillException('SKILL_INVALID', '技能 $key 须为非空字符串数组');
      }
      final out = <String>[];
      for (final item in value) {
        if (item is! String || item.trim().isEmpty) {
          throw AgentSkillException('SKILL_INVALID', '技能 $key 含非法项');
        }
        out.add(item.trim());
      }
      return List.unmodifiable(out);
    }

    final id = text('id');
    if (!RegExp(r'^[a-z][a-z0-9_]{1,31}$').hasMatch(id)) {
      throw const AgentSkillException('SKILL_INVALID', '技能 id 格式无效');
    }
    final outputSchema = text('outputSchema');
    if (!_assetPathPattern.hasMatch(outputSchema)) {
      throw const AgentSkillException('SKILL_INVALID', 'outputSchema 路径无效');
    }
    final templates = strings('templates', allowEmpty: true);
    for (final path in templates) {
      if (!_assetPathPattern.hasMatch(path)) {
        throw const AgentSkillException('SKILL_INVALID', 'template 路径无效');
      }
    }
    return AgentSkillDefinition(
      id: id,
      version: text('version'),
      title: text('title'),
      summary: text('summary'),
      taskPreset: text('taskPreset'),
      allowedTools: strings('allowedTools'),
      outputSchema: outputSchema,
      templates: templates,
      instructions: strings('instructions'),
    );
  }
}

final RegExp _assetPathPattern = RegExp(
  r'^assets/agent/[a-zA-Z0-9_./-]+\.json$',
);

abstract final class BuiltinAgentAssets {
  static const Map<String, String> skillPaths = {
    'plugin_author': 'assets/agent/skills/plugin_author.json',
    'plugin_install': 'assets/agent/skills/plugin_install.json',
    'campus_actions': 'assets/agent/skills/campus_actions.json',
  };

  static const List<String> schemaPaths = [
    'assets/agent/schemas/plugin_manifest.schema.json',
    'assets/agent/schemas/plugin_flows.schema.json',
    'assets/agent/schemas/plugin_views.schema.json',
    'assets/agent/schemas/plugin_proposal.schema.json',
    'assets/agent/schemas/agent_action.schema.json',
    'assets/agent/schemas/agent_action_response.schema.json',
    'assets/agent/templates/school_plugin.template.json',
  ];

  static Future<String> _loadText(String path, AssetBundle? bundle) async {
    try {
      return await (bundle ?? rootBundle).loadString(path);
    } catch (_) {
      throw AgentSkillException(
        'SKILL_ASSET_MISSING',
        '内置 Agent 资产读取失败: $path',
      );
    }
  }

  static Future<AgentSkillDefinition> loadSkill(
    String id, {
    AssetBundle? bundle,
  }) async {
    final path = skillPaths[id];
    if (path == null) {
      throw const AgentSkillException('SKILL_NOT_FOUND', '未注册的内置技能');
    }
    final source = await _loadText(path, bundle);
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } catch (_) {
      throw AgentSkillException('SKILL_INVALID_JSON', '技能文件不是有效 JSON: $path');
    }
    if (decoded is! Map) {
      throw AgentSkillException('SKILL_INVALID', '技能文件顶层须为对象: $path');
    }
    final skill = AgentSkillDefinition.fromJson(
      decoded.cast<String, dynamic>(),
    );
    if (skill.id != id) {
      throw const AgentSkillException('SKILL_ID_MISMATCH', '技能文件名与 id 不一致');
    }
    return skill;
  }

  static Future<List<AgentSkillDefinition>> loadSkills({
    AssetBundle? bundle,
  }) async {
    final result = <AgentSkillDefinition>[];
    for (final id in skillPaths.keys) {
      result.add(await loadSkill(id, bundle: bundle));
    }
    return List.unmodifiable(result);
  }

  static Future<String> loadJsonAsset(
    String path, {
    AssetBundle? bundle,
  }) async {
    if (!schemaPaths.contains(path)) {
      throw const AgentSkillException(
        'SKILL_ASSET_NOT_REGISTERED',
        '资产不在宿主白名单中',
      );
    }
    final source = await _loadText(path, bundle);
    try {
      jsonDecode(source);
    } catch (_) {
      throw AgentSkillException('SKILL_ASSET_INVALID', '内置资产不是有效 JSON: $path');
    }
    return source;
  }

  /// 校验全部技能引用、schema 与模板都可读且为合法 JSON；供启动门禁/测试使用。
  static Future<List<AgentSkillDefinition>> validateCatalog({
    AssetBundle? bundle,
  }) async {
    final skills = await loadSkills(bundle: bundle);
    final requiredAssets = <String>{
      for (final skill in skills) ...[skill.outputSchema, ...skill.templates],
      ...schemaPaths,
    };
    for (final path in requiredAssets) {
      if (!schemaPaths.contains(path)) {
        throw AgentSkillException(
          'SKILL_ASSET_NOT_REGISTERED',
          '技能引用未注册资产: $path',
        );
      }
      await loadJsonAsset(path, bundle: bundle);
    }
    return skills;
  }
}
