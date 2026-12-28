import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unused');
}

class _FakeCalendar implements HostCalendarBridge {
  final List<Map<String, Object?>> added = [];
  final List<Map<String, Object?>> updated = [];
  final List<String> removed = [];

  @override
  Future<Map<String, Object?>> addEvent(Map<String, Object?> args) async {
    added.add(args);
    return {'ok': true};
  }

  @override
  Future<Map<String, Object?>> updateEvent(Map<String, Object?> args) async {
    updated.add(args);
    return {'ok': args['existingId'] == 'missing' ? false : true};
  }

  @override
  Future<bool> removeEvent(String id) async {
    removed.add(id);
    return true;
  }
}

ExternalPlugin _plugin({required bool dataWrite}) {
  final manifest = {
    'schemaVersion': 2,
    'id': 'org.demo.cal',
    'name': '日历演示',
    'description': 'calendar write',
    'functionType': 'page',
    'category': 'tools',
    'version': '0.1.0',
    'hostRange': '>=1.0.0 <2.0.0',
    'license': 'MIT',
    'permissions': [
      if (dataWrite) {'capability': 'data.write', 'origins': <Object?>[]},
    ],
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
      'addReview': {
        'id': 'addReview',
        'steps': [
          {
            'id': 't',
            'op': 'set',
            'value': '复习 {{nextExamCourse}}',
            'saveAs': 'reviewTitle',
          },
          {
            'id': 's',
            'op': 'set',
            'value': '{{reviewDate}}T{{reviewStart}}:00',
            'saveAs': 'reviewStartAt',
          },
          {
            'id': 'e',
            'op': 'set',
            'value': '{{reviewDate}}T{{reviewEnd}}:00',
            'saveAs': 'reviewEndAt',
          },
          {
            'id': 'add',
            'op': 'calendar_add_event',
            'title': 'reviewTitle',
            'startAt': 'reviewStartAt',
            'endAt': 'reviewEndAt',
            'relatedExamId': 'nextExamId',
            'relatedExamAt': 'nextExamStartsAt',
            'saveOkAs': 'reviewAdded',
          },
          {
            'id': 'o',
            'op': 'emit',
            'input': 'reviewAdded',
            'saveAs': 'reviewAdded',
          },
        ],
      },
      'removeReview': {
        'id': 'removeReview',
        'steps': [
          {
            'id': 'rm',
            'op': 'calendar_remove_event',
            'input': 'eventId',
            'saveOkAs': 'reviewRemoved',
          },
          {
            'id': 'o',
            'op': 'emit',
            'input': 'reviewRemoved',
            'saveAs': 'reviewRemoved',
          },
        ],
      },
      'updateReview': {
        'id': 'updateReview',
        'steps': [
          {
            'id': 'up',
            'op': 'calendar_update_event',
            'input': 'eventId',
            'startAt': 'rescheduleStartAt',
            'saveOkAs': 'reviewUpdated',
            'saveErrorAs': 'reviewUpdateError',
          },
          {
            'id': 'o',
            'op': 'emit',
            'input': 'reviewUpdated',
            'saveAs': 'reviewUpdated',
          },
          {
            'id': 'e',
            'op': 'emit',
            'input': 'reviewUpdateError',
            'saveAs': 'reviewUpdateError',
          },
        ],
      },
      'futureCheck': {
        'id': 'futureCheck',
        'steps': [
          {
            'id': 'now',
            'op': 'date_math',
            'format': 'isoDateTime',
            'saveAs': 'nowAt',
          },
          {
            'id': 'future',
            'op': 'assert',
            'input': 'reviewStartAt',
            'gteVar': 'nowAt',
            'message': '请选择当前时间之后的复习时段',
          },
          {'id': 'ok', 'op': 'set', 'value': 'yes', 'saveAs': 'futureOk'},
          {
            'id': 'out',
            'op': 'emit',
            'input': 'futureOk',
            'saveAs': 'futureOk',
          },
        ],
      },
      'duplicateCheck': {
        'id': 'duplicateCheck',
        'steps': [
          {
            'id': 'prefix',
            'op': 'set',
            'value': '{{reviewDate}}T',
            'saveAs': 'reviewDatePrefix',
          },
          {
            'id': 'sameExam',
            'op': 'filter_list',
            'input': 'calendarEvents',
            'field': 'relatedExamId',
            'equalsVar': 'nextExamId',
            'saveAs': 'examReviews',
          },
          {
            'id': 'sameDay',
            'op': 'filter_list',
            'input': 'examReviews',
            'field': 'startAt',
            'containsVar': 'reviewDatePrefix',
            'saveAs': 'sameDayReviews',
          },
          {
            'id': 'open',
            'op': 'filter_list',
            'input': 'sameDayReviews',
            'field': 'completed',
            'equals': false,
            'saveAs': 'duplicateReviews',
          },
          {
            'id': 'none',
            'op': 'assert',
            'input': 'duplicateReviews',
            'empty': true,
            'message': '这场考试当天已有待完成的复习任务',
          },
          {'id': 'ok', 'op': 'set', 'value': 'yes', 'saveAs': 'duplicateOk'},
          {
            'id': 'out',
            'op': 'emit',
            'input': 'duplicateOk',
            'saveAs': 'duplicateOk',
          },
        ],
      },
      'filterReviews': {
        'id': 'filterReviews',
        'steps': [
          {
            'id': 'f',
            'op': 'filter_list',
            'input': 'calendarEvents',
            'field': 'relatedExamId',
            'equalsVar': 'nextExamId',
            'saveAs': 'reviewTasks',
          },
          {
            'id': 'o',
            'op': 'emit',
            'input': 'reviewTasks',
            'saveAs': 'reviewTasks',
          },
        ],
      },
    },
  };
  final views = {
    'schemaVersion': 2,
    'pages': {
      'home': {
        'title': '日历',
        'actions': {
          'addReview': 'addReview',
          'removeReview': 'removeReview',
          'updateReview': 'updateReview',
          'futureCheck': 'futureCheck',
          'duplicateCheck': 'duplicateCheck',
          'filterReviews': 'filterReviews',
        },
        'root': {'type': 'styledText', 'value': 'ok'},
      },
    },
  };
  return ExternalPlugin.fromJson(
    manifestSource: jsonEncode(manifest),
    flowsSource: jsonEncode(flows),
    viewsSource: jsonEncode(views),
  );
}

