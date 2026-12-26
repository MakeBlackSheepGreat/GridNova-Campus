import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

Map<String, Object?> _viewsDoc(Map<String, Object?> pages) => {
  'schemaVersion': 2,
  'pages': pages,
};

PageDefinition _trialPage() {
  return DeclarativeViews.parse(
    _viewsDoc({
      'home': {
        'title': '成绩',
        'root': {
          'type': 'column',
          'children': [
            {
              'type': 'dialog',
              'label': '预计成绩与目标绩点试算',
              'title': '绩点试算',
              'action': 'trialGpa',
              'confirmLabel': '计算',
              'cancelLabel': '关闭',
              'fields': [
                {
                  'name': 'targetGpa',
                  'label': '目标绩点（0–5）',
                  'default': '3.50',
                  'keyboard': 'decimal',
                  'min': '0',
                  'max': '5',
                  'errorText': '请输入有效数字',
                  'rangeErrorText': '请检查目标绩点、课程学分和预计分数范围',
                },
                {
                  'name': 'projectedCredits',
                  'label': '预计课程学分',
                  'default': '3',
                  'keyboard': 'decimal',
                  'min': '0',
                  'exclusiveMin': true,
                  'errorText': '请输入有效数字',
                  'rangeErrorText': '请检查目标绩点、课程学分和预计分数范围',
                },
                {
                  'name': 'projectedScore',
                  'label': '预计分数（0–100）',
                  'default': '85',
                  'keyboard': 'decimal',
                  'min': '0',
                  'max': '100',
                  'errorText': '请输入有效数字',
                  'rangeErrorText': '请检查目标绩点、课程学分和预计分数范围',
                },
              ],
              'children': [
                {
                  'type': 'when',
                  'var': 'trialDone',
                  'varEquals': 'yes',
                  'children': [
                    {'type': 'styledText', 'value': '试算后绩点 {{trialProjected}}'},
                  ],
                },
              ],
            },
          ],
        },
      },
    }),
  ).page('home')!;
}

Future<void> _pumpTrialPage(
  WidgetTester tester, {
  required Future<bool> Function(String, Map<String, Object?>) onAction,
  required Map<String, Object?> data,
  required void Function(Map<String, Object?>) onUpdateData,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: StatefulBuilder(
        builder: (context, setState) {
          return DeclarativePage(
            definition: _trialPage(),
            data: data,
            onSeededActionChecked: (action, seed) async {
              final ok = await onAction(action, seed);
              if (ok) {
                setState(() {
                  data = {...data, ...onResultSeed};
                  onUpdateData(data);
                });
              }
              return ok;
            },
          );
        },
      ),
    ),
  );
}

const Map<String, Object?> onResultSeed = {
  'trialDone': 'yes',
  'trialProjected': '3.01',
};

