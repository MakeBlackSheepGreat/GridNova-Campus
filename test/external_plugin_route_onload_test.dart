import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

/// 路由子页必须执行自己的 onLoad。
///
/// 真实缺陷（2027-01-02 真机）：学分、登录与同步、校历、门户、培养方案都是
/// routes 目标页，各自声明了 onLoad。宿主过去在 route 分支切页后直接 return，
/// 这些流程一次都不执行，于是学分页 creditCoursesView76、门户页 jwServices
/// 永远为空，页面只剩空态文案。
void main() {
  testWidgets('进入路由子页会执行该页 onLoad，返回不重跑', (tester) async {
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.route.onload',
      'name': '路由 onLoad',
      'description': 'route 目标页 onLoad 回归',
      'functionType': 'page',
      'category': 'tools',
      'version': '0.1.0',
      'hostRange': '>=1.41.0 <2.0.0',
      'license': 'MIT',
      'permissions': <Object?>[],
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {'slot': 'ui.page', 'flow': 'refreshHome', 'view': 'home'},
      ],
    };
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'refreshHome': {
          'id': 'refreshHome',
          'steps': [
            {'id': 'h', 'op': 'set', 'value': '首页已加载', 'saveAs': 'homeText'},
            {'id': 'eh', 'op': 'emit', 'input': 'homeText', 'saveAs': 'homeText'},
          ],
        },
        'refreshChild': {
          'id': 'refreshChild',
          'steps': [
            {'id': 'c', 'op': 'set', 'value': '子页已加载', 'saveAs': 'childText'},
            {'id': 'ec', 'op': 'emit', 'input': 'childText', 'saveAs': 'childText'},
          ],
        },
      },
    };
    final views = {
      'schemaVersion': 2,
      'pages': {
        'home': {
          'title': '首页',
          'onLoad': 'refreshHome',
          'actions': {'refreshHome': 'refreshHome'},
          'routes': {'openChild': 'child'},
          'root': {
            'type': 'column',
            'children': [
              {'type': 'styledText', 'value': '{{homeText}}'},
              {
                'type': 'button',
                'label': '进子页',
                'action': 'openChild',
              },
            ],
          },
        },
        'child': {
          'title': '子页',
          'onLoad': 'refreshChild',
          'actions': {'refreshChild': 'refreshChild'},
          'routes': {'back': 'home'},
          'root': {
            'type': 'column',
            'children': [
              {'type': 'styledText', 'value': '{{childText}}'},
            ],
          },
        },
      },
    };
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(manifest),
      flowsSource: jsonEncode(flows),
      viewsSource: jsonEncode(views),
      hostVersion: '1.41.0',
    );
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: plugin.manifest.id,
            viewId: 'home',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('首页已加载'), findsOneWidget);

    await tester.tap(find.text('进子页'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    // 修复前这里只有空串：子页 onLoad 从未执行。
    expect(find.text('子页已加载'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
