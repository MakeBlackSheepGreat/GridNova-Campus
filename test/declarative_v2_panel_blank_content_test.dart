import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

/// 空内容不渲染空框、也不占位。
///
/// 数据源卡在 `partial`（部分成功）状态下只剩标题行：正文的四条 `when` 一条都
/// 不命中。宿主旧实现里未命中的 `when` 返回零尺寸占位，但仍各领一份面板 `gap`，
/// 于是「只有标题行」的卡被撑成「标题行 + 4 条分支」的高度，真机上就是副标题下方
/// 那一段没有任何节点的空白。这里把三条口径锁住：
///
/// 1. 空占位既不画，也不吃 `gap`——卡片高度只由真实内容决定；
/// 2. 子节点全空的面板整块不渲染（不留一块只有底色和边框的空框）；
/// 3. 命中的分支里若只剩空内容，同样不画。
Map<String, Object?> _doc(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'home': {'title': '数据源', 'root': root},
  },
};

Map<String, Object?> _switchRow(String label) => {
  'type': 'switchRow',
  'label': label,
  'icon': 'school',
  'valueField': 'enabled',
};

Map<String, Object?> _deadWhen(String code) => {
  'type': 'when',
  'var': 'effectiveCode',
  'varEquals': code,
  'children': [
    {'type': 'styledText', 'value': code},
  ],
};

Future<void> _pump(WidgetTester tester, Map<String, Object?> root) async {
  final page = DeclarativeViews.parse(_doc(root)).page('home')!;
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5D78D6)),
      ),
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(400, 900),
          textScaler: TextScaler.linear(1.0),
        ),
        child: Scaffold(
          body: DeclarativePage(
            definition: page,
            data: const {'enabled': true, 'effectiveCode': 'none'},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

double _cardHeight(WidgetTester tester, String label) {
  final panel = find
      .ancestor(of: find.text(label), matching: find.byType(Container))
      .first;
  return tester.getSize(panel).height;
}

int _boxesWithRadius(double radius) {
  var count = 0;
  for (final element in find.byType(Container).evaluate()) {
    final decoration = (element.widget as Container).decoration;
    if (decoration is! BoxDecoration) continue;
    if (decoration.borderRadius == BorderRadius.circular(radius)) count++;
  }
  return count;
}

void main() {
  testWidgets('未命中的 when 不占面板间隙：卡片高度只由真实内容决定', (tester) async {
    await _pump(tester, {
      'type': 'column',
      'gap': 10,
      'children': [
        {
          'type': 'panel',
          'tone': 'surface',
          'radius': 13,
          'padding': 12,
          'gap': 8,
          'children': [_switchRow('只有标题行')],
        },
        {
          'type': 'panel',
          'tone': 'surface',
          'radius': 13,
          'padding': 12,
          'gap': 8,
          'children': [
            _switchRow('带四条空分支'),
            _deadWhen('syncing'),
            _deadWhen('failed'),
            _deadWhen('offline'),
            _deadWhen('needsLogin'),
          ],
        },
      ],
    });
    final bare = _cardHeight(tester, '只有标题行');
    final withDead = _cardHeight(tester, '带四条空分支');
    expect(
      withDead,
      bare,
      reason: '四条未命中的 when 既不该画，也不该各领一份 gap（8dp × 4 = 32dp 的空洞）',
    );
    expect(find.text('syncing'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('子节点全空的面板整块不渲染，不留空框', (tester) async {
    await _pump(tester, {
      'type': 'column',
      'gap': 10,
      'children': [
        {
          'type': 'panel',
          'tone': 'surface',
          'radius': 13,
          'padding': 12,
          'children': [_switchRow('有内容')],
        },
        {
          'type': 'panel',
          'tone': 'danger',
          'radius': 13,
          'padding': 12,
          'children': [_deadWhen('failed')],
        },
      ],
    });
    expect(_boxesWithRadius(13), 1, reason: '空面板连边框和底色都不该出现');
    expect(find.text('有内容'), findsOneWidget);
    expect(find.text('failed'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('命中的 when 里只剩空内容时也不画（半成功卡不再拖空洞）', (tester) async {
    await _pump(tester, {
      'type': 'panel',
      'tone': 'surface',
      'radius': 13,
      'padding': 12,
      'gap': 8,
      'children': [
        _switchRow('标题行'),
        {
          'type': 'when',
          'var': 'effectiveCode',
          'varEquals': 'partial',
          'children': [
            {
              'type': 'panel',
              'tone': 'neutral',
              'radius': 10,
              'padding': 8,
              'children': [_deadWhen('failed')],
            },
          ],
        },
      ],
    });
    expect(_boxesWithRadius(10), 0, reason: '内容全空的嵌套提示块不该画出空框');
    expect(tester.takeException(), isNull);
  });
}
