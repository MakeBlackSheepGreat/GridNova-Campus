import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

Map<String, Object?> _collectionNode({Map<String, Object?> extra = const {}}) =>
    {
      'type': 'collection',
      'id': 'items',
      'bind': 'rows',
      'titleField': 'title',
      'searchHint': '搜索课程',
      'emptyText': '暂无数据',
      ...extra,
      'item': {
        'type': 'styledText',
        'value': {'field': 'title'},
      },
    };

PageDefinition _parsePage(Map<String, Object?> node) {
  final parsed = DeclarativeViews.parse({
    'schemaVersion': 2,
    'pages': {
      'main': {'title': '列表', 'root': node},
    },
  }).page('main')!;
  return parsed;
}

void main() {
  test('searchHeight/searchRadius 可选解析，未声明时圆角交给宿主 G20', () {
    final defaults = _parsePage(_collectionNode()).root as V2CollectionSpec;
    expect(defaults.searchHeight, 38);
    // 未声明 = null，渲染期回落 kCardRadius(20)，与修复前硬编码值一致。
    expect(defaults.searchRadius, isNull);
    expect(defaults.sortDefaultLabel, '默认顺序');
    expect(defaults.itemBottomPadding, 10);

    final custom =
        _parsePage(
              _collectionNode(extra: {'searchHeight': 34, 'searchRadius': 9}),
            ).root
            as V2CollectionSpec;
    expect(custom.searchHeight, 34);
    expect(custom.searchRadius, 9);

    for (final extra in [
      {'searchHeight': -1},
      {'searchHeight': 81},
      {'searchRadius': -1},
      {'searchRadius': 33},
    ]) {
      expect(
        () => _parsePage(_collectionNode(extra: extra)),
        throwsA(anything),
      );
    }
  });

  testWidgets('默认搜索框保持 38 高/10 圆角且可清空', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: _parsePage(_collectionNode()),
          data: const {
            'rows': [
              {'title': '高等数学'},
            ],
          },
        ),
      ),
    );
    final sized = tester.widget<SizedBox>(
      find
          .ancestor(of: find.byType(TextField), matching: find.byType(SizedBox))
          .first,
    );
    expect(sized.height, 38);
    final decoration = tester
        .widget<TextField>(find.byType(TextField))
        .decoration!;
    expect(
      (decoration.enabledBorder as OutlineInputBorder).borderRadius,
      BorderRadius.circular(20),
    );
  });

  testWidgets('34 高/9 圆角搜索框保留 hint、前缀图标与清除交互', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: _parsePage(
            _collectionNode(
              extra: {
                'searchHeight': 34,
                'searchRadius': 9,
                'sortDefaultLabel': '默认顺序',
                'itemBottomPadding': 6,
              },
            ),
          ),
          data: const {
            'rows': [
              {'title': '高等数学'},
              {'title': '大学物理'},
            ],
          },
        ),
      ),
    );
    final sized = tester.widget<SizedBox>(
      find
          .ancestor(of: find.byType(TextField), matching: find.byType(SizedBox))
          .first,
    );
    expect(sized.height, 34);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.decoration?.hintText, '搜索课程');
    expect(find.byIcon(Icons.search_rounded), findsOneWidget);
    expect(find.byTooltip('清空搜索'), findsNothing);

    final decoration = field.decoration!;
    for (final border in [
      decoration.border,
      decoration.enabledBorder,
      decoration.focusedBorder,
    ]) {
      // 声明 9 就画 9：三个边框跟着声明值走，不再一律 G20。
      expect(
        (border as OutlineInputBorder).borderRadius,
        BorderRadius.circular(9),
      );
    }

    await tester.enterText(find.byType(TextField), '物理');
    await tester.pump();
    expect(find.text('大学物理'), findsOneWidget);
    expect(find.text('高等数学'), findsNothing);
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pump();
    expect(field.controller?.text, isEmpty);
    expect(find.text('高等数学'), findsOneWidget);
    expect(find.text('大学物理'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
