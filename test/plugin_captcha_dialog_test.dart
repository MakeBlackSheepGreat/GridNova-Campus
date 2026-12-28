import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/ui/widgets/plugin_interaction_dialogs.dart';

/// 图形验证码输入框的提交归一化回归：键盘的 TextCapitalization 只影响输入法提示，
/// 不改实际值，所以小写输入必须由提交侧统一转大写。
Future<void> _openCaptchaDialog(
  WidgetTester tester,
  void Function(String?) onResult,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async {
                final result = await showPluginCaptchaDialog(
                  context,
                  FlowCaptchaChallenge(
                    imageBytes: Uint8List(0),
                    hint: '请输入图中字符',
                  ),
                );
                onResult(result);
              },
              child: const Text('打开验证码'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开验证码'));
  await tester.pumpAndSettle();
  expect(find.byType(PluginCaptchaDialog), findsOneWidget);
}

void main() {
  testWidgets('小写与首尾空格输入在提交时归一化为大写', (tester) async {
    String? result;
    await _openCaptchaDialog(tester, (value) => result = value);

    await tester.enterText(find.byType(TextField), ' ab12cd ');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(result, 'AB12CD');
    expect(find.byType(PluginCaptchaDialog), findsNothing);
  });

  testWidgets('非字母数字仍被输入过滤拦住且最多 8 位', (tester) async {
    String? result;
    await _openCaptchaDialog(tester, (value) => result = value);

    await tester.enterText(find.byType(TextField), 'a-b_1!2@cd3efghi');
    await tester.pump();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'ab12cd3e');

    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(result, 'AB12CD3E');
  });

  testWidgets('键盘回车提交同样转成大写', (tester) async {
    String? result;
    await _openCaptchaDialog(tester, (value) => result = value);

    await tester.enterText(find.byType(TextField), 'xy9z');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(result, 'XY9Z');
    expect(find.byType(PluginCaptchaDialog), findsNothing);
  });
}
