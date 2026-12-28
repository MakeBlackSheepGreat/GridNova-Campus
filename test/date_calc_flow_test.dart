import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/date_calc.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unused');
}

DeclarativeFlow _flow(List<Map<String, Object?>> steps) =>
    DeclarativeFlow.fromDocument({
      'schemaVersion': 2,
      'flows': {
        'main': {'id': 'main', 'steps': steps},
      },
    }, 'main');

Future<Map<String, Object?>> _run(
  List<Map<String, Object?>> steps, {
  Map<String, Object?> vars = const {},
}) => _flow(steps)
    .run(
      broker: HostBroker(transport: _NoTransport(), grants: const {}),
      pluginId: 'org.example.datecalc',
      prompts: (_) async => const {},
      initialVars: vars,
    )
    .then((result) => result.outputs);

void main() {
  test('纯函数计算自然日差、学期周次与周一至周日区间', () {
    final result = computeDateCalc(
      value: DateTime(2026, 12, 7, 9, 30),
      start: DateTime(2026, 8, 31),
    );
    expect(result['date'], '2026-12-07');
    expect(result['dateTime'], '2026-12-07T09:30:00.000');
    expect(result['weekday'], DateTime.monday);
    expect(result['weekdayName'], '周一');
    expect(result['dayOffset'], 98);
    expect(result['week'], 15);
    expect(result['termStart'], '2026-08-31');
    expect(result['weekStart'], '2026-12-07');
    expect(result['weekEnd'], '2026-12-13');
  });

  test('开学前自然日差为负且周次为 0，跨周周日仍属同一周', () {
    final before = computeDateCalc(
      value: DateTime(2026, 8, 24),
      start: DateTime(2026, 8, 31),
    );
    expect(before['dayOffset'], -7);
    expect(before['week'], 0);

    final sunday = computeDateCalc(
      value: DateTime(2026, 12, 13),
      start: DateTime(2026, 8, 31),
    );
    expect(sunday['weekday'], DateTime.sunday);
    expect(sunday['week'], 15);
    expect(sunday['weekStart'], '2026-12-07');
    expect(sunday['weekEnd'], '2026-12-13');
  });

  test('未提供学期起始日时只计算日期、星期与自然周区间', () {
    final result = computeDateCalc(value: DateTime(2026, 12, 9, 8));
    expect(result['date'], '2026-12-09');
    expect(result['weekday'], DateTime.wednesday);
    expect(result['weekdayName'], '周三');
    expect(result['weekStart'], '2026-12-07');
    expect(result['weekEnd'], '2026-12-13');
    expect(result['dayOffset'], isNull);
    expect(result['week'], isNull);
    expect(result['termStart'], isNull);
  });

  test('offsetMinutes 正向跨午夜、负向跨月，缺省保持原有本地时间', () {
    final plus = computeDateCalc(
      value: DateTime(2026, 12, 31, 23, 30),
      offsetMinutes: 90,
    );
    expect(plus['date'], '2027-01-01');
    expect(plus['dateTime'], '2027-01-01T01:00:00.000');
    expect(plus['weekday'], DateTime.friday);
    expect(plus['weekStart'], '2026-12-28');
    expect(plus['weekEnd'], '2027-01-03');

    final minus = computeDateCalc(
      value: DateTime(2026, 3, 1, 0, 30),
      offsetMinutes: -90,
    );
    expect(minus['date'], '2026-02-28');
    expect(minus['dateTime'], '2026-02-28T23:00:00.000');
    expect(minus['weekday'], DateTime.saturday);

    final legacy = computeDateCalc(value: DateTime(2026, 3, 1, 0, 30));
    expect(legacy['date'], '2026-03-01');
    expect(legacy['dateTime'], '2026-03-01T00:30:00.000');
  });

  test('UTC 输入先归一化为本地时间，偏移输出不带时区后缀', () {
    final input = DateTime.utc(2026, 12, 31, 23, 30);
    final expected = input.toLocal().add(const Duration(minutes: 90));
    final result = computeDateCalc(value: input, offsetMinutes: 90);
    expect(result['dateTime'], expected.toIso8601String());
    expect(result['dateTime'], isNot(endsWith('Z')));
    expect(
      result['date'],
      '${expected.year.toString().padLeft(4, '0')}-'
      '${expected.month.toString().padLeft(2, '0')}-'
      '${expected.day.toString().padLeft(2, '0')}',
    );
  });

  test('date_calc 运行期应用 offsetMinutes 并写入声明的两个输出', () async {
    final outputs = await _run(
      [
        {
          'id': 'calc',
          'op': 'date_calc',
          'input': 'target',
          'offsetMinutes': 90,
          'saveDateAs': 'date',
          'saveDateTimeAs': 'dateTime',
        },
        {'id': 'outDate', 'op': 'emit', 'input': 'date', 'saveAs': 'date'},
        {
          'id': 'outDateTime',
          'op': 'emit',
          'input': 'dateTime',
          'saveAs': 'dateTime',
        },
      ],
      vars: {'target': '2026-12-31T23:30:00'},
    );
    expect(outputs, {
      'date': '2027-01-01',
      'dateTime': '2027-01-01T01:00:00.000',
    });
  });

  test('offsetMinutes 解析期接受 ±5256000 并拒绝越界或非整数', () {
    for (final value in const [5256000, -5256000]) {
      expect(
        () => _flow([
          {
            'id': 'calc',
            'op': 'date_calc',
            'offsetMinutes': value,
            'saveDateAs': 'date',
          },
        ]),
        returnsNormally,
      );
    }
    for (final value in const [5256001, -5256001, 1.5, '90', true]) {
      expect(
        () => _flow([
          {
            'id': 'calc',
            'op': 'date_calc',
            'offsetMinutes': value,
            'saveDateAs': 'date',
          },
        ]),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.message,
            'message',
            contains('offsetMinutes'),
          ),
        ),
      );
    }
  });

  test('date_calc 只写入声明的输出并可用对象日期输入', () async {
    final outputs = await _run(
      [
        {
          'id': 'calc',
          'op': 'date_calc',
          'input': 'target',
          'start': 'termStart',
          'saveDateAs': 'date',
          'saveWeekdayAs': 'weekday',
          'saveDayOffsetAs': 'dayOffset',
          'saveWeekAs': 'week',
          'saveWeekStartAs': 'weekStart',
          'saveWeekEndAs': 'weekEnd',
        },
        {'id': 'out', 'op': 'emit', 'input': 'date', 'saveAs': 'date'},
        {
          'id': 'outWeekday',
          'op': 'emit',
          'input': 'weekday',
          'saveAs': 'weekday',
        },
        {
          'id': 'outOffset',
          'op': 'emit',
          'input': 'dayOffset',
          'saveAs': 'dayOffset',
        },
        {'id': 'outWeek', 'op': 'emit', 'input': 'week', 'saveAs': 'week'},
        {
          'id': 'outStart',
          'op': 'emit',
          'input': 'weekStart',
          'saveAs': 'weekStart',
        },
        {'id': 'outEnd', 'op': 'emit', 'input': 'weekEnd', 'saveAs': 'weekEnd'},
      ],
      vars: {'target': DateTime(2026, 12, 13), 'termStart': '2026-08-31'},
    );
    expect(outputs, {
      'date': '2026-12-13',
      'weekday': DateTime.sunday,
      'dayOffset': 104,
      'week': 15,
      'weekStart': '2026-12-07',
      'weekEnd': '2026-12-13',
    });
  });

  test('date_calc 空目标日期输出空串，缺失或非法起始日失败关闭', () async {
    final empty = await _run(
      [
        {
          'id': 'calc',
          'op': 'date_calc',
          'input': 'target',
          'start': 'termStart',
          'saveDateAs': 'date',
          'saveWeekAs': 'week',
        },
        {'id': 'outDate', 'op': 'emit', 'input': 'date', 'saveAs': 'date'},
        {'id': 'outWeek', 'op': 'emit', 'input': 'week', 'saveAs': 'week'},
      ],
      vars: {'target': '', 'termStart': '2026-08-31'},
    );
    expect(empty, {'date': '', 'week': ''});

    await expectLater(
      _run(
        [
          {
            'id': 'calc',
            'op': 'date_calc',
            'input': 'target',
            'start': 'termStart',
            'saveWeekAs': 'week',
          },
        ],
        vars: {'target': '2026-12-07', 'termStart': ''},
      ),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.code,
          'code',
          'FLOW_INPUT_INVALID',
        ),
      ),
    );
  });

  test('date_calc 解析期拒绝空输出、未知字段与缺少 start 的周次输出', () {
    expect(
      () => _flow([
        {'id': 'calc', 'op': 'date_calc'},
      ]),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.message,
          'message',
          contains('至少提供一个'),
        ),
      ),
    );
    expect(
      () => _flow([
        {'id': 'calc', 'op': 'date_calc', 'saveDateAs': 'date', 'extra': true},
      ]),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.message,
          'message',
          contains('未知字段'),
        ),
      ),
    );
    expect(
      () => _flow([
        {'id': 'calc', 'op': 'date_calc', 'saveWeekAs': 'week'},
      ]),
      throwsA(
        isA<PluginFailure>().having(
          (failure) => failure.message,
          'message',
          contains('必须提供 start'),
        ),
      ),
    );
  });
}
