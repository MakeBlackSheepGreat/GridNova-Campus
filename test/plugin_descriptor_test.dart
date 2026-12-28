import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/plugin_kernel.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

void main() {
  test('生产内置插件树每个模块与子特性都明确声明功能类型和所属分类', () {
    final undeclared = <String>[];
    var count = 0;
    void visit(GridPlugin plugin) {
      count++;
      if (plugin.functionType == PluginFunctionType.unspecified ||
          plugin.category == PluginCategory.unspecified) {
        undeclared.add(plugin.id);
      }
      plugin.children.forEach(visit);
    }

    appPlugins.roots.forEach(visit);
    expect(count, greaterThanOrEqualTo(13));
    expect(undeclared, isEmpty);
    final byId = <String, GridPlugin>{};
    void index(GridPlugin p) {
      byId[p.id] = p;
      for (final c in p.children) {
        index(c);
      }
    }

    appPlugins.roots.forEach(index);
    expect(byId['timetable']!.functionType, PluginFunctionType.page);
    expect(byId['timetable']!.category, PluginCategory.learning);
    expect(byId['appearance.glass']!.functionType, PluginFunctionType.settings);
    expect(byId['appearance.glass']!.category, PluginCategory.appearance);
    expect(byId['aiAssistant']!.functionType, PluginFunctionType.integration);
    // 浏览器是真实核心原生插件；实现前的 browser.* 子功能占位声明不再存在。
    expect(byId['browser']!.functionType, PluginFunctionType.integration);
    expect(byId.containsKey('browser.home'), isFalse);
    expect(byId.containsKey('appearance.immersive'), isFalse);
    expect(byId.containsKey('update.source'), isFalse);
    expect(byId.containsKey('update.install'), isFalse);
  });

  test('外部清单解析自声明字段，旧清单缺字段兼容为未声明，未知或畸形值被拒绝', () {
    Map<String, Object?> fixture() =>
        (jsonDecode(
                  File(
                    'prototypes/p1_runtime/fixtures/demo_school/manifest.json',
                  ).readAsStringSync(),
                )
                as Map)
            .cast<String, Object?>();
    final declared = ExternalPluginManifest.parse(fixture());
    expect(declared.functionType, PluginFunctionType.dataSource);
    expect(declared.category, PluginCategory.academics);

    final legacy = fixture()
      ..remove('functionType')
      ..remove('category');
    final old = ExternalPluginManifest.parse(legacy);
    expect(old.functionType, PluginFunctionType.unspecified);
    expect(old.category, PluginCategory.unspecified);

    for (final bad in [
      <String, Object?>{'functionType': 'magic'},
      {'functionType': 'unspecified'},
      {'functionType': 1},
      {'category': 'unknown'},
      {'category': 'unspecified'},
      {'category': true},
    ]) {
      expect(
        () => ExternalPluginManifest.parse({...fixture(), ...bad}),
        throwsA(
          isA<PluginFailure>().having(
            (e) => e.code,
            'code',
            'MANIFEST_DESCRIPTOR_INVALID',
          ),
        ),
        reason: bad.toString(),
      );
    }
  });

  test('清单可选子功能列表兼容旧版并按上限校验', () {
    Map<String, Object?> fixture() =>
        (jsonDecode(
                  File(
                    'prototypes/p1_runtime/fixtures/demo_school/manifest.json',
                  ).readAsStringSync(),
                )
                as Map)
            .cast<String, Object?>();
    expect(ExternalPluginManifest.parse(fixture()).features, isEmpty);
    final withFeatures = fixture()
      ..['features'] = ['教务系统同步', '成绩与考试', '教务系统同步'];
    final parsed = ExternalPluginManifest.parse(withFeatures);
    expect(parsed.features, ['教务系统同步', '成绩与考试']);
    expect(parsed.toJson()['features'], parsed.features);
    for (final bad in [
      'not-a-list',
      [''],
      [1],
      List.generate(21, (i) => 'f$i'),
    ]) {
      expect(
        () => ExternalPluginManifest.parse({...fixture(), 'features': bad}),
        throwsA(isA<PluginFailure>()),
        reason: '$bad',
      );
    }
  });
}
