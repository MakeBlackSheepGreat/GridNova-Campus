import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

/// 声明式 flow 的失败/成功反馈必须落在页面声明的变量上并能被用户看到：
/// 制品用 `errorTextField` / `infoTextField` 指向页面变量，面板只负责渲染。
Map<String, Object?> _manifest() => {
  'schemaVersion': 2,
  'id': 'org.demo.flowfeedback',
  'name': '登录反馈回归',
  'description': 'panel 反馈变量回归',
  'functionType': 'page',
  'category': 'tools',
  'version': '0.1.0',
  'hostRange': '>=1.6.0 <2.0.0',
  'license': 'MIT',
  'permissions': <Object?>[],
  'dependencies': <Object?>[],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'loginOk', 'view': 'login'},
  ],
};

Map<String, Object?> _views() => {
  'schemaVersion': 2,
  'pages': {
    'login': {
      'title': '登录',
      'actions': {'loginFail': 'loginFail', 'loginOk': 'loginOk'},
      'root': {
        'type': 'column',
        'children': [
          {'type': 'styledText', 'value': '请选择登录方式'},
          {
            'type': 'formSheet',
            'label': '短信登录',
            'title': '短信号码登录',
            'fields': [
              {
                'name': 'phone',
                'label': '手机号',
                'default': '',
                'keyboard': 'phone',
              },
            ],
            'actions': [
              {'label': '登录失败路径', 'action': 'loginFail'},
              {'label': '登录成功路径', 'action': 'loginOk', 'closeOnSuccess': true},
            ],
            'infoTextField': 'smsInfo',
            'errorTextField': 'smsError',
          },
        ],
      },
    },
  },
};

Map<String, Object?> _flows() => {
  'schemaVersion': 2,
  'flows': {
    'loginFail': {
      'id': 'loginFail',
      'steps': [
        {'id': 'code', 'op': 'set', 'value': '000000', 'saveAs': 'code'},
        {
          'id': 'guard',
          'op': 'assert',
          'input': 'code',
          'equals': '111111',
          'message': '动态码不正确',
        },
      ],
    },
    'loginOk': {
      'id': 'loginOk',
      'steps': [
        {'id': 'info', 'op': 'set', 'value': '动态码已发送', 'saveAs': 'infoValue'},
        {
          'id': 'emitInfo',
          'op': 'emit',
          'input': 'infoValue',
          'saveAs': 'smsInfo',
        },
      ],
    },
  },
};

Future<void> _pumpPage(WidgetTester tester) async {
  final plugin = ExternalPlugin.fromJson(
    manifestSource: jsonEncode(_manifest()),
    flowsSource: jsonEncode(_flows()),
    viewsSource: jsonEncode(_views()),
    hostVersion: '1.6.0',
  );
  final state = AppState();
  addTearDown(state.dispose);
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        home: ExternalPluginPage(
          pluginId: plugin.manifest.id,
          viewId: 'login',
          pluginOverride: plugin,
          grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.text('短信登录'), findsOneWidget);
}

Future<void> _tapSheetAction(WidgetTester tester, String label) async {
  await tester.tap(find.text('短信登录'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('流程失败时把错误文案写回页面变量并同时给出 SnackBar', (tester) async {
    await _pumpPage(tester);
    await _tapSheetAction(tester, '登录失败路径');

    // 一处是面板上的 errorTextField 行，一处是 SnackBar：两者都必须出现。
    expect(
      find.descendant(of: find.byType(SnackBar), matching: find.text('动态码不正确')),
      findsOneWidget,
    );
    expect(find.text('动态码不正确'), findsNWidgets(2));
    // 失败后面板保持打开，错误文案就展示在面板里。
    expect(find.text('短信号码登录'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('流程成功后给出带制品文案的 SnackBar', (tester) async {
    await _pumpPage(tester);
    await _tapSheetAction(tester, '登录成功路径');

    expect(
      find.descendant(of: find.byType(SnackBar), matching: find.text('动态码已发送')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
