import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

Map<String, Object?> _viewsDoc({
  String? needsLoginAction,
  Map<String, Object?>? sourceSync,
}) => {
  'schemaVersion': 2,
  'pages': {
    'main': {
      'title': '同步',
      'actions': {'refresh': 'refresh', 'relogin': 'relogin'},
      'needsLoginAction': ?needsLoginAction,
      'sourceSync': ?sourceSync,
      'root': {
        'type': 'column',
        'children': [
          {'type': 'styledText', 'value': '课表'},
        ],
      },
    },
  },
};

PageDefinition _page({
  String? needsLoginAction,
  Map<String, Object?>? sourceSync,
}) => DeclarativeViews.parse(
  _viewsDoc(needsLoginAction: needsLoginAction, sourceSync: sourceSync),
).page('main')!;

const Map<String, Object?> _loginData = {'syncResultNeedsLogin': true};

Future<void> _pump(
  WidgetTester tester,
  PageDefinition definition, {
  Map<String, Object?> data = _loginData,
  void Function(String action, DeclarativeActionSource source)? onAction,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: DeclarativePage(
        definition: definition,
        data: data,
        onActionWithSource: onAction ?? (_, _) {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('页面 spec 的 needsLoginAction', () {
    test('必须引用已绑定的动作或数据源组', () {
      expect(_page(needsLoginAction: 'relogin'), isNotNull);
      expect(
        () => _page(needsLoginAction: 'notBound'),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
        ),
      );
      // 数据源组也算已绑定动作（与 pullRefreshAction 同一判据）。
      expect(
        _page(
          needsLoginAction: 'loginSync',
          sourceSync: {
            'loginSync': [
              {
                'action': 'refresh',
                'sourceId': 'jwglxt',
                'enabledField': 'jwglxtEnabled',
              },
            ],
          },
        ),
        isNotNull,
      );
    });

    test('源级 needsLoginAction 解析进数据源条目', () {
      final page = _page(
        sourceSync: {
          'loginSync': [
            {
              'action': 'refresh',
              'sourceId': 'jwglxt',
              'enabledField': 'jwglxtEnabled',
              'needsLoginAction': 'relogin',
            },
          ],
        },
      );
      final entry = page.sourceSync['loginSync']!.single;
      expect(entry.needsLoginAction, 'relogin');
      expect(page.needsLoginAction, isNull);

      final plain = _page(
        sourceSync: {
          'loginSync': [
            {
              'action': 'refresh',
              'sourceId': 'jwglxt',
              'enabledField': 'jwglxtEnabled',
            },
          ],
        },
      );
      expect(plain.sourceSync['loginSync']!.single.needsLoginAction, isNull);
    });
  });

  group('登录态失效时的重新登录按钮', () {
    testWidgets('页面级声明：needsLogin 时渲染并直接派发该动作', (tester) async {
      final calls = <(String, DeclarativeActionSource)>[];
      await _pump(
        tester,
        _page(needsLoginAction: 'relogin'),
        onAction: (action, source) => calls.add((action, source)),
      );
      expect(find.text('重新登录'), findsOneWidget);
      await tester.tap(find.text('重新登录'));
      await tester.pumpAndSettle();
      expect(calls, [('relogin', DeclarativeActionSource.user)]);
    });

    testWidgets('源级声明：命中的失败数据源带出自己的登录动作', (tester) async {
      final calls = <(String, DeclarativeActionSource)>[];
      await _pump(
        tester,
        _page(
          sourceSync: {
            'loginSync': [
              {
                'action': 'refresh',
                'sourceId': 'jwglxt',
                'enabledField': 'jwglxtEnabled',
                'needsLoginAction': 'relogin',
              },
            ],
          },
        ),
        data: const {
          'syncResultNeedsLogin': true,
          'sourceSyncDatasetResults': [
            {'sourceId': 'jwglxt', 'needsLogin': true, 'statusLabel': '需要重新登录'},
          ],
        },
        onAction: (action, source) => calls.add((action, source)),
      );
      expect(find.text('重新登录'), findsOneWidget);
      await tester.tap(find.text('重新登录'));
      await tester.pumpAndSettle();
      expect(calls, [('relogin', DeclarativeActionSource.user)]);
    });

    testWidgets('未声明 needsLoginAction 时保持既有行为（无按钮）', (tester) async {
      await _pump(tester, _page());
      expect(find.text('重新登录'), findsNothing);
      expect(find.text('登录状态已失效，需要重新登录'), findsNothing);
    });

    testWidgets('登录态正常时不渲染按钮', (tester) async {
      await _pump(
        tester,
        _page(needsLoginAction: 'relogin'),
        data: const {'syncResultNeedsLogin': false},
      );
      expect(find.text('重新登录'), findsNothing);
    });
  });
}
