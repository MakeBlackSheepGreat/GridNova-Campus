import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/plugins/agent/campus_agent_actions.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

void main() {
  late Directory directory;
  late AppState state;
  late CampusAgentActionBridge bridge;

  setUp(() async {
    await appPlugins.detachStore();
    directory = await Directory.systemTemp.createTemp('campus_actions_');
    state = AppState(
      vault: Vault(
        directory: directory,
        keyStore: InMemoryKeyStore(),
        crypto: CryptoService(),
      ),
    );
    await state.init();
    expect(await state.createVault(), isTrue);
    expect(
      await state.addCustomCourse(
        name: '高等数学',
        weekday: 1,
        startSlot: 1,
        endSlot: 2,
        weeks: {1, 2},
      ),
      isTrue,
    );
    bridge = CampusAgentActionBridge(state: state);
  });

  tearDown(() async {
    state.dispose();
    await appPlugins.detachStore();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('插件未声明或停用后动作自动从 Agent 注册表撤下', () async {
    final registry = bridge.buildRegistry();
    expect(registry.contains('timetable.list_sessions'), isTrue);
    expect(registry.contains('timetable.adjust_session'), isTrue);
    expect(registry.contains('calendar.add_event'), isTrue);
    await appPlugins.setEnabled('timetable', false);
    final after = bridge.buildRegistry();
    expect(after.contains('timetable.list_sessions'), isFalse);
    expect(after.contains('timetable.adjust_session'), isFalse);
    expect(after.contains('calendar.add_event'), isTrue);
  });

  test('查询课表、单次调课与固定时间修改真实写回 AppState', () async {
    final registry = bridge.buildRegistry();
    final sessions =
        await registry['timetable.list_sessions']!.call({'week': 1}) as Map;
    final list = sessions['sessions']! as List;
    expect(list, hasLength(1));
    final sessionId = (list.single as Map)['sessionId']! as String;

    final adjusted =
        await registry['timetable.adjust_session']!.call({
              'sessionId': sessionId,
              'week': 1,
              'weekday': 3,
              'startSlot': 3,
              'endSlot': 4,
              'onlyThisWeek': true,
              'location': '新教室',
            })
            as Map;
    expect(adjusted['ok'], isTrue);
    expect(adjusted['courseName'], '高等数学');
    expect(state.sessionsAtWeek(1, 3).single.location, '新教室');
    expect(state.sessionsAtWeek(1, 1), isEmpty);

    final recurring =
        await registry['timetable.update_course_time']!.call({
              'sessionId': sessionId,
              'week': 2,
              'repeatThroughWeek': 2,
              'weekday': 4,
              'startSlot': 5,
              'endSlot': 6,
            })
            as Map;
    expect(recurring['ok'], isTrue);
    expect(recurring['onlyThisWeek'], isFalse);
    expect(state.sessionsAtWeek(2, 4).single.startSlot, 5);
  });

  test('添加日程与查询日程通过插件动作生效，返回可序列化数据', () async {
    final registry = bridge.buildRegistry();
    final added =
        await registry['calendar.add_event']!.call({
              'title': '交实验报告',
              'startAt': '2026-12-23T10:00:00+08:00',
              'endAt': '2026-12-23T11:00:00+08:00',
              'location': '图书馆',
              'remindBeforeMinutes': 15,
            })
            as Map;
    expect(added['ok'], isTrue);
    expect(state.calendarEvents.single.title, '交实验报告');
    final listed =
        await registry['calendar.list_events']!.call({
              'from': '2026-12-23T00:00:00+08:00',
              'to': '2026-12-24T00:00:00+08:00',
            })
            as Map;
    expect((listed['events']! as List).single['title'], '交实验报告');
  });

  test('参数缺字段、未声明字段与非法时间在处理器前被拒绝', () async {
    final registry = bridge.buildRegistry();
    final add = registry['calendar.add_event']!;
    await expectLater(
      add.call({'title': 'x', 'startAt': '2026-12-23T10:00:00+08:00'}),
      throwsA(
        isA<AgentException>().having(
          (e) => e.code,
          'code',
          'TOOL_ARGUMENT_INVALID',
        ),
      ),
    );
    await expectLater(
      add.call({
        'title': 'x',
        'startAt': 'not-a-date-0000',
        'endAt': '2026-12-23T11:00:00+08:00',
      }),
      throwsA(
        isA<AgentException>().having(
          (e) => e.code,
          'code',
          'ACTION_ARGUMENT_INVALID',
        ),
      ),
    );
    await expectLater(
      add.call({
        'title': 'x',
        'startAt': '2026-12-23T10:00:00+08:00',
        'endAt': '2026-12-23T11:00:00+08:00',
        'shell': 'rm -rf /',
      }),
      throwsA(
        isA<AgentException>().having(
          (e) => e.code,
          'code',
          'TOOL_ARGUMENT_INVALID',
        ),
      ),
    );
    final defs = AgentToolRegistry.fromTools([add]).definitions.single;
    expect(defs.mutatesState, isTrue);
    expect(specName(add), 'calendar.add_event');
  });
}

String specName(AgentTool tool) => tool.definition.name;
