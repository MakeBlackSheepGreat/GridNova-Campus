import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/ui/widgets/plugin_interaction_dialogs.dart';
import 'package:gridnova_campus/ui/widgets/theme_page_kit.dart';

const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAAXNSR0IArs4c6QAAAARnQU1B'
    'AACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAANSURBVBhXY4iqOPEfAAVkApqVM3uN'
    'AAAAAElFTkSuQmCC';

const _hint = '请输入统一身份认证的图形验证码';

FlowCaptchaChallenge _challenge({List<int>? bytes, String hint = _hint}) {
  return FlowCaptchaChallenge(
    imageBytes: Uint8List.fromList(bytes ?? base64Decode(_pngBase64)),
    hint: hint,
  );
}

Future<Future<String?>> _openDialog(
  WidgetTester tester,
  FlowCaptchaChallenge challenge,
) async {
  await tester.pumpWidget(
    const MaterialApp(
      home: Scaffold(body: Center(child: Text('host'))),
    ),
  );
  final result = showPluginCaptchaDialog(
    tester.element(find.text('host')),
    challenge,
  );
  await tester.pumpAndSettle();
  return result;
}

Future<void> _cancel(WidgetTester tester, Future<String?> result) async {
  await tester.tap(find.text('取消'));
  await tester.pumpAndSettle();
  expect(await result, isNull);
}

void main() {
  testWidgets('遮罩不可关闭，标题、图标与 hint 按基准展示', (tester) async {
    final result = await _openDialog(tester, _challenge());

    expect(find.byIcon(Icons.verified_user_outlined), findsOneWidget);
    expect(find.text('需要验证码'), findsOneWidget);
    expect(find.text('请输入验证码'), findsNothing);
    expect(find.text(_hint), findsOneWidget);

    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.text('需要验证码'), findsOneWidget);

    await _cancel(tester, result);
  });

  testWidgets('图片区为 78 高白底同心圆角并包含验证码图片', (tester) async {
    final result = await _openDialog(tester, _challenge());
    final imageArea = find.byKey(const ValueKey('plugin-captcha-image'));

    expect(imageArea, findsOneWidget);
    expect(tester.getSize(imageArea).height, 78);

    final container = tester.widget<Container>(imageArea);
    final decoration = container.decoration! as BoxDecoration;
    expect(decoration.color, Colors.white);
    // 弹窗 G20、内容内距 24 → 内层按同心公式取 4，与描边一起贴内。
    // 弹窗圆角 G20、内容内缩 24，按同心公式落到底限 6（见 theme_page_kit）。
    expect(
      decoration.borderRadius,
      BorderRadius.circular(concentricRadius(24)),
    );
    expect(decoration.border, isA<Border>());
    expect(container.clipBehavior, Clip.antiAlias);

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.fit, BoxFit.contain);
    expect(image.gaplessPlayback, isTrue);

    await _cancel(tester, result);
  });

  testWidgets('空图片字节显示获取失败，不显示解码失败文案', (tester) async {
    final result = await _openDialog(tester, _challenge(bytes: const []));

    expect(find.text('验证码图片获取失败'), findsOneWidget);
    expect(find.text('图片无法显示'), findsNothing);
    expect(find.byType(Image), findsNothing);

    await _cancel(tester, result);
  });

  testWidgets('图片解码失败显示图片无法显示，不显示获取失败文案', (tester) async {
    final result = await _openDialog(
      tester,
      _challenge(bytes: const [1, 2, 3, 4]),
    );

    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();

    expect(find.text('图片无法显示'), findsOneWidget);
    expect(find.text('验证码图片获取失败'), findsNothing);

    await _cancel(tester, result);
  });

  testWidgets('输入仅保留字母数字、最多 8 位，回车提交 trim 后文本', (tester) async {
    final result = await _openDialog(tester, _challenge());
    final field = find.byType(TextField);
    final textField = tester.widget<TextField>(field);

    expect(textField.maxLength, 8);
    expect(textField.textCapitalization, TextCapitalization.characters);
    expect(textField.keyboardType, TextInputType.text);
    expect(textField.textAlign, TextAlign.center);
    expect(textField.style?.fontSize, 20);
    expect(textField.style?.letterSpacing, 6);
    expect(textField.style?.fontWeight, FontWeight.w600);
    expect(textField.decoration?.hintText, '输入图中字符');
    expect(textField.decoration?.counterText, '');
    expect(textField.inputFormatters, isNotEmpty);
    expect(textField.focusNode?.hasFocus, isTrue);

    await tester.enterText(field, 'a1-_b2 c3d4e5f6g7');
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, 'a1b2c3d4');

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(await result, 'a1b2c3d4');
    expect(find.text('需要验证码'), findsNothing);
  });

  testWidgets('空白输入不提交，确定返回 trim 后文本，按钮文案为确定', (tester) async {
    final result = await _openDialog(tester, _challenge());
    var completed = false;
    result.then((_) => completed = true);

    expect(find.text('确定'), findsOneWidget);
    expect(find.text('确认'), findsNothing);

    await tester.enterText(find.byType(TextField), ' -_ ');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(completed, isFalse);
    expect(find.text('需要验证码'), findsOneWidget);

    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(completed, isFalse);
    expect(find.text('需要验证码'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Ab12');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(await result, 'Ab12');
  });

  testWidgets('取消不提交，已有输入也返回 null', (tester) async {
    final result = await _openDialog(tester, _challenge());

    await tester.enterText(find.byType(TextField), 'Ab12');
    await _cancel(tester, result);
  });

  testWidgets('320dp 窄屏布局不溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final result = await _openDialog(tester, _challenge());

    expect(tester.takeException(), isNull);
    expect(find.text('需要验证码'), findsOneWidget);
    expect(find.text('取消'), findsOneWidget);
    expect(find.text('确定'), findsOneWidget);

    await _cancel(tester, result);
  });
}
