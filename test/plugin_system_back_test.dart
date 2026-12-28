import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

ExternalPlugin _buildPlugin() {
  final manifest = {
    'schemaVersion': 2,
    'id': 'org.demo.back',
    'name': '返回链路演示',
    'description': '合成导航回归',
    'functionType': 'page',
    'category': 'campus',
    'version': '0.1.0',
    'hostRange': '>=1.0.0 <2.0.0',
    'license': 'MIT',
    'permissions': <Object?>[],
    'dependencies': <Object?>[],
    'entry': {'flows': 'flows.json', 'views': 'views.json'},
    'contributes': [
      {'slot': 'ui.page', 'flow': 'noop', 'view': 'hub', 'id': 'hub-entry'},
    ],
  };
  const flows = {
    'schemaVersion': 2,
    'flows': {
      'noop': {
        'id': 'noop',
        'steps': [
          {
            'id': 'e',
            'op': 'emit',
            'input': 'trialDone',
            'saveAs': 'trialDone',
          },
        ],
      },
      'loadClasses': {
        'id': 'loadClasses',
        'steps': [
          {
            'id': 'c',
            'op': 'set',
            'saveAs': 'classes',
            'value': [
              {'name': 'IoT 创新班'},
              {'name': '机器人创新班'},
            ],
          },
          {'id': 'e', 'op': 'emit', 'input': 'classes', 'saveAs': 'classes'},
        ],
      },
    },
  };
  final views = {
    'schemaVersion': 2,
    'pages': {
      'hub': {
        'title': '综合',
        'routes': {'openList': 'list'},
        'root': {
          'type': 'column',
          'children': [
            {'type': 'styledText', 'value': '综合首页正文'},
            for (var i = 0; i < 30; i++)
              {'type': 'styledText', 'value': '综合条目 $i'},
            {'type': 'button', 'label': '进入班级列表', 'action': 'openList'},
          ],
        },
      },
      'list': {
        'title': '创新实践班',
        'onLoad': 'loadClasses',
        'actions': {'loadClasses': 'loadClasses'},
        'routes': {'back': 'hub', 'openDetail': 'detail'},
        'root': {
          'type': 'column',
          'children': [
            {
              'type': 'collection',
              'id': 'classes',
              'bind': 'classes',
              'titleField': 'name',
              'searchHint': '搜索班级',
              'emptyText': '无匹配',
              'item': {
                'type': 'tap',
                'action': 'openDetail',
                'seed': {'className': 'name'},
                'children': [
                  {
                    'type': 'styledText',
                    'value': {'field': 'name'},
                  },
                ],
              },
            },
            {
              'type': 'dialog',
              'label': '打开子页弹窗',
              'title': '子页弹窗标题',
              'action': 'noop',
              'children': [
                {'type': 'styledText', 'value': '弹窗正文内容'},
              ],
            },
          ],
        },
      },
      'detail': {
        'title': '{{className}}',
        'routes': {'back': 'list'},
        'root': {
          'type': 'column',
          'children': [
            {'type': 'styledText', 'value': '详情正文'},
          ],
        },
      },
    },
  };
  return ExternalPlugin.fromJson(
    manifestSource: jsonEncode(manifest),
    flowsSource: jsonEncode(flows),
    viewsSource: jsonEncode(views),
  );
}

Future<void> _pumpHost(
  WidgetTester tester, {
  bool wrapInPushedRoute = false,
}) async {
  final plugin = _buildPlugin();
  final state = AppState();
  addTearDown(state.dispose);
  final page = ExternalPluginPage(
    pluginId: plugin.manifest.id,
    viewId: 'hub',
    pluginOverride: plugin,
    grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
  );
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        home: wrapInPushedRoute
            ? Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: TextButton(
                      onPressed: () => Navigator.of(
                        context,
                      ).push(MaterialPageRoute<void>(builder: (_) => page)),
                      child: const Text('打开插件页'),
                    ),
                  ),
                ),
              )
            : page,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
  if (wrapInPushedRoute) {
    await tester.tap(find.text('打开插件页'));
    await tester.pumpAndSettle();
  }
}

double _scrollOffset(WidgetTester tester) {
  return tester
      .widget<SingleChildScrollView>(
        find
            .descendant(
              of: find.byType(ExternalPluginPage),
              matching: find.byType(SingleChildScrollView),
            )
            .first,
      )
      .controller!
      .offset;
}

Finder _pageScrollable() {
  return find.descendant(
    of: find
        .descendant(
          of: find.byType(ExternalPluginPage),
          matching: find.byType(SingleChildScrollView),
        )
        .first,
    matching: find.byType(Scrollable),
  );
}

