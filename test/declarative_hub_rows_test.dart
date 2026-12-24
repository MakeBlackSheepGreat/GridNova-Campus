import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';

Map<String, Object?> _doc(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'home': {'title': '综合', 'root': root},
  },
};

void main() {
  testWidgets('v2 actionRow 渲染图标、徽标、副标题并触发动作', (tester) async {
    final doc = _doc({
      'type': 'actionRow',
      'label': '新教务系统',
      'subtitle': '正方 jwglxt · 课表 / 成绩 / 考试',
      'icon': 'school',
      'badge': '需校园网 / aTrust',
      'badgeTone': 'warning',
      'trailingIcon': 'openInNew',
      'action': 'openCalendar',
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    final actions = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {},
          onAction: actions.add,
        ),
      ),
    );
    expect(find.text('新教务系统'), findsOneWidget);
    expect(find.text('需校园网 / aTrust'), findsOneWidget);
    expect(find.text('正方 jwglxt · 课表 / 成绩 / 考试'), findsOneWidget);
    expect(find.byIcon(Icons.school_outlined), findsOneWidget);
    expect(find.byIcon(Icons.open_in_new_rounded), findsOneWidget);
    await tester.tap(find.text('新教务系统'));
    expect(actions, ['openCalendar']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 sheet row 打开底部 sheet 并显示 chips', (tester) async {
    final doc = _doc({
      'type': 'column',
      'gap': 0,
      'children': [
        {
          'type': 'panel',
          'tone': 'card',
          'padding': 0,
          'gap': 0,
          'radius': 14,
          'children': [
            {
              'type': 'sheet',
              'variant': 'row',
              'label': '青义校区（油库） → 西山校区（行政楼）',
              'subtitle': '首班 7:20 · 末班 16:00 · 共 7 班',
              'icon': 'directionsBus',
              'trailingIcon': 'expandMore',
              'maxLines': 2,
              'title': '青义校区（油库） → 西山校区（行政楼）',
              'children': [
                {
                  'type': 'chips',
                  'items': ['7:20', '8:00', '9:20'],
                  'tone': 'accent',
                },
                {
                  'type': 'styledText',
                  'value': '法定节假日停运；如遇校内交通管制按保卫处路线运行',
                  'style': 'small',
                  'color': 'muted',
                },
              ],
            },
          ],
        },
      ],
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: page, data: const {}),
      ),
    );
    expect(find.text('首班 7:20 · 末班 16:00 · 共 7 班'), findsOneWidget);
    await tester.tap(find.text('青义校区（油库） → 西山校区（行政楼）'));
    await tester.pumpAndSettle();
    expect(find.text('7:20'), findsOneWidget);
    expect(find.text('8:00'), findsOneWidget);
    expect(find.text('9:20'), findsOneWidget);
    expect(find.text('法定节假日停运；如遇校内交通管制按保卫处路线运行'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 divider 支持缩进与粗细参数', (tester) async {
    final doc = _doc({
      'type': 'divider',
      'indent': 16,
      'endIndent': 16,
      'thickness': 0.5,
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: page, data: const {}),
      ),
    );
    final divider = tester.widget<Divider>(find.byType(Divider));
    expect(divider.indent, 16);
    expect(divider.endIndent, 16);
    expect(divider.thickness, 0.5);
  });

  test('v2 actionRow 拒绝非法 URL 协议', () {
    final doc = _doc({
      'type': 'actionRow',
      'label': '坏链接',
      'icon': 'link',
      'url': 'ftp://example.com',
    });
    expect(() => DeclarativeViews.parse(doc), throwsA(isA<PluginFailure>()));
  });
}
