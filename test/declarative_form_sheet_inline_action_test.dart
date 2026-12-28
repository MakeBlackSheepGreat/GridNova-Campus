import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

/// formSheet 字段内联动作（宿主 1.37.0 / 解 A-20）：登录表单的「获取动态码」
/// 是输入框右侧 116x52 的描边按钮，其余字段仍独占整行。
Map<String, Object?> _doc(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'home': {'title': '登录', 'root': root},
  },
};

PageDefinition _parse(Map<String, Object?> root) =>
    DeclarativeViews.parse(_doc(root)).page('home')!;

Matcher _viewInvalid() =>
    throwsA(isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'));

Map<String, Object?> _field({String? action}) => {
  'name': 'phone',
  'label': '手机号',
  'keyboard': 'phone',
  'maxLength': 11,
  'action': ?action,
};

Map<String, Object?> _codeField({String? action}) => {
  'name': 'code',
  'label': '短信动态码',
  'keyboard': 'otp',
  'action': ?action,
};

Map<String, Object?> _sendCodeAction({
  Object? width,
  Object? height,
  Object? loadingText,
}) => {
  'label': '获取动态码',
  'action': 'sendCode',
  'tone': 'surface',
  'countdownSeconds': 3,
  'width': ?width,
  'height': ?height,
  'loadingText': ?loadingText,
};

Map<String, Object?> _sheet({
  Map<String, Object?>? field,
  Map<String, Object?>? secondField,
  List<Map<String, Object?>>? actions,
}) => {
  'type': 'formSheet',
  'label': '手机号登录',
  'title': '统一身份认证',
  'fields': [field ?? _field(action: 'sendCode'), secondField ?? _codeField()],
  'actions': actions ?? [_sendCodeAction()],
};

Future<void> _pumpPage(WidgetTester tester, PageDefinition page) async {
  await tester.pumpWidget(
    MaterialApp(
      home: DeclarativePage(
        definition: page,
        data: const {},
        onSeededActionChecked: (_, _) async => true,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.text('手机号登录'));
  await tester.pumpAndSettle();
}

void main() {
  test('内联动作只引用本面板已声明的动作，尺寸与文案有上下限', () {
    final sheet = _parse(_sheet()).root as V2FormSheetSpec;
    expect(sheet.fields.first.action, 'sendCode');
    expect(sheet.fields[1].action, isEmpty);
    // 未声明尺寸时保持 null，渲染期回落 116x52。
    expect(sheet.actions.single.width, isNull);
    expect(sheet.actions.single.height, isNull);
    expect(sheet.actions.single.loadingText, isNull);

    expect(
      () => _parse(_sheet(field: _field(action: 'notDeclared'))),
      _viewInvalid(),
    );
    // 同一个动作不能内联到两个字段。
    expect(
      () => _parse(
        _sheet(
          field: _field(action: 'sendCode'),
          secondField: _codeField(action: 'sendCode'),
        ),
      ),
      _viewInvalid(),
    );
    expect(
      () => _parse(_sheet(actions: [_sendCodeAction(width: 20)])),
      _viewInvalid(),
    );
    expect(
      () => _parse(_sheet(actions: [_sendCodeAction(height: 200)])),
      _viewInvalid(),
    );
    expect(
      () => _parse(_sheet(actions: [_sendCodeAction(loadingText: '')])),
      _viewInvalid(),
    );

    final sized =
        _parse(
              _sheet(
                actions: [
                  _sendCodeAction(width: 116, height: 52, loadingText: '发送中'),
                ],
              ),
            ).root
            as V2FormSheetSpec;
    expect(sized.actions.single.width, 116);
    expect(sized.actions.single.height, 52);
    expect(sized.actions.single.loadingText, '发送中');
  });

  testWidgets('内联动作渲染成输入框右侧 116x52 描边按钮，其余字段仍整行', (tester) async {
    await _pumpPage(tester, _parse(_sheet()));
    await _openSheet(tester);

    expect(find.byType(TextField), findsNWidgets(2));
    // 手机号字段被包进 Expanded（与按钮同排），动态码字段没有。
    expect(
      find.ancestor(
        of: find.byType(TextField).first,
        matching: find.byType(Expanded),
      ),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: find.byType(TextField).last,
        matching: find.byType(Expanded),
      ),
      findsNothing,
    );
    final button = find.widgetWithText(OutlinedButton, '获取动态码');
    expect(button, findsOneWidget);
    expect(tester.getSize(button), const Size(116, 52));
    // 内联后不再出现第二条整行按钮。
    expect(find.text('获取动态码'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('内联按钮执行期间显示 spinner 与 loadingText，成功后走倒计时文案', (tester) async {
    final page = _parse(
      _sheet(
        actions: [_sendCodeAction(width: 116, height: 52, loadingText: '发送中')],
      ),
    );
    final gate = Completer<bool>();
    final seeds = <Map<String, Object?>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {},
          onSeededActionChecked: (action, seed) {
            seeds.add(seed);
            return gate.future;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openSheet(tester);
    await tester.enterText(find.byType(TextField).first, '13800138000');
    await tester.tap(find.widgetWithText(OutlinedButton, '获取动态码'));
    await tester.pump();

    expect(seeds, [
      {'phone': '13800138000', 'code': ''},
    ]);
    expect(
      find.descendant(
        of: find.byType(OutlinedButton),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(find.text('发送中'), findsOneWidget);
    // 执行期间按钮不可点。
    expect(
      tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
      isNull,
    );

    gate.complete(true);
    await tester.pump();
    await tester.pump();
    expect(find.text('重新发送(3s)'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('获取动态码'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
