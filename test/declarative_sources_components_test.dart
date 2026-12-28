import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

Map<String, Object?> _doc(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'home': {'title': '数据源', 'root': root},
  },
};

Future<void> _pumpPage(
  WidgetTester tester,
  PageDefinition page,
  ValueNotifier<Map<String, Object?>> data, {
  void Function(String action)? onAction,
  Future<void> Function(String action, Map<String, Object?> seed)?
  onSeededAction,
  Future<bool> Function(String action, Map<String, Object?> seed)?
  onSeededActionChecked,
}) async {
  await tester.pumpWidget(
    ValueListenableBuilder<Map<String, Object?>>(
      valueListenable: data,
      builder: (_, value, _) => MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: value,
          onAction: onAction,
          onSeededAction: onSeededAction,
          onSeededActionChecked: onSeededActionChecked,
        ),
      ),
    ),
  );
}

void main() {
  test('v2 新节点校验非法字段', () {
    final badSwitch = _doc({
      'type': 'switchRow',
      'label': '开关',
      'valueField': 'enabled',
      'icon': 'notAnIcon',
    });
    expect(
      () => DeclarativeViews.parse(badSwitch),
      throwsA(isA<PluginFailure>()),
    );

    final badPanel = _doc({
      'type': 'panel',
      'gradient': 'yes',
      'children': [
        {'type': 'styledText', 'value': 'x'},
      ],
    });
    expect(
      () => DeclarativeViews.parse(badPanel),
      throwsA(isA<PluginFailure>()),
    );

    final badForm = _doc({
      'type': 'formSheet',
      'label': '登录',
      'title': '登录',
      'fields': [
        {'name': 'phone', 'label': '手机号'},
        {'name': 'phone', 'label': '重复'},
      ],
      'actions': [
        {'label': '提交', 'action': 'submit'},
      ],
    });
    expect(
      () => DeclarativeViews.parse(badForm),
      throwsA(isA<PluginFailure>()),
    );

    final badAction = _doc({
      'type': 'formSheet',
      'label': '登录',
      'title': '登录',
      'fields': [
        {'name': 'phone', 'label': '手机号'},
      ],
      'actions': [
        {'action': 'submit'},
      ],
    });
    expect(
      () => DeclarativeViews.parse(badAction),
      throwsA(isA<PluginFailure>()),
    );
  });

  testWidgets('v2 panel 渐变/toneField、boxed icon 与 progress height', (
    tester,
  ) async {
    final data = ValueNotifier<Map<String, Object?>>({'cardTone': 'accent'});
    addTearDown(data.dispose);
    final page = DeclarativeViews.parse(
      _doc({
        'type': 'column',
        'children': [
          {
            'type': 'panel',
            'toneField': 'cardTone',
            'gradient': true,
            'children': [
              {
                'type': 'row',
                'children': [
                  {
                    'type': 'icon',
                    'name': 'school',
                    'tone': 'success',
                    'boxed': true,
                    'size': 20,
                  },
                  {'type': 'styledText', 'value': '身份卡'},
                ],
              },
            ],
          },
          {'type': 'progress', 'value': 0.5, 'height': 3, 'tone': 'success'},
        ],
      }),
    ).page('home')!;
    await _pumpPage(tester, page, data);

    final panel = tester.widget<Container>(
      find
          .ancestor(of: find.text('身份卡'), matching: find.byType(Container))
          .first,
    );
    final decoration = panel.decoration! as BoxDecoration;
    expect(decoration.gradient, isA<LinearGradient>());
    final boxed = tester.widget<Container>(
      find
          .ancestor(
            of: find.byIcon(Icons.school_outlined),
            matching: find.byType(Container),
          )
          .first,
    );
    expect(boxed.constraints?.maxWidth, 38);
    expect(boxed.constraints?.maxHeight, 38);
    final progress = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(progress.minHeight, 3);

    data.value = {'cardTone': 'card'};
    await tester.pump();
    final updated = tester.widget<Container>(
      find
          .ancestor(of: find.text('身份卡'), matching: find.byType(Container))
          .first,
    );
    expect(
      (updated.decoration! as BoxDecoration).gradient,
      isA<LinearGradient>(),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 button 支持 icon、动态启用/禁用与 loadingField', (tester) async {
    final data = ValueNotifier<Map<String, Object?>>({
      'sourceId': 'source-a',
      'syncEnabled': true,
      'syncBusy': false,
    });
    addTearDown(data.dispose);
    final seeds = <Map<String, Object?>>[];
    final page = DeclarativeViews.parse(
      _doc({
        'type': 'button',
        'label': '轻量同步',
        'action': 'syncLight',
        'seed': {'sourceId': 'sourceId'},
        'icon': 'refresh',
        'enabledField': 'syncEnabled',
        'disabledField': 'syncBusy',
        'loadingField': 'syncBusy',
        'height': 46,
      }),
    ).page('home')!;
    await _pumpPage(
      tester,
      page,
      data,
      onSeededAction: (action, seed) async {
        seeds.add(seed);
      },
    );

    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
    expect(
      tester.getSize(find.widgetWithText(FilledButton, '轻量同步')).height,
      greaterThanOrEqualTo(46),
    );
    await tester.tap(find.text('轻量同步'));
    await tester.pump();
    expect(seeds, [
      {'sourceId': 'source-a'},
    ]);

    data.value = {
      'sourceId': 'source-a',
      'syncEnabled': true,
      'syncBusy': true,
    };
    await tester.pump();
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '轻量同步'),
    );
    expect(button.onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    data.value = {
      'sourceId': 'source-a',
      'syncEnabled': false,
      'syncBusy': false,
    };
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '轻量同步'))
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 switchRow 在 collection 行内绑定值、状态与种子', (tester) async {
    final data = ValueNotifier<Map<String, Object?>>({
      'sources': [
        {
          'id': 'source-a',
          'label': '新教务',
          'description': '课表 / 成绩',
          'enabled': true,
          'available': true,
          'statusLabel': '已同步',
          'statusTone': 'success',
          'kindTone': 'accent',
          'kindIcon': 'school',
        },
        {
          'id': 'source-b',
          'label': '实验教务',
          'description': '实验课表',
          'enabled': false,
          'available': false,
          'statusLabel': '未同步',
          'statusTone': 'neutral',
          'kindTone': 'success',
          'kindIcon': 'science',
        },
      ],
    });
    addTearDown(data.dispose);
    final seeds = <Map<String, Object?>>[];
    final page = DeclarativeViews.parse(
      _doc({
        'type': 'collection',
        'bind': 'sources',
        'id': 'sources',
        'emptyText': '暂无数据源',
        'item': {
          'type': 'panel',
          'tone': 'card',
          'children': [
            {
              'type': 'switchRow',
              'label': '{{label}}',
              'subtitle': '{{description}}',
              'iconField': 'kindIcon',
              'iconToneField': 'kindTone',
              'badge': '{{statusLabel}}',
              'badgeToneField': 'statusTone',
              'valueField': 'enabled',
              'enabledField': 'available',
              'action': 'toggleSource',
              'seed': {'sourceId': 'id'},
              'valueKey': 'value',
            },
          ],
        },
      }),
    ).page('home')!;
    await _pumpPage(
      tester,
      page,
      data,
      onSeededAction: (action, seed) async {
        seeds.add(seed);
      },
    );

    expect(find.text('新教务'), findsOneWidget);
    expect(find.text('已同步'), findsOneWidget);
    expect(find.byIcon(Icons.school_outlined), findsOneWidget);
    expect(find.byIcon(Icons.science_outlined), findsOneWidget);
    final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
    expect(switches, hasLength(2));
    expect(switches[0].value, isTrue);
    expect(switches[0].onChanged, isNotNull);
    expect(switches[1].value, isFalse);
    expect(switches[1].onChanged, isNull);

    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(seeds, [
      {'sourceId': 'source-a', 'value': false},
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 formSheet 多动作、反馈、倒计时与关闭策略', (tester) async {
    final data = ValueNotifier<Map<String, Object?>>({
      'smsButtonLabel': '获取动态码',
      'smsEnabled': false,
      'smsSending': false,
      'loginEnabled': true,
      'loginSubmitting': false,
      'loginProgress': null,
      'loginSucceeded': false,
    });
    addTearDown(data.dispose);
    final seeds = <String, List<Map<String, Object?>>>{};
    final sendGate = Completer<bool>();
    final loginGate = Completer<bool>();
    var loginAttempts = 0;
    final page = DeclarativeViews.parse(
      _doc({
        'type': 'formSheet',
        'label': '手机号登录',
        'icon': 'phoneAndroid',
        'title': '统一身份认证',
        'subtitle': '验证手机号后可同步全部数据源',
        'fields': [
          {
            'name': 'phone',
            'label': '手机号',
            'keyboard': 'phone',
            'maxLength': 11,
            'hint': '请输入绑定的手机号',
            'prefixIcon': 'phoneAndroid',
          },
          {
            'name': 'code',
            'label': '短信动态码',
            'keyboard': 'otp',
            'maxLength': 8,
            'hint': '6 位动态码',
            'prefixIcon': 'password',
          },
        ],
        'actions': [
          {
            'labelField': 'smsButtonLabel',
            'label': '获取动态码',
            'action': 'sendSmsCode',
            'icon': 'sms',
            'tone': 'surface',
            'enabledField': 'smsEnabled',
            'loadingField': 'smsSending',
            'seedFields': {'phone': 'phone'},
            'countdownSeconds': 3,
          },
          {
            'label': '登录',
            'action': 'loginWithSms',
            'icon': 'login',
            'enabledField': 'loginEnabled',
            'loadingField': 'loginSubmitting',
            'closeOnSuccessField': 'loginSucceeded',
          },
        ],
        'infoTextField': 'smsInfo',
        'errorTextField': 'loginError',
        'progressField': 'loginProgress',
        'progressTextField': 'loginProgressText',
        'footerText': '动态码有效期通常为 5 分钟。',
      }),
    ).page('home')!;
    await _pumpPage(
      tester,
      page,
      data,
      onSeededActionChecked: (action, seed) async {
        seeds.putIfAbsent(action, () => []).add(seed);
        if (action == 'sendSmsCode') {
          data.value = {...data.value, 'smsSending': true};
          return sendGate.future;
        }
        loginAttempts++;
        if (loginAttempts == 1) {
          data.value = {...data.value, 'loginError': '验证码错误'};
          return false;
        }
        data.value = {
          ...data.value,
          'loginSubmitting': true,
          'loginProgress': 0,
          'loginProgressText': '正在验证',
        };
        return loginGate.future;
      },
    );

    await tester.tap(find.text('手机号登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('统一身份认证'), findsOneWidget);
    expect(find.text('动态码有效期通常为 5 分钟。'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(
      tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, '获取动态码'))
          .onPressed,
      isNull,
    );

    await tester.enterText(find.byType(TextField).at(0), '13800138000');
    await tester.enterText(find.byType(TextField).at(1), '123456');
    data.value = {...data.value, 'smsEnabled': true};
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('获取动态码'));
    await tester.pump();
    expect(seeds['sendSmsCode'], [
      {'phone': '13800138000'},
    ]);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    data.value = {
      ...data.value,
      'smsSending': false,
      'smsEnabled': true,
      'smsInfo': '动态码已发送，请查收短信',
    };
    sendGate.complete(true);
    await tester.pump();
    await tester.pump();
    expect(find.text('重新发送(3s)'), findsOneWidget);
    expect(find.text('动态码已发送，请查收短信'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
      '13800138000',
    );
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, '重新发送(3s)'),
          )
          .onPressed,
      isNull,
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('重新发送(2s)'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('重新发送(1s)'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('获取动态码'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, '获取动态码'))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.text('登录'));
    await tester.pump();
    await tester.pump();
    expect(find.text('验证码错误'), findsOneWidget);
    expect(find.text('统一身份认证'), findsOneWidget);
    expect(seeds['loginWithSms'], [
      {'phone': '13800138000', 'code': '123456'},
    ]);

    await tester.tap(find.text('登录'));
    await tester.pump();
    await tester.pump();
    expect(find.text('正在验证'), findsOneWidget);
    final indeterminate = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(indeterminate.value, isNull);

    data.value = {
      ...data.value,
      'loginProgress': 0.5,
      'loginProgressText': '登录中',
    };
    await tester.pump();
    await tester.pump();
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.5,
    );

    data.value = {
      ...data.value,
      'loginSubmitting': false,
      'loginProgress': null,
      'loginSucceeded': true,
    };
    loginGate.complete(true);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('统一身份认证'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 formSheet 倒计时失败不启动、成功重置并随表单释放', (tester) async {
    final data = ValueNotifier<Map<String, Object?>>({});
    addTearDown(data.dispose);
    var succeed = false;
    final page = DeclarativeViews.parse(
      _doc({
        'type': 'formSheet',
        'label': '发送验证码',
        'title': '验证手机号',
        'fields': [
          {'name': 'phone', 'label': '手机号'},
        ],
        'actions': [
          {
            'label': '获取动态码',
            'action': 'sendCode',
            'tone': 'surface',
            'countdownSeconds': 2,
            'countdownLabel': '重新发送({{seconds}}s)',
          },
        ],
      }),
    ).page('home')!;
    await _pumpPage(
      tester,
      page,
      data,
      onSeededActionChecked: (_, _) async => succeed,
    );
    await tester.tap(find.text('发送验证码'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('获取动态码'));
    await tester.pump();
    await tester.pump();
    expect(find.text('获取动态码'), findsOneWidget);
    expect(find.textContaining('重新发送'), findsNothing);

    succeed = true;
    await tester.tap(find.text('获取动态码'));
    await tester.pump();
    await tester.pump();
    expect(find.text('重新发送(2s)'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('重新发送(1s)'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('获取动态码'), findsOneWidget);

    await tester.tap(find.text('获取动态码'));
    await tester.pump();
    await tester.pump();
    expect(find.text('重新发送(2s)'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
