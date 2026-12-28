import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/exam_metrics.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unused');
}

Map<String, Object?> _doc(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'home': {'title': '日期组件', 'root': root},
  },
};

String _isoDate(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

void main() {
  testWidgets('v2 dialog 日期字段使用系统日期选择器并回填种子', (tester) async {
    final doc = _doc({
      'type': 'dialog',
      'label': '安排复习',
      'title': '安排复习',
      'action': 'addReview',
      'confirmLabel': '保存',
      'closeOnConfirm': true,
      'fields': [
        {
          'name': 'reviewDate',
          'label': '复习日期',
          'default': {'field': 'reviewDefaultDate'},
          'min': {'field': 'todayDate'},
          'max': {'field': 'nextExamDate'},
          'keyboard': 'date',
          'help': '选择复习日期',
        },
        {
          'name': 'reviewStart',
          'label': '开始时间',
          'default': '19:00',
          'keyboard': 'time',
          'help': '选择开始时间',
        },
      ],
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    Map<String, Object?>? captured;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {
            'reviewDefaultDate': '2026-12-22',
            'todayDate': '2026-12-20',
            'nextExamDate': '2026-12-25',
          },
          onSeededAction: (action, seed) async {
            expect(action, 'addReview');
            captured = seed;
          },
        ),
      ),
    );
    await tester.tap(find.text('安排复习'));
    await tester.pumpAndSettle();
    expect(find.text('2026-12-22'), findsOneWidget);
    expect(find.text('19:00'), findsOneWidget);
    expect(find.byTooltip('选择日期'), findsOneWidget);
    expect(find.byTooltip('选择时间'), findsOneWidget);

    await tester.tap(find.byTooltip('选择日期'));
    await tester.pumpAndSettle();
    expect(find.text('选择复习日期'), findsOneWidget);
    await tester.tap(find.text('23'));
    await tester.pump();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('2026-12-23'), findsOneWidget);

    await tester.tap(find.byTooltip('选择时间'));
    await tester.pumpAndSettle();
    expect(find.text('选择开始时间'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(captured, {'reviewDate': '2026-12-23', 'reviewStart': '19:00'});
  });

  test('v2 dialog 日期字段拒绝非法的键盘类型与越界配置', () {
    final badKeyboard = _doc({
      'type': 'dialog',
      'label': '坏日期',
      'fields': [
        {
          'name': 'reviewDate',
          'label': '复习日期',
          'default': '',
          'keyboard': 'datetime',
        },
      ],
    });
    expect(
      () => DeclarativeViews.parse(badKeyboard),
      throwsA(isA<PluginFailure>()),
    );
  });

  test('date_math 支持日期偏移、按今日下限钳制与 ISO 输出', () async {
    final flow = DeclarativeFlow.fromDocument({
      'schemaVersion': 2,
      'flows': {
        'date': {
          'id': 'date',
          'steps': [
            {
              'id': 'offset',
              'op': 'date_math',
              'input': 'examAt',
              'offsetDays': -3,
              'format': 'isoDate',
              'saveAs': 'reviewDate',
            },
            {
              'id': 'clamp',
              'op': 'date_math',
              'input': 'oldExam',
              'offsetDays': -3,
              'clampMinToday': true,
              'format': 'isoDate',
              'saveAs': 'clamped',
            },
            {
              'id': 'today',
              'op': 'date_math',
              'offsetDays': 0,
              'format': 'isoDate',
              'saveAs': 'todayDate',
            },
            {
              'id': 'empty',
              'op': 'date_math',
              'input': 'missingDate',
              'offsetDays': 0,
              'format': 'isoDate',
              'saveAs': 'emptyDate',
            },
            {
              'id': 'e1',
              'op': 'emit',
              'input': 'reviewDate',
              'saveAs': 'reviewDate',
            },
            {'id': 'e2', 'op': 'emit', 'input': 'clamped', 'saveAs': 'clamped'},
            {
              'id': 'e3',
              'op': 'emit',
              'input': 'todayDate',
              'saveAs': 'todayDate',
            },
            {
              'id': 'e4',
              'op': 'emit',
              'input': 'emptyDate',
              'saveAs': 'emptyDate',
            },
          ],
        },
      },
    }, 'date');
    final result = await flow.run(
      broker: HostBroker(transport: _NoTransport(), grants: const {}),
      pluginId: 'org.demo.date',
      prompts: (_) async => const {},
      initialVars: const {
        'examAt': '2026-12-24T10:00:00',
        'oldExam': '2020-01-01T00:00:00',
        'missingDate': '',
      },
    );
    final now = DateTime.now();
    expect(result.outputs['reviewDate'], '2026-12-21');
    expect(result.outputs['clamped'], _isoDate(now));
    expect(result.outputs['todayDate'], _isoDate(now));
    expect(result.outputs['emptyDate'], '');
  });

  testWidgets('v2 select 渲染动态选项、当前选中值并提交字段种子', (tester) async {
    final doc = _doc({
      'type': 'select',
      'label': '考试范围',
      'bind': 'scopeOptions',
      'valueField': 'value',
      'labelField': 'label',
      'selected': 'scope',
      'action': 'setScope',
      'seedField': 'scope',
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    String? action;
    Map<String, Object?>? seed;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {
            'scope': 's1',
            'scopeOptions': [
              {'value': '', 'label': '全部考试'},
              {'value': 's1', 'label': '2026-2027学年第一学期'},
            ],
          },
          onSeededAction: (value, values) async {
            action = value;
            seed = values;
          },
        ),
      ),
    );
    expect(find.text('考试范围'), findsOneWidget);
    expect(find.text('2026-2027学年第一学期'), findsOneWidget);
    final dropdown = tester.widget<DropdownButton<String>>(
      find.byType(DropdownButton<String>),
    );
    expect(dropdown.value, 's1');
    dropdown.onChanged!('');
    await tester.pumpAndSettle();
    expect(action, 'setScope');
    expect(seed, {'scope': ''});
  });

  test('exam_overview 学期选项仅含真有考试的学期并按开始日期倒序筛选', () {
    final exams = [
      {
        'id': 'e1',
        'semesterId': 's1',
        'courseName': '高数',
        'examDate': '2026-12-26T00:00:00.000',
        'startTime': '09:00',
        'endTime': '11:00',
      },
      {
        'id': 'e2',
        'semesterId': 's1',
        'courseName': '英语',
        'examDate': '2026-12-27T00:00:00.000',
        'startTime': '09:00',
        'endTime': '11:00',
      },
      {
        'id': 'e3',
        'semesterId': 's2',
        'courseName': '线性代数',
        'examDate': '2027-01-06T00:00:00.000',
        'startTime': '09:00',
        'endTime': '11:00',
      },
    ];
    final semesters = [
      {
        'id': 's0',
        'name': '无考试学期',
        'startDate': '2026-02-01T00:00:00.000',
        'totalWeeks': 20,
      },
      {
        'id': 's1',
        'name': '第一学期',
        'startDate': '2026-09-01T00:00:00.000',
        'totalWeeks': 20,
      },
      {
        'id': 's2',
        'name': '第二学期',
        'startDate': '2027-02-01T00:00:00.000',
        'totalWeeks': 20,
      },
    ];
    final now = DateTime(2026, 12, 24, 9);
    final all = computeExamOverview(
      exams: exams,
      semesters: semesters,
      now: now,
    );
    expect(all['semesterOptions'], [
      {'value': '', 'label': '全部考试'},
      {'value': 's2', 'label': '第二学期'},
      {'value': 's1', 'label': '第一学期'},
    ]);
    expect(all['semesterScope'], '');
    expect(all['hasAnyExam'], isTrue);
    expect(all['all'], hasLength(3));

    final filtered = computeExamOverview(
      exams: exams,
      semesters: semesters,
      now: now,
      semesterScope: 's1',
    );
    expect(filtered['semesterScope'], 's1');
    expect(filtered['all'], hasLength(2));
    expect(
      (filtered['all']! as List).every(
        (item) => (item as Map)['semesterId'] == 's1',
      ),
      isTrue,
    );

    final invalid = computeExamOverview(
      exams: exams,
      semesters: semesters,
      now: now,
      semesterScope: 'missing',
    );
    expect(invalid['semesterScope'], '');
    expect(invalid['all'], hasLength(3));
  });
}