void main() {
  test('calendar_add_event 以模板变量写入日程并返回 ok', () async {
    final calendar = _FakeCalendar();
    final plugin = _plugin(dataWrite: true);
    final out = await plugin.runFlow(
      'addReview',
      broker: HostBroker(
        transport: _NoTransport(),
        grants: {
          plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
        },
        calendar: calendar,
      ),
      prompts: (_) async => {},
      initialVars: const {
        'nextExamCourse': '大学英语（一）',
        'reviewDate': '2026-12-25',
        'reviewStart': '19:00',
        'reviewEnd': '20:30',
        'nextExamId': 'e2',
        'nextExamStartsAt': '2026-12-24T14:00:00.000',
      },
    );
    expect(out['reviewAdded'], isTrue);
    expect(calendar.added, hasLength(1));
    final args = calendar.added.single;
    expect(args['title'], '复习 大学英语（一）');
    expect(args['startAt'], '2026-12-25T19:00:00');
    expect(args['endAt'], '2026-12-25T20:30:00');
    expect(args['relatedExamId'], 'e2');
    expect(args['relatedExamAt'], '2026-12-24T14:00:00.000');
  });

  test('calendar_remove_event 删除日程并返回 true', () async {
    final calendar = _FakeCalendar();
    final plugin = _plugin(dataWrite: true);
    final out = await plugin.runFlow(
      'removeReview',
      broker: HostBroker(
        transport: _NoTransport(),
        grants: {
          plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
        },
        calendar: calendar,
      ),
      prompts: (_) async => {},
      initialVars: const {'eventId': 'c1'},
    );
    expect(out['reviewRemoved'], isTrue);
    expect(calendar.removed, ['c1']);
  });

  test('calendar_update_event 更新开始时间并回传错误变量', () async {
    final calendar = _FakeCalendar();
    final plugin = _plugin(dataWrite: true);
    final out = await plugin.runFlow(
      'updateReview',
      broker: HostBroker(
        transport: _NoTransport(),
        grants: {
          plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
        },
        calendar: calendar,
      ),
      prompts: (_) async => {},
      initialVars: const {
        'eventId': 'c1',
        'rescheduleStartAt': '2026-12-26T19:00:00',
      },
    );
    expect(out['reviewUpdated'], isTrue);
    expect(out['reviewUpdateError'], '');
    expect(calendar.updated.single, {
      'existingId': 'c1',
      'startAt': '2026-12-26T19:00:00',
    });
  });

  test('assert 的日期比较支持日期时间字符串并输出自定义提示', () async {
    final plugin = _plugin(dataWrite: false);
    final broker = HostBroker(
      transport: _NoTransport(),
      grants: {
        plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
      },
    );
    await expectLater(
      plugin.runFlow(
        'futureCheck',
        broker: broker,
        prompts: (_) async => {},
        initialVars: const {'reviewStartAt': '2020-01-01T19:00:00'},
      ),
      throwsA(
        isA<PluginFailure>()
            .having((failure) => failure.code, 'code', 'FLOW_ASSERTION_FAILED')
            .having((failure) => failure.message, 'message', '请选择当前时间之后的复习时段'),
      ),
    );
  });

  test('没有 data.write 授权时拒绝日历写入', () async {
    final calendar = _FakeCalendar();
    final plugin = _plugin(dataWrite: false);
    await expectLater(
      plugin.runFlow(
        'removeReview',
        broker: HostBroker(
          transport: _NoTransport(),
          grants: {
            plugin.manifest.id: PluginGrant.fromManifestApproved(
              plugin.manifest,
            ),
          },
          calendar: calendar,
        ),
        prompts: (_) async => {},
        initialVars: const {'eventId': 'c1'},
      ),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'PERMISSION_DENIED',
        ),
      ),
    );
    expect(calendar.removed, isEmpty);
  });

  test('filter_list 支持 equalsVar 按另一变量过滤', () async {
    final plugin = _plugin(dataWrite: false);
    final out = await plugin.runFlow(
      'filterReviews',
      broker: HostBroker(
        transport: _NoTransport(),
        grants: {
          plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
        },
      ),
      prompts: (_) async => {},
      initialVars: const {
        'nextExamId': 'e2',
        'calendarEvents': [
          {'id': 'c1', 'relatedExamId': 'e2'},
          {'id': 'c2', 'relatedExamId': 'e1'},
          {'id': 'c3'},
        ],
      },
    );
    final tasks = (out['reviewTasks']! as List).cast<Map>();
    expect(tasks.map((row) => row['id']), ['c1']);
  });
}
