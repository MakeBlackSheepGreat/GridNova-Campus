import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

Map<String, Object?> _doc(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'home': {'title': '组件', 'root': root},
  },
};

void main() {
  testWidgets('v2 dialog 打开、携带字段输入运行动作并在弹窗内刷新结果', (tester) async {
    final doc = _doc({
      'type': 'dialog',
      'label': '预计成绩与目标绩点试算',
      'title': '绩点试算',
      'action': 'trial',
      'confirmLabel': '计算',
      'cancelLabel': '关闭',
      'fields': [
        {
          'name': 'targetGpa',
          'label': '目标绩点（0–5）',
          'default': '3.50',
          'keyboard': 'decimal',
        },
        {
          'name': 'projectedCredits',
          'label': '预计学分',
          'default': '3',
          'keyboard': 'decimal',
        },
        {
          'name': 'projectedScore',
          'label': '预计分数（0–100）',
          'default': '85',
          'keyboard': 'decimal',
        },
      ],
      'children': [
        {'type': 'styledText', 'value': '{{result}}'},
      ],
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    var data = <String, Object?>{'result': ''};
    String? capturedAction;
    Map<String, Object?>? capturedSeed;
    late StateSetter hostSetState;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            hostSetState = setState;
            return DeclarativePage(
              definition: page,
              data: data,
              onSeededAction: (action, seed) async {
                capturedAction = action;
                capturedSeed = seed;
                hostSetState(() {
                  data = {...data, 'result': '试算后绩点 3.01'};
                });
              },
            );
          },
        ),
      ),
    );
    expect(find.text('预计成绩与目标绩点试算'), findsOneWidget);
    await tester.tap(find.text('预计成绩与目标绩点试算'));
    await tester.pumpAndSettle();
    expect(find.text('绩点试算'), findsOneWidget);
    expect(find.text('关闭'), findsOneWidget);
    expect(find.text('计算'), findsOneWidget);
    expect(find.text('3.50'), findsOneWidget);
    expect(find.text('85'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '3.6');
    await tester.tap(find.text('计算'));
    await tester.pumpAndSettle();
    expect(capturedAction, 'trial');
    expect(capturedSeed, {
      'targetGpa': '3.6',
      'projectedCredits': '3',
      'projectedScore': '85',
    });
    expect(find.text('试算后绩点 3.01'), findsOneWidget);

    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.text('试算后绩点 3.01'), findsNothing);
  });

  testWidgets('v2 sheet 显示标题与子节点内容', (tester) async {
    final doc = _doc({
      'type': 'sheet',
      'label': '再加一项',
      'title': '安排复习',
      'children': [
        {'type': 'styledText', 'value': 'sheet-body'},
      ],
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: page, data: const {}),
      ),
    );
    expect(find.text('sheet-body'), findsNothing);
    await tester.tap(find.text('再加一项'));
    await tester.pumpAndSettle();
    expect(find.text('安排复习'), findsOneWidget);
    expect(find.text('sheet-body'), findsOneWidget);
  });

  testWidgets('v2 link 渲染外链按钮且非法站点在解析期拒绝', (tester) async {
    final doc = _doc({
      'type': 'link',
      'label': '招生简章',
      'url': 'https://example.com/notice',
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: page, data: const {}),
      ),
    );
    expect(find.text('招生简章'), findsOneWidget);

    final bad = _doc({
      'type': 'link',
      'label': '坏链接',
      'url': 'ftp://example.com',
    });
    expect(() => DeclarativeViews.parse(bad), throwsA(isA<PluginFailure>()));
  });

  testWidgets('v2 calendar 渲染月份与标记并切换上下月', (tester) async {
    final doc = _doc({
      'type': 'calendar',
      'month': '{{month}}',
      'marks': 'marks',
      'id': 'cal',
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {
            'month': '2026-12',
            'marks': [
              {'date': '2026-12-25', 'tone': 'warning'},
              {'date': '2026-12-31', 'tone': 'success'},
            ],
          },
        ),
      ),
    );
    expect(find.text('2026 年 12 月'), findsOneWidget);
    expect(find.text('25'), findsOneWidget);
    expect(find.text('31'), findsOneWidget);
    expect(find.text('一'), findsOneWidget);
    expect(find.text('日'), findsOneWidget);

    await tester.tap(find.byTooltip('下一月'));
    await tester.pumpAndSettle();
    expect(find.text('2027 年 1 月'), findsOneWidget);
    await tester.tap(find.byTooltip('上一月'));
    await tester.pumpAndSettle();
    expect(find.text('2026 年 12 月'), findsOneWidget);

    await tester.tap(find.text('25'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('v2 dialog 非法字段名在解析期拒绝', () {
    final doc = _doc({
      'type': 'dialog',
      'label': '坏弹窗',
      'fields': [
        {'name': '1bad', 'label': '字段', 'default': '1'},
      ],
    });
    expect(() => DeclarativeViews.parse(doc), throwsA(isA<PluginFailure>()));
  });

  testWidgets('v2 onLoad 动作在页面展示后自动执行一次', (tester) async {
    final doc = {
      'schemaVersion': 2,
      'pages': {
        'home': {
          'title': '自动刷新',
          'onLoad': 'refresh',
          'root': {'type': 'styledText', 'value': 'ok'},
        },
      },
    };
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
    await tester.pump();
    await tester.pump();
    expect(actions, ['refresh']);
    await tester.pump();
    expect(actions, ['refresh']);
  });

  testWidgets('v2 onTick 按固定间隔重复执行动作并在销毁时停止', (tester) async {
    final doc = {
      'schemaVersion': 2,
      'pages': {
        'home': {
          'title': '定时刷新',
          'onTick': 'refresh',
          'tickSeconds': 5,
          'root': {'type': 'styledText', 'value': 'ok'},
        },
      },
    };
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
    expect(actions, isEmpty);
    await tester.pump(const Duration(seconds: 4));
    expect(actions, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(actions, ['refresh']);
    await tester.pump(const Duration(seconds: 5));
    expect(actions, ['refresh', 'refresh']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('v2 onTick 在 TickerMode 关闭的隐藏路由不执行', (tester) async {
    final doc = {
      'schemaVersion': 2,
      'pages': {
        'home': {
          'title': '定时刷新',
          'onTick': 'refresh',
          'tickSeconds': 5,
          'root': {'type': 'styledText', 'value': 'ok'},
        },
      },
    };
    final page = DeclarativeViews.parse(doc).page('home')!;
    final actions = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: TickerMode(
          enabled: false,
          child: DeclarativePage(
            definition: page,
            data: const {},
            onAction: actions.add,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 10));
    expect(actions, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('动作来源区分 onLoad、onTick 与同名按钮点击', (tester) async {
    final doc = {
      'schemaVersion': 2,
      'pages': {
        'home': {
          'title': '动作来源',
          'onLoad': 'refresh',
          'onTick': 'refresh',
          'tickSeconds': 5,
          'root': {
            'type': 'column',
            'children': [
              {'type': 'button', 'label': '手动刷新', 'action': 'refresh'},
            ],
          },
        },
      },
    };
    final page = DeclarativeViews.parse(doc).page('home')!;
    final actions = <(String, DeclarativeActionSource)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'triggerSource': 'onLoad'},
          onActionWithSource: (action, source) {
            actions.add((action, source));
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(actions, [('refresh', DeclarativeActionSource.onLoad)]);

    await tester.pump(const Duration(seconds: 5));
    expect(actions, [
      ('refresh', DeclarativeActionSource.onLoad),
      ('refresh', DeclarativeActionSource.onTick),
    ]);

    await tester.tap(find.text('手动刷新'));
    await tester.pump();
    expect(actions, [
      ('refresh', DeclarativeActionSource.onLoad),
      ('refresh', DeclarativeActionSource.onTick),
      ('refresh', DeclarativeActionSource.user),
    ]);
    await tester.pumpWidget(const SizedBox());
  });

  test('v2 onTick 间隔低于 5 秒在解析期拒绝', () {
    final doc = {
      'schemaVersion': 2,
      'pages': {
        'home': {
          'title': '坏定时刷新',
          'onTick': 'refresh',
          'tickSeconds': 4,
          'root': {'type': 'styledText', 'value': 'ok'},
        },
      },
    };
    expect(() => DeclarativeViews.parse(doc), throwsA(isA<PluginFailure>()));
  });

  testWidgets('v2 when 支持按变量值条件渲染', (tester) async {
    final doc = _doc({
      'type': 'when',
      'var': 'trialReachable',
      'varEquals': '不可达',
      'children': [
        {'type': 'styledText', 'value': '按输入学分计算，目标超过五分制上限'},
      ],
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'trialReachable': '可达'},
        ),
      ),
    );
    expect(find.text('按输入学分计算，目标超过五分制上限'), findsNothing);
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'trialReachable': '不可达'},
        ),
      ),
    );
    expect(find.text('按输入学分计算，目标超过五分制上限'), findsOneWidget);
  });

  testWidgets('v2 when varNotEquals 在数值不等时渲染、相等时隐藏', (tester) async {
    final doc = _doc({
      'type': 'when',
      'var': 'examOngoingCount',
      'varNotEquals': 0,
      'children': [
        {'type': 'styledText', 'value': '进行中 · {{examOngoingCount}}'},
      ],
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'examOngoingCount': 0},
        ),
      ),
    );
    expect(find.text('进行中 · 0'), findsNothing);
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'examOngoingCount': 2},
        ),
      ),
    );
    expect(find.text('进行中 · 2'), findsOneWidget);
  });

  testWidgets('v2 when varNotEquals 支持文本与布尔目标值', (tester) async {
    final doc = _doc({
      'type': 'column',
      'children': [
        {
          'type': 'when',
          'var': 'examScope',
          'varNotEquals': '全部考试',
          'children': [
            {'type': 'styledText', 'value': '已筛选学期范围'},
          ],
        },
        {
          'type': 'when',
          'var': 'syncBusy',
          'varNotEquals': true,
          'children': [
            {'type': 'styledText', 'value': '空闲可同步'},
          ],
        },
      ],
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'examScope': '2026-2027-1', 'syncBusy': false},
        ),
      ),
    );
    expect(find.text('已筛选学期范围'), findsOneWidget);
    expect(find.text('空闲可同步'), findsOneWidget);
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'examScope': '全部考试', 'syncBusy': true},
        ),
      ),
    );
    expect(find.text('已筛选学期范围'), findsNothing);
    expect(find.text('空闲可同步'), findsNothing);
  });

  test('v2 when varEquals 与 varNotEquals 同时出现时在解析期拒绝', () {
    final doc = _doc({
      'type': 'when',
      'var': 'examOngoingCount',
      'varEquals': 0,
      'varNotEquals': 1,
      'children': [
        {'type': 'styledText', 'value': 'x'},
      ],
    });
    expect(() => DeclarativeViews.parse(doc), throwsA(isA<PluginFailure>()));
  });

  test('v2 when var 缺少比较值或比较值类型非法时在解析期拒绝', () {
    final missing = _doc({
      'type': 'when',
      'var': 'examOngoingCount',
      'children': [
        {'type': 'styledText', 'value': 'x'},
      ],
    });
    expect(
      () => DeclarativeViews.parse(missing),
      throwsA(isA<PluginFailure>()),
    );
    final wrongType = _doc({
      'type': 'when',
      'var': 'examOngoingCount',
      'varNotEquals': [0],
      'children': [
        {'type': 'styledText', 'value': 'x'},
      ],
    });
    expect(
      () => DeclarativeViews.parse(wrongType),
      throwsA(isA<PluginFailure>()),
    );
  });

  testWidgets('v2 toggle 切换状态并驱动 when 分支', (tester) async {
    final doc = _doc({
      'type': 'column',
      'children': [
        {
          'type': 'toggle',
          'id': 'hideGrades',
          'label': '隐藏成绩',
          'altLabel': '显示成绩',
        },
        {
          'type': 'when',
          'toggle': 'hideGrades',
          'equals': true,
          'children': [
            {'type': 'styledText', 'value': '成绩明细已隐藏'},
          ],
        },
        {
          'type': 'when',
          'toggle': 'hideGrades',
          'equals': false,
          'children': [
            {'type': 'styledText', 'value': '成绩明细 13'},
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
    expect(find.text('隐藏成绩'), findsOneWidget);
    expect(find.text('成绩明细 13'), findsOneWidget);
    expect(find.text('成绩明细已隐藏'), findsNothing);
    await tester.tap(find.text('隐藏成绩'));
    await tester.pumpAndSettle();
    expect(find.text('显示成绩'), findsOneWidget);
    expect(find.text('成绩明细已隐藏'), findsOneWidget);
    expect(find.text('成绩明细 13'), findsNothing);
  });

  testWidgets('v2 styledText 的 color 支持绑定变量', (tester) async {
    final doc = _doc({
      'type': 'styledText',
      'value': '92.0',
      'style': 'title',
      'color': {'field': 'scoreTone'},
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'scoreTone': 'success'},
        ),
      ),
    );
    final text = tester.widget<Text>(find.text('92.0'));
    expect(text.style?.color, const Color(0xFF237A52));
  });

  testWidgets('v2 行内按钮 seed 把行字段作为种子变量传给动作', (tester) async {
    final doc = _doc({
      'type': 'collection',
      'id': 'tasks',
      'bind': 'tasks',
      'emptyText': '空',
      'titleField': 'title',
      'item': {
        'type': 'button',
        'label': '删除',
        'action': 'removeReview',
        'seed': {'eventId': 'id'},
      },
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    String? action;
    Map<String, Object?>? seed;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {
            'tasks': [
              {'id': 'c1', 'title': '复习'},
            ],
          },
          onSeededAction: (value, values) async {
            action = value;
            seed = values;
          },
        ),
      ),
    );
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(action, 'removeReview');
    expect(seed, {'eventId': 'c1'});
  });

  testWidgets('v2 dialog closeOnConfirm 在动作完成后关闭弹窗', (tester) async {
    final doc = _doc({
      'type': 'dialog',
      'label': '安排复习',
      'title': '安排复习',
      'action': 'addReview',
      'closeOnConfirm': true,
      'successMessage': '复习任务已添加',
      'confirmLabel': '保存',
      'cancelLabel': '取消',
      'fields': [
        {
          'name': 'reviewDate',
          'label': '日期',
          'default': '',
          'keyboard': 'text',
        },
      ],
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    var called = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {},
          onSeededAction: (action, seed) async {
            called++;
          },
        ),
      ),
    );
    await tester.tap(find.text('安排复习'));
    await tester.pumpAndSettle();
    expect(find.text('保存'), findsOneWidget);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(called, 1);
    expect(find.text('保存'), findsNothing);
    expect(find.text('复习任务已添加'), findsOneWidget);
  });

  testWidgets('v2 dialog altWhen 为 true 时显示替代入口文案', (tester) async {
    final doc = _doc({
      'type': 'dialog',
      'label': '安排复习',
      'altLabel': '再加一项',
      'altWhen': 'hasReviewTasks',
      'action': 'addReview',
      'confirmLabel': '保存',
      'fields': [
        {'name': 'reviewDate', 'label': '日期', 'default': ''},
      ],
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'hasReviewTasks': false},
        ),
      ),
    );
    expect(find.text('安排复习'), findsOneWidget);
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'hasReviewTasks': true},
        ),
      ),
    );
    expect(find.text('再加一项'), findsOneWidget);
  });

  testWidgets('v2 when var 在 collection 行内优先取行字段', (tester) async {
    final doc = _doc({
      'type': 'collection',
      'id': 'terms',
      'bind': 'terms',
      'emptyText': '空',
      'titleField': 'name',
      'item': {
        'type': 'column',
        'gap': 4,
        'children': [
          {
            'type': 'styledText',
            'value': {'field': 'name'},
          },
          {
            'type': 'when',
            'var': 'tagText',
            'varEquals': '当前',
            'children': [
              {'type': 'badge', 'label': '当前', 'tone': 'accent'},
            ],
          },
        ],
      },
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {
            'terms': [
              {'name': '2026-2027-1', 'tagText': '当前'},
              {'name': '2027-2028-1', 'tagText': ''},
            ],
          },
        ),
      ),
    );
    expect(find.text('2026-2027-1'), findsOneWidget);
    expect(find.text('当前'), findsOneWidget);
  });

  testWidgets('v2 长页面可滚动：根列自动包裹 SingleChildScrollView', (tester) async {
    final doc = _doc({
      'type': 'column',
      'gap': 8,
      'children': [
        for (var i = 0; i < 40; i++) {'type': 'styledText', 'value': 'row-$i'},
      ],
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: page, data: const {}),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    final beforeTop = tester.getTopLeft(find.text('row-0')).dy;
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    final afterTop = tester.getTopLeft(find.text('row-0')).dy;
    expect(afterTop, lessThan(beforeTop));
    expect(tester.takeException(), isNull);
  });
}