void main() {
  testWidgets('两级导航：工具栏 back 与系统 back 共享真实弹栈并恢复来源滚动', (tester) async {
    await _pumpHost(tester, wrapInPushedRoute: true);
    expect(_scrollOffset(tester), 0);
    await tester.scrollUntilVisible(
      find.text('进入班级列表'),
      200,
      scrollable: _pageScrollable().first,
    );
    final hubScrollBefore = _scrollOffset(tester);
    expect(hubScrollBefore, greaterThan(100));
    await tester.tap(find.text('进入班级列表'));
    await tester.pumpAndSettle();
    expect(find.text('创新实践班'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'IoT');
    await tester.pumpAndSettle();
    expect(find.text('IoT 创新班'), findsOneWidget);
    expect(find.text('机器人创新班'), findsNothing);
    await tester.tap(find.text('IoT 创新班'));
    await tester.pumpAndSettle();
    expect(find.text('详情正文'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('详情正文'), findsNothing);
    expect(find.text('IoT 创新班'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller?.text,
      'IoT',
    );
    await tester.tap(find.text('IoT 创新班'));
    await tester.pumpAndSettle();
    var handled = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(handled, isTrue);
    expect(find.text('IoT 创新班'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('综合首页正文'), findsOneWidget);
    expect((_scrollOffset(tester) - hubScrollBefore).abs(), lessThan(2.0));
    handled = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(handled, isTrue);
    expect(find.text('打开插件页'), findsOneWidget);
    expect(find.byType(ExternalPluginPage), findsNothing);
  });

  testWidgets('主壳内嵌 tab 详情系统返回拦截回来源且不退出', (tester) async {
    await _pumpHost(tester);
    await tester.scrollUntilVisible(
      find.text('进入班级列表'),
      200,
      scrollable: _pageScrollable().first,
    );
    await tester.tap(find.text('进入班级列表'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('IoT 创新班'));
    await tester.pumpAndSettle();
    expect(find.text('详情正文'), findsOneWidget);
    final handled = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(handled, isTrue);
    expect(find.byType(ExternalPluginPage), findsOneWidget);
    expect(find.text('IoT 创新班'), findsOneWidget);
    final systemCalls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        systemCalls.add(call);
        return null;
      },
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
    expect(
      systemCalls.where((call) => call.method == 'SystemNavigator.pop'),
      isEmpty,
    );
    expect(find.byType(ExternalPluginPage), findsOneWidget);
    expect(find.text('综合首页正文'), findsOneWidget);
  });

  testWidgets('隐藏 TickerMode 下即便处于详情子页也不拦截系统返回', (tester) async {
    final plugin = _buildPlugin();
    final state = AppState();
    addTearDown(state.dispose);
    final grant = PluginGrant.fromManifestApproved(plugin.manifest);
    var tickerEnabled = true;
    StateSetter? switchTicker;
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              switchTicker = setState;
              return TickerMode(
                enabled: tickerEnabled,
                child: ExternalPluginPage(
                  key: const ValueKey('stable-back-page'),
                  pluginId: plugin.manifest.id,
                  viewId: 'hub',
                  pluginOverride: plugin,
                  grantOverride: grant,
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('进入班级列表'),
      200,
      scrollable: _pageScrollable().first,
    );
    await tester.tap(find.text('进入班级列表'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('IoT 创新班'));
    await tester.pumpAndSettle();
    expect(find.text('详情正文'), findsOneWidget);
    expect(
      tester.widget<PopScope<void>>(find.byType(PopScope<void>)).canPop,
      isFalse,
    );

    tickerEnabled = false;
    switchTicker!(() {});
    await tester.pump();
    expect(find.text('详情正文'), findsOneWidget);
    expect(
      tester.widget<PopScope<void>>(find.byType(PopScope<void>)).canPop,
      isTrue,
    );
  });

  testWidgets('弹窗打开时系统返回优先关闭弹窗，隐藏 TickerMode 不拦截', (tester) async {
    await _pumpHost(tester);
    await tester.scrollUntilVisible(
      find.text('进入班级列表'),
      200,
      scrollable: _pageScrollable().first,
    );
    await tester.tap(find.text('进入班级列表'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('打开子页弹窗'));
    await tester.pumpAndSettle();
    expect(find.text('弹窗正文内容'), findsOneWidget);
    final dialogPop = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(dialogPop, isTrue);
    expect(find.text('弹窗正文内容'), findsNothing);
    expect(find.text('创新实践班'), findsOneWidget);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: AppState(),
        child: MaterialApp(
          home: TickerMode(
            enabled: false,
            child: ExternalPluginPage(
              pluginId: 'org.demo.back',
              viewId: 'hub',
              pluginOverride: _buildPlugin(),
              grantOverride: PluginGrant.fromManifestApproved(
                _buildPlugin().manifest,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final popScope = tester.widget<PopScope<void>>(find.byType(PopScope<void>));
    expect(popScope.canPop, isTrue);
  });
}
