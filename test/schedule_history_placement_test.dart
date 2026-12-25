import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/ui/settings_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:gridnova_campus/ui/state/schedule_edit_history.dart';
import 'package:gridnova_campus/ui/widgets/timetable_settings_page.dart';
import 'package:provider/provider.dart';

void main() {
  setUp(() async => appPlugins.detachStore());
  tearDown(() async => appPlugins.detachStore());

  Widget host(AppState state, Widget home) =>
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(home: home),
      );

  testWidgets('设置首页不显示最近操作，历史入口位于课表页设置并可撤销重做', (tester) async {
    final state = _FakeHistoryAppState();
    addTearDown(state.dispose);

    tester.view.physicalSize = const Size(1080, 7200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host(state, const Scaffold(body: SettingsPage())));
    await tester.pump();
    expect(find.text('最近操作'), findsNothing);
    expect(find.text('暂无排程编辑记录'), findsNothing);

    await tester.pumpWidget(host(state, const TimetableSettingsPage()));
    await tester.pumpAndSettle();
    expect(find.text('最近操作'), findsOneWidget);
    expect(find.text('实验报告提交'), findsOneWidget);

    final startEntries = state.recentEdits.toList();
    final undoButton = find.widgetWithText(TextButton, '撤销');
    final redoButton = find.widgetWithText(TextButton, '重做');
    await tester.ensureVisible(undoButton);
    expect(tester.widget<TextButton>(undoButton).onPressed, isNotNull);
    expect(startEntries, hasLength(1));
    await tester.tap(undoButton);
    await tester.pumpAndSettle();
    expect(find.text('实验报告提交'), findsNothing);
    expect(find.text('暂无排程编辑记录'), findsOneWidget);
    expect(tester.widget<TextButton>(redoButton).onPressed, isNotNull);

    await tester.tap(redoButton);
    await tester.pumpAndSettle();
    expect(find.text('实验报告提交'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('AI 撤销提示文案指向课表外观中的最近操作', () async {
    final sourceAiChat = File('lib/ui/ai_chat_page.dart').readAsStringSync();
    final sourceWorkbench = File(
      'lib/ui/agent_workbench_page.dart',
    ).readAsStringSync();
    for (final source in [sourceAiChat, sourceWorkbench]) {
      expect(source, contains('课表 → 课表外观 → 最近操作'));
      expect(source, isNot(contains('设置 → 最近操作')));
    }
    final rulesSource = File(
      'lib/plugins/agent/local_rules_copilot.dart',
    ).readAsStringSync();
    expect(rulesSource, contains('课表 → 课表外观 → 最近操作'));
    expect(rulesSource, isNot(contains('设置 → 最近操作')));
  });

  test('插件 0.1.38 视图保留 0.1.37 并补齐紧凑综合页与进行中分组', () {
    const base = 'third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2';
    final oldDir = Directory('$base/0.1.37');
    expect(oldDir.existsSync(), isTrue);
    final oldViews =
        jsonDecode(File('${oldDir.path}/views.json').readAsStringSync())
            as Map<String, Object?>;
    final newViews =
        jsonDecode(File('$base/0.1.38/views.json').readAsStringSync())
            as Map<String, Object?>;
    expect(oldViews, isNot(same(newViews)));
    expect(
      File('$base/0.1.37/manifest.json').readAsStringSync(),
      contains('"version": "0.1.37"'),
    );

    final parsed = DeclarativeViews.parse(newViews);
    final hub = parsed.page('hub')!;
    expect(hub.titleSize, 19);
    expect(parsed.page('academics'), isNotNull);
  });

  testWidgets('0.1.38 综合页与进行中考试组在声明式页面中可渲染', (tester) async {
    const base = 'third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2';
    final newViews =
        jsonDecode(File('$base/0.1.38/views.json').readAsStringSync())
            as Map<String, Object?>;
    final parsed = DeclarativeViews.parse(newViews);
    final hub = parsed.page('hub')!;
    final academics = parsed.page('academics')!;
    final hubData = <String, Object?>{
      'hubOrder': const <String>[],
      'hubPinned': const <String>[],
      'hubHidden': const <String>[],
    };
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: hub, data: hubData),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('综合'), findsOneWidget);
    expect(find.text('管理综合页'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final baseExamData = <String, Object?>{
      'hasAnyExam': true,
      'examSemesterOptions': [
        {'value': '', 'label': '全部考试'},
      ],
      'examSemesterScope': '',
      'orphanReviews': const [],
      'hasNextExam': false,
      'examOngoing': [
        {
          'courseName': '数据结构与算法',
          'dateShort': '12/26',
          'weekdayName': '周六',
          'weekText': '第17周',
          'timeRange': '09:00-11:00',
          'locationLine': '东区一教',
          'dayText': '进行中',
        },
      ],
      'examOngoingCount': 1,
      'examUpcoming': const [],
      'examUpcomingCount': 0,
      'examPending': const [],
      'examPendingCount': 0,
      'examFinished': const [],
      'examFinishedCount': 0,
    };
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: academics, data: baseExamData),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('考试'));
    await tester.pumpAndSettle();
    expect(find.text('进行中 · 1'), findsOneWidget);
    expect(find.text('数据结构与算法'), findsOneWidget);
    for (final hiddenLabel in ['即将开始 · 0', '时间待确认 · 0', '已结束 · 0']) {
      expect(
        find.text(hiddenLabel),
        findsNothing,
        reason: '$hiddenLabel 空组应整组隐藏',
      );
    }

    final emptyOngoingData = {
      ...baseExamData,
      'examOngoing': const [],
      'examOngoingCount': 0,
      'examUpcoming': [
        {
          'courseName': '高等数学',
          'dateShort': '12/28',
          'weekdayName': '周一',
          'weekText': '第18周',
          'timeRange': '09:00-11:00',
          'locationLine': '西区二教',
          'dayText': '2天后',
        },
      ],
      'examUpcomingCount': 1,
    };
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: academics, data: emptyOngoingData),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('进行中 · 0'), findsNothing);
    expect(find.text('暂无进行中的考试'), findsNothing);
    expect(find.text('即将开始 · 1'), findsOneWidget);
    expect(find.text('高等数学'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _FakeHistoryAppState extends AppState {
  List<ScheduleEditEntry> _entries = [_entry('实验报告提交')];

  static ScheduleEditEntry _entry(String title) => ScheduleEditEntry(
    id: 'e1',
    kind: ScheduleEditKind.calendarAdd,
    title: title,
    detail: '12月28日 09:00',
    timestamp: DateTime(2026, 12, 26, 12),
    before: _emptySnapshot(),
    after: _emptySnapshot(),
  );

  static ScheduleEditSnapshot _emptySnapshot() =>
      ScheduleEditSnapshot.capture(VaultDocument());

  @override
  List<ScheduleEditEntry> get recentEdits => List.unmodifiable(_entries);

  @override
  bool get canUndoEdit => _entries.isNotEmpty;

  @override
  bool get canRedoEdit => _redo.isNotEmpty;

  final List<ScheduleEditEntry> _redo = [];

  @override
  Future<bool> undoLastEdit() async {
    if (_entries.isEmpty) return false;
    final entry = _entries.first;
    _entries = const [];
    _redo.add(entry);
    notifyListeners();
    return true;
  }

  @override
  Future<bool> redoLastEdit() async {
    if (_redo.isEmpty) return false;
    final entry = _redo.removeLast();
    _entries = [entry];
    notifyListeners();
    return true;
  }
}
