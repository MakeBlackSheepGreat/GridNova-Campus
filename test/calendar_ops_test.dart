import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/calendar_metrics.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unused');
}

const _builtinTerms = [
  {'id': '2026-2027-1', 'startDate': '2026-08-31', 'totalWeeks': 20},
  {'id': '2026-2027-2', 'startDate': '2027-02-22', 'totalWeeks': 20},
  {'id': '2027-2028-1', 'startDate': '2027-08-30', 'totalWeeks': 20},
];

const _holidays = [
  {'name': '中秋节', 'start': '2026-09-15', 'end': '2026-09-15'},
  {'name': '国庆节', 'start': '2026-10-01', 'end': '2026-10-07'},
  {'name': '元旦', 'start': '2027-01-01', 'end': '2027-01-01'},
];

void main() {
  test('computeSemesterOverview 合并同步与内置学期并标注当前/内置校历', () {
    final overview = computeSemesterOverview(
      semesters: const [
        {
          'id': '2026-2027-1',
          'name': '2026-2027学年第一学期',
          'startDate': '2026-09-01T00:00:00.000',
          'totalWeeks': 20,
        },
      ],
      builtin: _builtinTerms,
      activeId: '2026-2027-1',
      now: DateTime(2026, 12, 24),
    );
    expect(overview['month'], '2026-12');
    final list = (overview['list']! as List).cast<Map>();
    expect(list, hasLength(3));
    // 当前学期置顶，其余按开始日期倒序（未来学期不再压到最前）。
    expect(list.map((e) => e['id']), [
      '2026-2027-1',
      '2027-2028-1',
      '2026-2027-2',
    ]);
    final active = list[0];
    expect(active['synced'], isTrue);
    expect(active['tagText'], '当前');
    expect(active['subtitle'], '9/1 开学 · 共 20 周 · 1/18 结束');
    expect(active['startMonth'], '2026-09');
    final newest = list[1];
    expect(newest['synced'], isFalse);
    expect(newest['name'], '2027-2028学年第一学期');
    expect(newest['subtitle'], '内置校历 · 8/30 开学 · 共 20 周 · 1/16 结束');
    final second = list[2];
    expect(second['subtitle'], '内置校历 · 2/22 开学 · 共 20 周 · 7/11 结束');

    final preserved = computeSemesterOverview(
      semesters: const [],
      builtin: _builtinTerms,
      now: DateTime(2026, 12, 24),
      monthIn: '2027-03',
    );
    expect(preserved['month'], '2027-03');
  });

  test('computeHolidayOverview 生成放假日标记与未来假期列表', () {
    final october = computeHolidayOverview(
      holidays: _holidays,
      month: '2026-10',
      now: DateTime(2026, 9, 20),
    );
    final marks = (october['marks']! as List).cast<Map>();
    expect(marks, hasLength(7));
    expect(marks.first['date'], '2026-10-01');
    expect(marks.last['date'], '2026-10-07');
    expect(marks.first['tone'], 'danger');
    final upcoming = (october['upcoming']! as List).cast<Map>();
    expect(upcoming.map((e) => e['name']), ['国庆节', '元旦']);
    expect(upcoming[0]['rangeText'], '10/1–10/7');
    expect(upcoming[0]['daysText'], '7 天');
    expect(upcoming[1]['rangeText'], '2027/1/1');
    expect(upcoming[1]['daysText'], '1 天');

    final december = computeHolidayOverview(
      holidays: _holidays,
      month: '2026-12',
      now: DateTime(2026, 12, 24),
    );
    expect(december['marks'], isEmpty);
    final future = (december['upcoming']! as List).cast<Map>();
    expect(future.map((e) => e['name']), ['元旦']);
  });

  test('flow v2 semester_overview 与 holiday_overview 通过 runFlow 输出', () async {
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.calendar',
      'name': '校历演示',
      'description': 'calendar overview',
      'functionType': 'page',
      'category': 'tools',
      'version': '0.1.0',
      'hostRange': '>=1.0.0 <2.0.0',
      'license': 'MIT',
      'permissions': <Object?>[],
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
      ],
    };
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'preview': {
          'id': 'preview',
          'steps': [
            {'id': 's', 'op': 'set', 'value': 'ok', 'saveAs': 'status'},
          ],
        },
        'run': {
          'id': 'run',
          'steps': [
            {
              'id': 'so',
              'op': 'semester_overview',
              'semesters': 'semesters',
              'builtin': 'builtinTerms',
              'now': 'now',
              'activeId': 'activeSemesterId',
              'monthIn': 'calendarMonth',
              'saveListAs': 'termEntries',
              'saveMonthAs': 'calendarMonth',
            },
            {
              'id': 'ho',
              'op': 'holiday_overview',
              'holidays': 'holidays',
              'month': 'calendarMonth',
              'now': 'now',
              'saveMarksAs': 'calendarMarks',
              'saveUpcomingAs': 'upcomingHolidays',
            },
            {
              'id': 'e1',
              'op': 'emit',
              'input': 'termEntries',
              'saveAs': 'termEntries',
            },
            {
              'id': 'e2',
              'op': 'emit',
              'input': 'calendarMonth',
              'saveAs': 'calendarMonth',
            },
            {
              'id': 'e3',
              'op': 'emit',
              'input': 'calendarMarks',
              'saveAs': 'calendarMarks',
            },
            {
              'id': 'e4',
              'op': 'emit',
              'input': 'upcomingHolidays',
              'saveAs': 'upcomingHolidays',
            },
          ],
        },
      },
    };
    final views = {
      'schemaVersion': 2,
      'pages': {
        'home': {
          'title': '校历',
          'actions': {'run': 'run'},
          'root': {'type': 'styledText', 'value': 'ok'},
        },
      },
    };
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(manifest),
      flowsSource: jsonEncode(flows),
      viewsSource: jsonEncode(views),
    );
    final out = await plugin.runFlow(
      'run',
      broker: HostBroker(
        transport: _NoTransport(),
        grants: {
          plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
        },
      ),
      prompts: (_) async => {},
      initialVars: const {
        'semesters': [
          {
            'id': '2026-2027-1',
            'name': '2026-2027学年第一学期',
            'startDate': '2026-09-01T00:00:00.000',
            'totalWeeks': 20,
          },
        ],
        'builtinTerms': _builtinTerms,
        'holidays': _holidays,
        'activeSemesterId': '2026-2027-1',
        'now': '2026-10-02T08:00:00',
      },
    );
    expect((out['termEntries']! as List), hasLength(3));
    expect(out['calendarMonth'], '2026-10');
    final marks = (out['calendarMarks']! as List).cast<Map>();
    expect(marks, hasLength(7));
    final upcoming = (out['upcomingHolidays']! as List).cast<Map>();
    expect(upcoming.map((e) => e['name']), ['国庆节', '元旦']);
  });
}
