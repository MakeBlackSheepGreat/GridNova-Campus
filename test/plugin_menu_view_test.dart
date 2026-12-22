import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

void main() {
  const source =
      '{"schemaVersion":1,"pages":{"directory":{"title":"校本菜单","root":{"type":"menu","title":"教务入口","groups":[{"title":"更多","order":20,"items":[{"label":"服务大厅","order":5},"旧教务"]},{"title":"常用","order":10,"items":[{"label":"实验教务","order":20},{"label":"新教务","order":10},"旧教务"]}]}}}}';
  test('二级菜单按插件 order 稳定排序：先分组，再排序二级项，同 order 保留声明顺序', () {
    final views = DeclarativeViews.parse(jsonDecode(source));
    final root = views.page('directory')!.root as MenuSpec;
    expect(root.groups.map((g) => g.title), ['常用', '更多']);
    expect(root.groups.first.items, ['旧教务', '新教务', '实验教务']);
    expect(root.groups.last.items, ['旧教务', '服务大厅']);
  });
  testWidgets('宿主渲染折叠式二级菜单并可展开看到排序后的菜单项', (tester) async {
    final views = DeclarativeViews.parse(jsonDecode(source));
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: views.page('directory')!,
          data: const {},
        ),
      ),
    );
    expect(find.text('教务入口'), findsOneWidget);
    expect(find.text('常用'), findsOneWidget);
    expect(find.text('新教务'), findsNothing);
    await tester.tap(find.text('常用'));
    await tester.pumpAndSettle();
    expect(find.text('新教务'), findsOneWidget);
    expect(find.text('旧教务'), findsOneWidget);
    expect(find.text('实验教务'), findsOneWidget);
  });
}
