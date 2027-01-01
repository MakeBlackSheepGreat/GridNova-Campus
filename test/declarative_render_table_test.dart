import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

/// 渲染表（nodeType → Renderer）的可回归证据：迁出的节点族仍然渲染成同样的东西，
/// 且未登记的类型继续走 _build 的 if 链（这里用 column 验证不回归）。
void main() {
  DeclarativeViews doc(Map<String, Object?> root) => DeclarativeViews.parse({
    'schemaVersion': 2,
    'pages': {
      'home': {'title': '页面', 'root': root},
    },
  });

  testWidgets('图标 / 徽标 / 留白经渲染表渲染', (tester) async {
    final page = doc({
      'type': 'column',
      'gap': 8,
      'children': [
        {'type': 'icon', 'name': 'school', 'size': 20},
        {'type': 'spacer', 'height': 12},
        {'type': 'badge', 'label': '需登录', 'tone': 'warning'},
      ],
    }).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: page, data: const {}),
      ),
    );
    // 图标名由宿主的 v2 图标表映射，这里只断言图标节点确实渲染出来。
    expect(find.byType(Icon), findsOneWidget);
    expect(find.text('需登录'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
