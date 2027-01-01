import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

/// groupedCollection.expandAll（协议 1.41.0）。
///
/// 学分页的分组值来自数据（性质/学期），作者无法在 initialExpanded 里枚举；
/// v5.1.1 对应页面是所有分组直接铺开显示。默认全折叠会让真机上只看到几个
/// 标题，用户读成「这个筛选下没有课程」。
Map<String, Object?> _doc({required bool expandAll}) => {
  'schemaVersion': 2,
  'pages': {
    'home': {
      'title': '学分',
      'root': {
        'type': 'groupedCollection',
        'id': 'creditGroups',
        'bind': 'planCourses',
        'expandAll': expandAll,
        'sumField': 'credit',
        'dimensions': [
          {
            'label': '按性质',
            'field': 'natureGroup',
            'order': ['必修', '限选'],
          },
        ],
        'item': {
          'type': 'styledText',
          'value': {'field': 'courseName'},
        },
      },
    },
  },
};

const _rows = [
  {'courseName': 'A 课程', 'natureGroup': '必修', 'credit': 3},
  {'courseName': 'B 课程', 'natureGroup': '限选', 'credit': 2},
];

Future<void> _pump(WidgetTester tester, Map<String, Object?> doc) async {
  final page = DeclarativeViews.parse(doc).page('home')!;
  await tester.pumpWidget(
    MaterialApp(
      home: DeclarativePage(definition: page, data: const {'planCourses': _rows}),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('expandAll 缺省 false，显式布尔可读，非布尔拒绝', () {
    final off =
        DeclarativeViews.parse(_doc(expandAll: false)).page('home')!.root
            as V2GroupedCollectionSpec;
    final on =
        DeclarativeViews.parse(_doc(expandAll: true)).page('home')!.root
            as V2GroupedCollectionSpec;
    expect(off.expandAll, isFalse);
    expect(on.expandAll, isTrue);

    final raw = _doc(expandAll: true);
    final root = (raw['pages']! as Map)['home']! as Map;
    (root['root']! as Map)['expandAll'] = 'yes';
    expect(
      () => DeclarativeViews.parse(raw),
      throwsA(
        isA<PluginFailure>().having((f) => f.code, 'code', 'VIEW_INVALID'),
      ),
    );
  });

  testWidgets('expandAll 为 true：两组课程直接可见', (tester) async {
    await _pump(tester, _doc(expandAll: true));
    expect(find.text('A 课程'), findsOneWidget);
    expect(find.text('B 课程'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('expandAll 缺省：分组折叠，需要点开才看到课程', (tester) async {
    await _pump(tester, _doc(expandAll: false));
    expect(find.text('A 课程'), findsNothing);
    expect(find.text('B 课程'), findsNothing);
    await tester.tap(find.text('必修'));
    await tester.pumpAndSettle();
    expect(find.text('A 课程'), findsOneWidget);
  });
}
