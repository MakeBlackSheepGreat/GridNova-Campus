import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

/// 本轮补齐的 8 个图标名（G-06 / G-32 / E-11 / E-15 / C-33 / L-19 / L-20）。
const _newIcons = <String, IconData>{
  'insightsOutlined': Icons.insights_outlined,
  'eventBusy': Icons.event_busy_outlined,
  'addTask': Icons.add_task_rounded,
  'calculate': Icons.calculate_outlined,
  'pictureAsPdf': Icons.picture_as_pdf_outlined,
  'ruleFolder': Icons.rule_folder_outlined,
  'notifications': Icons.notifications_outlined,
  'eventAvailable': Icons.event_available_rounded,
};

Map<String, Object?> _page(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'main': {'title': '图标', 'root': root},
  },
};

Map<String, Object?> _iconNode(String name) => {
  'type': 'column',
  'children': [
    {'type': 'icon', 'name': name, 'size': 20},
  ],
};

Future<void> _pump(WidgetTester tester, String name) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8)),
      ),
      home: DeclarativePage(
        definition: DeclarativeViews.parse(
          _page(_iconNode(name)),
        ).page('main')!,
        data: const {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('图标名单只有一份常量，解析与渲染共用同一张表', () {
    // 白名单与字形映射共用 kV2IconData：表里的每个名字都必须能解析。
    expect(kV2IconData, isNotEmpty);
    for (final name in kV2IconData.keys) {
      final parsed = DeclarativeViews.parse(
        _page(_iconNode(name)),
      ).page('main');
      expect(parsed, isNotNull, reason: '图标名 $name 应在解析期被接受');
    }
    // 映射表的值全部是真图标，没有兜底圆点混进来。
    for (final entry in kV2IconData.entries) {
      expect(entry.value, isNot(Icons.circle_outlined));
    }
  });

  test('本轮 8 个图标名全部在解析期被接受', () {
    for (final name in _newIcons.keys) {
      final page = DeclarativeViews.parse(_page(_iconNode(name))).page('main')!;
      final column = page.root as V2ColumnSpec;
      expect((column.children.single as V2IconSpec).name, name);
    }
  });

  test('未登记的名字仍在解析期被拒绝', () {
    expect(
      () => DeclarativeViews.parse(_page(_iconNode('notAnIcon'))),
      throwsA(
        isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
      ),
    );
  });

  testWidgets('本轮 8 个图标名都能渲染出对应的非空 IconData', (tester) async {
    for (final entry in _newIcons.entries) {
      await _pump(tester, entry.key);
      final icon = tester.widget<Icon>(find.byType(Icon));
      expect(icon.icon, entry.value, reason: '图标名 ${entry.key} 的字形');
      expect(icon.icon!.codePoint, greaterThan(0));
    }
  });
}
