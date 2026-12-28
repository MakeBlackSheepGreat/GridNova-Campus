import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_storage.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

const String _declared = '综合页设置保存失败，请重试';

Map<String, Object?> _manageNode({String? failureText}) {
  final node = <String, Object?>{
    'type': 'manage',
    'label': '管理综合页',
    'title': '管理综合页入口',
    'hint': '拖动左侧手柄排序，点图钉固定入口，点眼睛切换显示。',
    'action': 'saveHub',
    'orderField': 'hubOrder',
    'pinnedField': 'hubPinned',
    'hiddenField': 'hubHidden',
    'items': <Object?>[
      <String, Object?>{'id': 'a', 'label': '学习与教务入口'},
      <String, Object?>{'id': 'b', 'label': '特色培养'},
    ],
  };
  if (failureText != null) node['failureText'] = failureText;
  return node;
}

Map<String, Object?> _doc({String? failureText}) => <String, Object?>{
  'schemaVersion': 2,
  'pages': <String, Object?>{
    'home': <String, Object?>{
      'title': '管理',
      'root': <String, Object?>{
        'type': 'column',
        // 管理节点放在非首位：首位会被宿主提到 AppBar 上，这里要测的是正文里的
        // 管理入口按钮，保持它在页面体内。
        'children': <Object?>[
          <String, Object?>{'type': 'styledText', 'value': '综合入口'},
          _manageNode(failureText: failureText),
        ],
      },
    },
  },
};

PageDefinition _page({String? failureText}) =>
    DeclarativeViews.parse(_doc(failureText: failureText)).page('home')!;

const Map<String, Object?> _seed = <String, Object?>{
  'hubOrder': <String>['b', 'a'],
  'hubPinned': <String>[],
  'hubHidden': <String>[],
};

/// 写入必定失败的插件存储：用来触发宿主的 STORAGE_LIMIT 通用文案。
class _FailingStorage implements PluginStorage {
  @override
  Future<Object?> read(String pluginId, String key) async => null;

  @override
  Future<void> write(String pluginId, String key, Object? value) async {
    throw const PluginFailure('STORAGE_LIMIT', '插件存储超过 256 KiB 上限');
  }

  @override
  Future<void> remove(String pluginId, String key) async {}
}

void main() {
  test('解析期：failureText 进入 V2ManageSpec，未声明时为 null', () {
    final manage =
        (_page(failureText: _declared).root as V2ColumnSpec).children.last
            as V2ManageSpec;
    expect(manage.failureText, _declared);
    final absent = (_page().root as V2ColumnSpec).children.last as V2ManageSpec;
    expect(absent.failureText, isNull);
  });

  test('解析期：空串、超 80 字、非文本的 failureText 一律 VIEW_INVALID', () {
    final badValues = <Object?>['', List<String>.filled(81, '保').join(), 7];
    for (final bad in badValues) {
      expect(
        () => DeclarativeViews.parse({
          'schemaVersion': 2,
          'pages': {
            'home': {
              'title': '管理',
              'root': {
                'type': 'column',
                'children': [
                  {..._manageNode(), 'failureText': bad},
                ],
              },
            },
          },
        }),
        throwsA(
          isA<PluginFailure>().having(
            (error) => error.code,
            'code',
            'VIEW_INVALID',
          ),
        ),
      );
    }
  });

  testWidgets('渲染期：保存失败时展示制品声明文案', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: _page(failureText: _declared),
          data: _seed,
          onSeededActionChecked: (action, seed) async => false,
        ),
      ),
    );
    await tester.tap(find.text('管理综合页'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text(_declared), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('渲染期：保存成功不展示失败文案', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: _page(failureText: _declared),
          data: _seed,
          onSeededActionChecked: (action, seed) async {
            calls++;
            return true;
          },
        ),
      ),
    );
    await tester.tap(find.text('管理综合页'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text(_declared), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('渲染期：未声明 failureText 时保存失败不额外弹文案', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: _page(),
          data: _seed,
          onSeededActionChecked: (action, seed) async => false,
        ),
      ),
    );
    await tester.tap(find.text('管理综合页'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('端到端：宿主 STORAGE_LIMIT 通用文案被制品声明替换', (tester) async {
    final manifest = <String, Object?>{
      'schemaVersion': 2,
      'id': 'org.demo.hub',
      'name': '综合页演示',
      'description': '管理保存失败文案',
      'functionType': 'page',
      'category': 'campus',
      'version': '0.1.0',
      'hostRange': '>=1.0.0 <2.0.0',
      'license': 'MIT',
      'permissions': <Object?>[
        <String, Object?>{
          'capability': 'storage.plugin',
          'origins': <Object?>[],
        },
      ],
      'dependencies': <Object?>[],
      'entry': <String, Object?>{'flows': 'flows.json', 'views': 'views.json'},
      'contributes': <Object?>[
        <String, Object?>{
          'slot': 'ui.page',
          'flow': 'refreshHub',
          'view': 'hub',
        },
      ],
    };
    final flows = <String, Object?>{
      'schemaVersion': 2,
      'flows': <String, Object?>{
        'refreshHub': <String, Object?>{
          'id': 'refreshHub',
          'steps': <Object?>[
            <String, Object?>{
              'id': 'o',
              'op': 'storage_read',
              'key': 'hub_order',
              'saveAs': 'hubOrder',
              'default': 'a,b',
            },
            <String, Object?>{
              'id': 'eo',
              'op': 'emit',
              'input': 'hubOrder',
              'saveAs': 'hubOrder',
            },
          ],
        },
        'saveHub': <String, Object?>{
          'id': 'saveHub',
          'steps': <Object?>[
            <String, Object?>{
              'id': 'so',
              'op': 'storage_write',
              'key': 'hub_order',
              'input': 'hubOrder',
            },
          ],
        },
      },
    };
    final views = <String, Object?>{
      'schemaVersion': 2,
      'pages': <String, Object?>{
        'hub': <String, Object?>{
          'title': '综合',
          'onLoad': 'refreshHub',
          'actions': <String, Object?>{
            'refreshHub': 'refreshHub',
            'saveHub': 'saveHub',
          },
          'root': <String, Object?>{
            'type': 'column',
            'children': <Object?>[
              <String, Object?>{'type': 'styledText', 'value': '综合入口'},
              _manageNode(failureText: _declared),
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
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: 'org.demo.hub',
            viewId: 'hub',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
            storageOverride: _FailingStorage(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.text('管理综合页'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text(_declared), findsOneWidget);
    expect(find.text('本地存储空间不足，保存失败，请清理后再试'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
