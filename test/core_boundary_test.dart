import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/agent_actions.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/marketplace/marketplace_discovery.dart';
import 'package:gridnova_campus/plugins/plugin_kernel.dart';
import 'package:gridnova_campus/plugins/ui_contracts.dart';

void main() {
  test('默认插件树不注册旧校本模块、默认市场为空且无校本槽位贡献', () {
    expect(appPlugins.plugin('swustLegacy'), isNull);
    expect(implementedPluginIds.contains('swustLegacy'), isFalse);
    expect(
      appPlugins.slot<NavTabContribution>(Slots.navTab).map((tab) => tab.id),
      isNot(anyOf(contains('academics'), contains('hub'))),
    );
    expect(
      appPlugins
          .slot<SettingsSectionContribution>(Slots.settingsSection)
          .whereType<SettingsSectionContribution>()
          .map((section) => section.id)
          .toSet()
          .intersection(const {'swustLegacy'}),
      isEmpty,
    );
    expect(
      appPlugins
          .slot<AgentActionSpec>(Slots.aiTool)
          .where((action) => action.ownerPluginId == 'swustLegacy'),
      isEmpty,
    );
    expect(PluginMarketplaceConfig.defaults.repositories, isEmpty);
    final legacyDir = Directory('lib/plugins/modules/swust_legacy');
    expect(
      legacyDir.existsSync()
          ? legacyDir.listSync(recursive: true).whereType<File>().isEmpty
          : true,
      isTrue,
      reason: '旧校本兼容模块源码应已从 lib 删除',
    );
  });

  test('默认底座 lib 源码不再包含旧校本标识或预置学校市场常量', () {
    final forbidden = <Pattern>[
      'swust',
      RegExp(r'[\u4e00-\u9fff]{2,}大学'),
      '西南科大',
      '西科大',
      'gridnova-campus-swust-plugins',
    ];
    final violations = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final lower = entity.readAsStringSync().toLowerCase();
      for (final marker in forbidden) {
        if (lower.contains(marker)) {
          violations.add('${entity.path}: $marker');
        }
      }
    }
    expect(violations, isEmpty);
  });
}
