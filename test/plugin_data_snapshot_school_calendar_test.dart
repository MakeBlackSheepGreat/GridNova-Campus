import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_data_snapshot.dart';
import 'package:gridnova_campus/school/school_profile.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

Map<String, Object?> _profileJson({
  String id = 'demo-school',
  String termId = '2026-2027-1',
  String holidayName = '国庆节',
}) => {
  'id': id,
  'name': '示例大学',
  'shortName': '示例',
  'tagline': '合成档案',
  'calendar': {
    termId: {'year': 2026, 'month': 8, 'day': 31, 'weeks': 20},
    '2026-2027-2': {'year': 2027, 'month': 2, 'day': 22, 'weeks': 20},
  },
  'holidays': [
    {'name': holidayName, 'start': '2026-10-01', 'end': '2026-10-07'},
    {'name': '元旦', 'start': '2027-01-01', 'end': '2027-01-03'},
  ],
};

SchoolProfile _profile({
  String id = 'demo-school',
  String holidayName = '国庆节',
}) => SchoolProfile.fromJson(_profileJson(id: id, holidayName: holidayName));

void main() {
  tearDown(SchoolProfileRegistry.instance.clear);

  test('快照输出 schoolCalendar 与 schoolHolidays（单档案安装直接可见）', () {
    SchoolProfileRegistry.instance.replaceAll({
      'org.example.campus': _profile(),
    });
    final state = AppState();
    addTearDown(state.dispose);
    final snapshot = buildPluginDataSnapshot(state);

    final calendar = (snapshot['schoolCalendar'] as List).cast<Map>();
    expect(calendar, hasLength(2));
    final first = calendar.first;
    expect(first['id'], '2026-2027-1');
    expect(first['name'], '');
    expect(first['startDate'], '2026-08-31');
    // 20 周学期：起始日 + 20*7-1 天。
    expect(first['endDate'], '2027-01-17');
    expect(first['totalWeeks'], 20);
    expect(first['startMonth'], '2026-08');
    expect(calendar.last['id'], '2026-2027-2');

    final holidays = (snapshot['schoolHolidays'] as List).cast<Map>();
    expect(holidays, hasLength(2));
    expect(holidays.first, {
      'name': '国庆节',
      'start': '2026-10-01',
      'end': '2026-10-07',
      'tone': 'danger',
      'days': 7,
    });
    expect(holidays.last['name'], '元旦');
    expect(holidays.last['days'], 3);
  });

  test('没有学校档案时两个字段是空列表，插件读到的变量始终存在', () {
    final state = AppState();
    addTearDown(state.dispose);
    final snapshot = buildPluginDataSnapshot(state);
    expect(snapshot['schoolCalendar'], isEmpty);
    expect(snapshot['schoolHolidays'], isEmpty);
  });

  test('多档案安装按 pluginId 绑定各自档案，未声明 pluginId 时不猜测', () {
    SchoolProfileRegistry.instance.replaceAll({
      'org.example.a': _profile(id: 'school-a', holidayName: '校庆'),
      'org.example.b': _profile(id: 'school-b', holidayName: '州庆'),
    });
    final state = AppState();
    addTearDown(state.dispose);

    final scoped = buildPluginDataSnapshot(state, pluginId: 'org.example.b');
    expect((scoped['schoolHolidays'] as List).first['name'], '州庆');

    final unscoped = buildPluginDataSnapshot(state);
    expect(unscoped['schoolCalendar'], isEmpty);
    expect(unscoped['schoolHolidays'], isEmpty);
  });

  test('flow 能直接读快照里的校历与假期（semester_overview / holiday_overview）', () async {
    SchoolProfileRegistry.instance.replaceAll({
      'org.example.campus': _profile(),
    });
    final state = AppState();
    addTearDown(state.dispose);
    final snapshot = buildPluginDataSnapshot(state);

    final flow = DeclarativeFlow.fromDocument({
      'schemaVersion': 2,
      'flows': {
        'calendar': {
          'id': 'calendar',
          'steps': [
            // 固定「当前时间」与查询月份，避免用机器时钟断言（国庆/元旦是否
            // 落在 upcoming 里、哪个学期算「当前」，都取决于运行时刻）。
            {
              'id': 'fixedNowSet',
              'op': 'set',
              'value': '2026-09-30T00:00:00',
              'saveAs': 'fixedNow',
            },
            {
              'id': 'fixedMonthSet',
              'op': 'set',
              'value': '2026-10',
              'saveAs': 'fixedMonth',
            },
            {
              'id': 'terms',
              'op': 'semester_overview',
              'semesters': 'semesters',
              'builtin': 'schoolCalendar',
              'now': 'fixedNow',
              'saveListAs': 'termEntries',
              'saveMonthAs': 'calMonth',
            },
            {
              'id': 'holidays',
              'op': 'holiday_overview',
              'holidays': 'schoolHolidays',
              'month': 'fixedMonth',
              'now': 'fixedNow',
              'saveMarksAs': 'calMarks',
              'saveUpcomingAs': 'calUpcoming',
            },
            {
              'id': 'emitTerms',
              'op': 'emit',
              'input': 'termEntries',
              'saveAs': 'outTerms',
            },
            {
              'id': 'emitUpcoming',
              'op': 'emit',
              'input': 'calUpcoming',
              'saveAs': 'outUpcoming',
            },
            {
              'id': 'emitMarks',
              'op': 'emit',
              'input': 'calMarks',
              'saveAs': 'outMarks',
            },
          ],
        },
      },
    }, 'calendar');

    final result = await flow.run(
      broker: HostBroker(transport: _NoopTransport(), grants: const {}),
      pluginId: 'org.example.campus',
      prompts: (_) async => const {},
      initialVars: snapshot,
    );

    final terms = (result.outputs['outTerms'] as List).cast<Map>();
    expect(terms, hasLength(2));
    // 学期名由算子按 id 补全，宿主不在快照里塞第二份命名规则。
    // 固定 now=2026-09-30 时，第一学期正在进行，按新排序规则置顶。
    expect(terms.first['id'], '2026-2027-1');
    expect(terms.first['name'], '2026-2027学年第一学期');
    expect(terms.first['totalWeeks'], 20);
    expect(terms.last['name'], '2026-2027学年第二学期');

    final upcoming = (result.outputs['outUpcoming'] as List).cast<Map>();
    expect(upcoming.map((item) => item['name']), containsAll(['国庆节', '元旦']));
    // 2026-10 的放假日全部标出来：marks 只带 tone（算子口径不变），
    // 假期名由 schoolHolidays 提供，插件不必再自己维护日期表。
    final marks = (result.outputs['outMarks'] as List).cast<Map>();
    expect(marks, hasLength(7));
    expect(marks.first['date'], '2026-10-01');
    expect(marks.every((mark) => mark['tone'] == 'danger'), isTrue);
  });
}

class _NoopTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async =>
      const TransportResponse(status: 500, body: 'unused');
}
