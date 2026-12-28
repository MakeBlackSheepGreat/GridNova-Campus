import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_storage.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

Map<String, Object?> _doc(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'home': {'title': '管理', 'root': root},
  },
};

List<Map<String, Object?>> _sectionItems() => [
  {
    'id': 'a',
    'title': 'A 区块',
    'icon': 'school',
    'children': [
      {'type': 'styledText', 'value': 'A 内容'},
    ],
  },
  {
    'id': 'b',
    'title': 'B 区块',
    'icon': 'groups',
    'children': [
      {'type': 'styledText', 'value': 'B 内容'},
    ],
  },
  {
    'id': 'c',
    'title': 'C 区块',
    'icon': 'info',
    'children': [
      {'type': 'styledText', 'value': 'C 内容'},
    ],
  },
];

void main() {
  testWidgets('v2 managedSections 按顺序、固定优先并隐藏不可见项', (tester) async {
    final doc = _doc({
      'type': 'managedSections',
      'orderField': 'order',
      'pinnedField': 'pinned',
      'hiddenField': 'hidden',
      'items': _sectionItems(),
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {
            'order': 'c,a,b',
            'pinned': ['b'],
            'hidden': ['a'],
          },
        ),
      ),
    );
    expect(find.text('A 区块'), findsNothing);
    expect(find.text('B 区块'), findsOneWidget);
    expect(find.text('C 区块'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('B 区块')).dy,
      lessThan(tester.getTopLeft(find.text('C 区块')).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 manage 对话框支持排序、固定、显隐并保存种子', (tester) async {
    final doc = _doc({
      'type': 'manage',
      'label': '管理综合页',
      'title': '管理综合页入口',
      'hint': '拖动左侧手柄排序，点图钉固定入口，点眼睛切换显示。',
      'action': 'saveHub',
      'orderField': 'hubOrder',
      'pinnedField': 'hubPinned',
      'hiddenField': 'hubHidden',
      'items': [
        {'id': 'a', 'label': '学习与教务入口'},
        {'id': 'b', 'label': '特色培养'},
        {'id': 'c', 'label': '校园服务'},
      ],
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    String? action;
    Map<String, Object?>? seed;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {
            'hubOrder': ['b', 'a', 'c'],
            'hubPinned': <String>[],
            'hubHidden': <String>[],
          },
          onSeededAction: (value, values) async {
            action = value;
            seed = values;
          },
        ),
      ),
    );
    await tester.tap(find.text('管理综合页'));
    await tester.pumpAndSettle();
    expect(find.text('管理综合页入口'), findsOneWidget);
    expect(find.text('拖动左侧手柄排序，点图钉固定入口，点眼睛切换显示。'), findsOneWidget);
    expect(find.text('特色培养'), findsOneWidget);
    expect(find.byTooltip('固定'), findsNWidgets(3));
    expect(find.byTooltip('隐藏入口'), findsNWidgets(3));

    final list = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    list.onReorderItem!(0, 2);
    await tester.pump();
    await tester.tap(find.byTooltip('固定').first);
    await tester.pump();
    await tester.tap(find.byTooltip('隐藏入口').at(1));
    await tester.pump();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(action, 'saveHub');
    expect(seed, {
      'hubOrder': ['a', 'c', 'b'],
      'hubPinned': ['a'],
      'hubHidden': ['c'],
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 manage 恢复默认清空固定与隐藏并恢复声明顺序', (tester) async {
    final doc = _doc({
      'type': 'manage',
      'label': '管理综合页',
      'title': '管理综合页入口',
      'hint': '拖动左侧手柄排序，点图钉固定入口，点眼睛切换显示。',
      'action': 'saveHub',
      'orderField': 'hubOrder',
      'pinnedField': 'hubPinned',
      'hiddenField': 'hubHidden',
      'items': [
        {'id': 'a', 'label': '学习与教务入口'},
        {'id': 'b', 'label': '特色培养'},
      ],
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    Map<String, Object?>? seed;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {
            'hubOrder': ['b', 'a'],
            'hubPinned': ['a'],
            'hubHidden': ['b'],
          },
          onSeededAction: (value, values) async => seed = values,
        ),
      ),
    );
    await tester.tap(find.text('管理综合页'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('恢复默认'));
    await tester.pump();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(seed, {
      'hubOrder': ['a', 'b'],
      'hubPinned': <String>[],
      'hubHidden': <String>[],
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('ExternalPluginPage 综合页管理保存后跨页面实例保留', (tester) async {
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.hub',
      'name': '综合页演示',
      'description': '管理偏好持久化',
      'functionType': 'page',
      'category': 'campus',
      'version': '0.1.0',
      'hostRange': '>=1.0.0 <2.0.0',
      'license': 'MIT',
      'permissions': [
        {'capability': 'storage.plugin', 'origins': <Object?>[]},
      ],
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {'slot': 'ui.page', 'flow': 'refreshHub', 'view': 'hub'},
      ],
    };
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'refreshHub': {
          'id': 'refreshHub',
          'steps': [
            {
              'id': 'o',
              'op': 'storage_read',
              'key': 'hub_order',
              'saveAs': 'hubOrder',
              'default': 'a,b,c',
            },
            {
              'id': 'p',
              'op': 'storage_read',
              'key': 'hub_pinned',
              'saveAs': 'hubPinned',
              'default': '',
            },
            {
              'id': 'h',
              'op': 'storage_read',
              'key': 'hub_hidden',
              'saveAs': 'hubHidden',
              'default': '',
            },
            {
              'id': 'eo',
              'op': 'emit',
              'input': 'hubOrder',
              'saveAs': 'hubOrder',
            },
            {
              'id': 'ep',
              'op': 'emit',
              'input': 'hubPinned',
              'saveAs': 'hubPinned',
            },
            {
              'id': 'eh',
              'op': 'emit',
              'input': 'hubHidden',
              'saveAs': 'hubHidden',
            },
          ],
        },
        'saveHub': {
          'id': 'saveHub',
          'steps': [
            {
              'id': 'so',
              'op': 'storage_write',
              'key': 'hub_order',
              'input': 'hubOrder',
            },
            {
              'id': 'sp',
              'op': 'storage_write',
              'key': 'hub_pinned',
              'input': 'hubPinned',
            },
            {
              'id': 'sh',
              'op': 'storage_write',
              'key': 'hub_hidden',
              'input': 'hubHidden',
            },
          ],
        },
      },
    };
    final views = {
      'schemaVersion': 2,
      'pages': {
        'hub': {
          'title': '综合',
          'onLoad': 'refreshHub',
          'actions': {'refreshHub': 'refreshHub', 'saveHub': 'saveHub'},
          'root': {
            'type': 'column',
            'children': [
              {
                'type': 'manage',
                'label': '管理综合页',
                'title': '管理综合页入口',
                'hint': '拖动左侧手柄排序，点图钉固定入口，点眼睛切换显示。',
                'action': 'saveHub',
                'orderField': 'hubOrder',
                'pinnedField': 'hubPinned',
                'hiddenField': 'hubHidden',
                'items': [
                  {'id': 'a', 'label': '教学'},
                  {'id': 'b', 'label': '特色培养'},
                  {'id': 'c', 'label': '校园服务'},
                ],
              },
              {
                'type': 'managedSections',
                'orderField': 'hubOrder',
                'pinnedField': 'hubPinned',
                'hiddenField': 'hubHidden',
                'items': _sectionItems(),
              },
            ],
          },
        },
      },
    };
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(manifest),
      flowsSource: jsonEncode(flows),
      viewsSource: jsonEncode(views),
    );
    final storage = MemoryPluginStorage();
    final state = AppState();
    addTearDown(state.dispose);

    Widget app(Key key) => ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        home: ExternalPluginPage(
          key: key,
          pluginId: 'org.demo.hub',
          viewId: 'hub',
          pluginOverride: plugin,
          grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
          storageOverride: storage,
        ),
      ),
    );

    await tester.pumpWidget(app(UniqueKey()));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('A 区块'), findsOneWidget);
    final appBarManageText = find.descendant(
      of: find.byType(AppBar),
      matching: find.text('管理'),
    );
    expect(appBarManageText, findsOneWidget);
    await tester.tap(appBarManageText);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('固定').at(1));
    await tester.pump();
    await tester.tap(find.byTooltip('隐藏入口').first);
    await tester.pump();
    await tester.tap(find.text('保存'));
    await tester.pump(const Duration(milliseconds: 120));
    expect(await storage.read('org.demo.hub', 'hub_order'), ['a', 'b', 'c']);
    expect(await storage.read('org.demo.hub', 'hub_pinned'), ['b']);
    expect(await storage.read('org.demo.hub', 'hub_hidden'), ['a']);
    expect(find.text('A 区块'), findsNothing);
    expect(find.text('B 区块'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('B 区块')).dy,
      lessThan(tester.getTopLeft(find.text('C 区块')).dy),
    );

    await tester.pumpWidget(app(UniqueKey()));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('A 区块'), findsNothing);
    expect(find.text('B 区块'), findsOneWidget);
    expect(find.text('C 区块'), findsOneWidget);
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byTooltip('管理综合页'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
