import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/ui/widgets/theme_page_kit.dart';

Map<String, Object?> _page(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'main': {'title': '学期', 'root': root},
  },
};

Map<String, Object?> _select(Map<String, Object?> extra) => {
  'type': 'column',
  'children': [
    {
      'type': 'select',
      'options': ['全部修读记录', '2026-2027学年第一学期'],
      'valueField': 'value',
      'labelField': 'label',
      'selected': 'scope',
      'seedField': 'scope',
      ...extra,
    },
  ],
};

V2SelectSpec _spec(Map<String, Object?> extra) {
  final page = DeclarativeViews.parse(_page(_select(extra))).page('main')!;
  return (page.root as V2ColumnSpec).children.single as V2SelectSpec;
}

Future<void> _pump(WidgetTester tester, Map<String, Object?> extra) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8)),
      ),
      home: DeclarativePage(
        definition: DeclarativeViews.parse(_page(_select(extra))).page('main')!,
        data: const {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('select 的新增形态参数都可选，默认值保持既有行为', () {
    final spec = _spec(const {});
    expect(spec.tooltip, isNull);
    expect(spec.triggerRadius, isNull);
    expect(spec.menuRadius, isNull);
    expect(spec.menuOffsetX, isNull);
    expect(spec.menuOffsetY, isNull);
    expect(spec.checkBold, isFalse);

    final declared = _spec(const {
      'compact': true,
      'tooltip': '切换学期',
      'triggerRadius': 11,
      'menuRadius': 13,
      'menuOffsetX': -2,
      'menuOffsetY': 44,
      'checkBold': true,
    });
    expect(declared.tooltip, '切换学期');
    expect(declared.triggerRadius, 11);
    expect(declared.menuRadius, 13);
    expect(declared.menuOffsetX, -2);
    expect(declared.menuOffsetY, 44);
    expect(declared.checkBold, isTrue);
  });

  test('select 形态参数越界在解析期被拒绝', () {
    void rejects(Map<String, Object?> extra, String reason) {
      expect(
        () => DeclarativeViews.parse(_page(_select(extra))),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
        ),
        reason: reason,
      );
    }

    rejects(const {'triggerRadius': 32.1}, 'triggerRadius 上限 32');
    rejects(const {'triggerRadius': -1}, 'triggerRadius 不接受负数');
    rejects(const {'menuRadius': 40}, 'menuRadius 上限 32');
    rejects(const {'menuOffsetY': 81}, 'menuOffsetY 上限 80');
    rejects(const {'menuOffsetX': -81}, 'menuOffsetX 下限 -80');
    rejects(const {'tooltip': ''}, 'tooltip 不接受空串');
    rejects({'tooltip': 'x' * 41}, 'tooltip 上限 40 字');
    rejects(const {'checkBold': 'true'}, 'checkBold 须为布尔值');
  });

  testWidgets('triggerRadius 渲染到触发胶囊，上限钳制到 G20', (tester) async {
    BorderRadiusGeometry? triggerRadius(WidgetTester tester) {
      final container = tester.widget<Container>(
        find
            .ancestor(
              of: find.byType(DropdownButton<String>),
              matching: find.byType(Container),
            )
            .first,
      );
      return (container.decoration! as BoxDecoration).borderRadius;
    }

    await _pump(tester, const {'compact': true, 'triggerRadius': 11});
    expect(triggerRadius(tester), BorderRadius.circular(11));

    await _pump(tester, const {'compact': true, 'triggerRadius': 30});
    expect(triggerRadius(tester), BorderRadius.circular(kCardRadius));

    // 未声明保持既有同心角（G20 − 3）。
    await _pump(tester, const {'compact': true});
    expect(triggerRadius(tester), BorderRadius.circular(kCardRadius - 3));
  });

  testWidgets('menuRadius 渲染到菜单，未声明仍为 kCardRadius', (tester) async {
    await _pump(tester, const {'compact': true, 'menuRadius': 13});
    expect(
      tester
          .widget<DropdownButton<String>>(find.byType(DropdownButton<String>))
          .borderRadius,
      BorderRadius.circular(13),
    );

    await _pump(tester, const {'compact': true});
    expect(
      tester
          .widget<DropdownButton<String>>(find.byType(DropdownButton<String>))
          .borderRadius,
      BorderRadius.circular(kCardRadius),
    );
  });

  testWidgets('tooltip 包住触发胶囊，紧凑与非紧凑形态都生效', (tester) async {
    await _pump(tester, const {'compact': true, 'tooltip': '切换学期'});
    expect(
      tester
          .widget<Tooltip>(
            find.ancestor(
              of: find.byType(DropdownButton<String>),
              matching: find.byType(Tooltip),
            ),
          )
          .message,
      '切换学期',
    );

    await _pump(tester, const {'tooltip': '课程性质'});
    expect(
      tester
          .widget<Tooltip>(
            find.ancestor(
              of: find.byType(InputDecorator),
              matching: find.byType(Tooltip),
            ),
          )
          .message,
      '课程性质',
    );
  });

  testWidgets('非紧凑 select 声明 tooltip 后不再渲染浮动 label', (tester) async {
    await _pump(tester, const {'label': '切换学期'});
    expect(
      tester
          .widget<InputDecorator>(find.byType(InputDecorator))
          .decoration
          .labelText,
      '切换学期',
    );

    await _pump(tester, const {'label': '切换学期', 'tooltip': '切换学期'});
    expect(
      tester
          .widget<InputDecorator>(find.byType(InputDecorator))
          .decoration
          .labelText,
      isNull,
    );
    expect(find.text('切换学期'), findsNothing);
  });

  testWidgets('声明 menuOffset 时改用带 offset 的 PopupMenuButton 弹出菜单', (
    tester,
  ) async {
    await _pump(tester, const {'compact': true, 'menuOffsetY': 44});
    expect(find.byType(DropdownButton<String>), findsNothing);
    final trigger = find.byType(PopupMenuButton<String>);
    expect(
      tester.widget<PopupMenuButton<String>>(trigger).offset,
      const Offset(0, 44),
    );

    await tester.tap(trigger);
    await tester.pumpAndSettle();
    // 选中项带勾、未选中项不带勾。
    expect(
      find.byKey(const ValueKey<String>('v2-select-menu-item-全部修读记录')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('菜单相对触发器的下移量等于 menuOffsetY', (tester) async {
    Future<double> menuTopFor(double offsetY) async {
      await _pump(tester, {'compact': true, 'menuOffsetY': offsetY});
      final triggerBottom = tester.getBottomLeft(
        find.byType(PopupMenuButton<String>),
      );
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      final item = tester.getTopLeft(
        find.byKey(
          const ValueKey<String>('v2-select-menu-item-2026-2027学年第一学期'),
        ),
      );
      final dy = item.dy - triggerBottom.dy;
      // 关掉菜单，避免影响下一次 pump。
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      return dy;
    }

    final base = await menuTopFor(0);
    final shifted = await menuTopFor(44);
    expect(shifted - base, closeTo(44, 0.5));
  });

  testWidgets('checkBold 给选中项加勾选与加粗，默认不加', (tester) async {
    await _pump(tester, const {'compact': true, 'checkBold': true});
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_rounded), findsWidgets);
    final menuItem = tester.widget<Text>(find.text('2026-2027学年第一学期').last);
    expect(menuItem.style?.fontWeight, FontWeight.w400);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // 默认（checkBold 未声明）菜单项不带勾。
    await _pump(tester, const {'compact': true});
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_rounded), findsNothing);
  });
}