void main() {
  group('dialog 通用数字与区间校验（G-37/G-38）', () {
    for (final bad in [
      ('abc', '请输入有效数字'),
      ('NaN', '请输入有效数字'),
      ('Infinity', '请输入有效数字'),
      ('-Infinity', '请输入有效数字'),
      ('', '请输入有效数字'),
      ('5.01', '请检查目标绩点、课程学分和预计分数范围'),
      ('-0.1', '请检查目标绩点、课程学分和预计分数范围'),
    ]) {
      testWidgets('targetGpa=${bad.$1} 本地拦截且不发起动作', (tester) async {
        var calls = 0;
        var data = <String, Object?>{
          'trialDone': 'yes',
          'trialProjected': '2.50',
        };
        await _pumpTrialPage(
          tester,
          data: data,
          onUpdateData: (next) => data = next,
          onAction: (_, _) async {
            calls++;
            return true;
          },
        );
        await tester.tap(find.text('预计成绩与目标绩点试算'));
        await tester.pumpAndSettle();
        // 首次打开不带旧试算结果。
        expect(find.textContaining('试算后绩点'), findsNothing);

        // 先做一次成功计算，确认结果出现。
        await tester.tap(find.text('计算'));
        await tester.pumpAndSettle();
        expect(calls, 1);
        expect(find.text('试算后绩点 3.01'), findsOneWidget);

        await tester.enterText(find.byType(TextField).first, bad.$1);
        await tester.tap(find.text('计算'));
        await tester.pumpAndSettle();
        expect(calls, 1, reason: '非法输入不得调用 onSeededAction');
        expect(find.text(bad.$2), findsOneWidget);
        expect(find.text('试算后绩点 3.01'), findsNothing, reason: '失败立即隐藏旧结果');
      });
    }

    testWidgets('学分 exclusiveMin=0、分数 0..100 边界按闭区间与开区间判定', (tester) async {
      var calls = 0;
      var data = <String, Object?>{};
      await _pumpTrialPage(
        tester,
        data: data,
        onUpdateData: (next) => data = next,
        onAction: (_, _) async {
          calls++;
          return true;
        },
      );
      await tester.tap(find.text('预计成绩与目标绩点试算'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);

      await tester.enterText(fields.at(1), '0');
      await tester.tap(find.text('计算'));
      await tester.pumpAndSettle();
      expect(find.text('请检查目标绩点、课程学分和预计分数范围'), findsOneWidget);
      expect(calls, 0);

      await tester.enterText(fields.at(2), '101');
      await tester.enterText(fields.at(1), '3');
      await tester.tap(find.text('计算'));
      await tester.pumpAndSettle();
      expect(calls, 0);

      await tester.enterText(fields.at(2), '100');
      await tester.enterText(fields.at(0), '5');
      await tester.tap(find.text('计算'));
      await tester.pumpAndSettle();
      expect(calls, 1);
    });

    testWidgets('键盘类型 number 拒绝小数点，重开恢复默认种子且不显示上次结果', (tester) async {
      final page = DeclarativeViews.parse(
        _viewsDoc({
          'home': {
            'title': '数字',
            'root': {
              'type': 'dialog',
              'label': '整数设置',
              'title': '整数设置',
              'action': 'save',
              'fields': [
                {
                  'name': 'count',
                  'label': '数量',
                  'default': '3',
                  'keyboard': 'number',
                  'min': '1',
                  'max': '10',
                },
              ],
              'children': [
                {'type': 'styledText', 'value': '已保存 {{savedCount}}'},
              ],
            },
          },
        }),
      ).page('home')!;
      final savedSeeds = <Map<String, Object?>>[];
      var data = <String, Object?>{};
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, outerSetState) {
              return StatefulBuilder(
                builder: (context, innerSetState) {
                  return DeclarativePage(
                    definition: page,
                    data: data,
                    onSeededAction: (action, seed) async {
                      savedSeeds.add(seed);
                      final next = {'savedCount': seed['count']};
                      innerSetState(() => data = next);
                      outerSetState(() => data = next);
                    },
                  );
                },
              );
            },
          ),
        ),
      );
      await tester.tap(find.text('整数设置'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '2.5');
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(savedSeeds, isEmpty);
      expect(find.text('请输入有效数字'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '4');
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(savedSeeds, hasLength(1));
      expect(find.text('已保存 4'), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('整数设置'));
      await tester.pumpAndSettle();
      expect(find.text('3'), findsOneWidget);
      expect(find.text('已保存 4'), findsNothing);
    });

    testWidgets('结果模板隔离不误伤普通静态条件、字段默认值与页面其它内容', (tester) async {
      final page = DeclarativeViews.parse(
        _viewsDoc({
          'home': {
            'title': '混合',
            'root': {
              'type': 'column',
              'children': [
                {'type': 'styledText', 'value': '页面外部结果 {{savedCount}}'},
                {
                  'type': 'dialog',
                  'label': '混合弹窗',
                  'title': '混合弹窗',
                  'action': 'save',
                  'fields': [
                    {'name': 'count', 'label': '数量', 'default': '3'},
                  ],
                  'children': [
                    {'type': 'styledText', 'value': '提示说明：填写数量后提交'},
                    {
                      'type': 'when',
                      'var': 'savedDone',
                      'varEquals': 'yes',
                      'children': [
                        {'type': 'styledText', 'value': '结果值 {{savedCount}}'},
                      ],
                    },
                    {
                      'type': 'when',
                      'var': 'plainStatic',
                      'varEquals': 'keep',
                      'children': [
                        {'type': 'styledText', 'value': '普通静态条件可见'},
                      ],
                    },
                  ],
                },
              ],
            },
          },
        }),
      ).page('home')!;
      var data = <String, Object?>{
        'savedDone': 'yes',
        'savedCount': '9',
        'plainStatic': 'keep',
      };
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              return DeclarativePage(
                definition: page,
                data: data,
                onSeededAction: (action, seed) async {
                  setState(() {
                    data = {
                      ...data,
                      'savedDone': 'yes',
                      'savedCount': seed['count'],
                    };
                  });
                },
              );
            },
          ),
        ),
      );
      expect(find.text('页面外部结果 9'), findsOneWidget);

      await tester.tap(find.text('混合弹窗'));
      await tester.pumpAndSettle();
      expect(find.text('提示说明：填写数量后提交'), findsOneWidget);
      expect(find.text('普通静态条件可见'), findsOneWidget);
      expect(find.text('结果值 9'), findsNothing);
      expect(find.text('结果值 '), findsNothing);
      expect(find.text('3'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '6');
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(find.text('结果值 6'), findsOneWidget);
      expect(find.text('页面外部结果 6'), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('页面外部结果 6'), findsOneWidget);
      await tester.tap(find.text('混合弹窗'));
      await tester.pumpAndSettle();
      expect(find.text('结果值 6'), findsNothing);
      expect(find.text('普通静态条件可见'), findsOneWidget);
    });

    testWidgets('动作返回 false 时清除旧结果并显示输入错误提示', (tester) async {
      var data = <String, Object?>{};
      await _pumpTrialPage(
        tester,
        data: data,
        onUpdateData: (next) => data = next,
        onAction: (_, _) async => false,
      );
      await tester.tap(find.text('预计成绩与目标绩点试算'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('计算'));
      await tester.pumpAndSettle();
      expect(find.text('请输入有效数字'), findsOneWidget);
      expect(find.textContaining('试算后绩点'), findsNothing);
    });

    testWidgets('既有未声明 errorText 的 date 弹窗兼容不变', (tester) async {
      final page = DeclarativeViews.parse(
        _viewsDoc({
          'home': {
            'title': '日期',
            'root': {
              'type': 'dialog',
              'label': '选日期',
              'title': '选日期',
              'action': 'pick',
              'closeOnConfirm': true,
              'fields': [
                {
                  'name': 'day',
                  'label': '日期',
                  'default': '2026-12-26',
                  'keyboard': 'date',
                },
              ],
            },
          },
        }),
      ).page('home')!;
      var called = false;
      await tester.pumpWidget(
        MaterialApp(
          home: DeclarativePage(
            definition: page,
            data: const {},
            onSeededAction: (_, _) async {
              called = true;
            },
          ),
        ),
      );
      await tester.tap(find.text('选日期'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(called, isTrue);
      expect(find.text('选日期'), findsOneWidget); // 页面入口按钮仍在
    });
  });

  group('子页导航滚动位置', () {
    testWidgets('首次打开子页置顶、返回恢复真实来路滚动位置', (tester) async {
      final views = DeclarativeViews.parse(
        _viewsDoc({
          'home': {
            'title': '主页',
            'routes': {'openChild': 'child'},
            'root': {
              'type': 'column',
              'children': [
                for (var i = 0; i < 40; i++)
                  {'type': 'styledText', 'value': '主页条目 $i'},
                {'type': 'button', 'label': '进入子页', 'action': 'openChild'},
              ],
            },
          },
          'child': {
            'title': '子页',
            'routes': {'back': 'home'},
            'root': {
              'type': 'column',
              'children': [
                {'type': 'styledText', 'value': '子页首行'},
                for (var i = 0; i < 30; i++)
                  {'type': 'styledText', 'value': '子页条目 $i'},
              ],
            },
          },
        }),
      );
      final home = views.page('home')!;
      final child = views.page('child')!;
      var current = home;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              return DeclarativePage(
                key: const ValueKey('host-page'),
                definition: current,
                data: const {},
                onActionWithSource: (action, _) {
                  setState(() {
                    if (action == 'openChild') current = child;
                    if (action == 'back') current = home;
                  });
                },
              );
            },
          ),
        ),
      );

      // 主页向下滚动，使底部「进入子页」按钮出现。
      await tester.scrollUntilVisible(
        find.text('进入子页'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final scrollableFinder = find.byType(SingleChildScrollView).first;
      final sourceScroll = tester.state<ScrollableState>(
        find
            .descendant(of: scrollableFinder, matching: find.byType(Scrollable))
            .first,
      );
      final sourceOffset = sourceScroll.position.pixels;
      expect(sourceOffset, greaterThan(0));

      await tester.tap(find.text('进入子页'));
      await tester.pumpAndSettle();
      expect(find.text('子页首行'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('子页首行')).dy,
        lessThan(tester.getBottomLeft(find.text('子页条目 0')).dy),
      );
      expect(tester.getTopLeft(find.text('子页首行')).dy, greaterThan(0));
      final childPos = tester
          .widget<SingleChildScrollView>(
            find.byType(SingleChildScrollView).first,
          )
          .controller!;
      expect(childPos.offset, 0);

      // 子页内滚动一段，返回后主页应恢复原来的真实滚动位置而非置顶或子页偏移。
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(childPos.offset, greaterThan(0));

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      final restored = tester
          .widget<SingleChildScrollView>(
            find.byType(SingleChildScrollView).first,
          )
          .controller!
          .offset;
      expect((restored - sourceOffset).abs(), lessThan(2.0));
    });
  });
}
