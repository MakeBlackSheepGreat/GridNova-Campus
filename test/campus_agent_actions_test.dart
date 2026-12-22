import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/plugins/agent/campus_agent_actions.dart';
import 'package:gridnova_campus/plugins/agent/local_rules_copilot.dart';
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

  test('只读 Copilot 工具返回空闲时段、冲突与近期考试，不触发写确认', () async {
    final registry = bridge.buildRegistry();
    expect(registry.contains('timetable.find_free_slots'), isTrue);
    expect(registry.contains('timetable.list_conflicts'), isTrue);
    expect(registry.contains('studyOrganizer.list_upcoming_exams'), isTrue);
    final sem = state.semester!;
    final day = sem.dateOf(2, 1);
    final date =
        '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    final free =
        await registry['timetable.find_free_slots']!.call({
              'date': date,
              'minMinutes': 15,
              'fromHour': 8,
              'toHour': 22,
            })
            as Map;
    expect(free['ok'], isTrue);
    expect(
      (free['busy'] as List).map((e) => (e as Map)['title']),
      contains('高等数学'),
    );
    expect(free['free'], isNotEmpty);
    await expectLater(
      registry['timetable.find_free_slots']!.call({'date': '2026-99-99'}),
      throwsA(
        isA<AgentException>().having(
          (e) => e.code,
          'code',
          'ACTION_ARGUMENT_INVALID',
        ),
      ),
    );

    await state.addCustomCourse(
      name: '大学英语',
      weekday: 1,
      startSlot: 1,
      endSlot: 2,
      weeks: {1, 2},
    );
    final conflicts =
        await registry['timetable.list_conflicts']!.call({}) as Map;
    final conflictRows = conflicts['conflicts'] as List;
    expect(conflictRows, isNotEmpty);
    expect((conflictRows.first as Map)['weeks'], contains(1));
    expect(((conflictRows.first as Map)['a'] as Map)['courseName'], isNotNull);

    state.repository!.document.exams.add(
      ExamRecord(
        id: 'exam-1',
        semesterId: sem.id,
        courseName: '高等数学',
        examDate: DateTime.now().add(const Duration(days: 1)),
        startTime: '10:00',
        endTime: '11:30',
        location: 'A101',
      ),
    );
    final upcoming =
        await registry['studyOrganizer.list_upcoming_exams']!.call({'days': 3})
            as Map;
    final exams = upcoming['exams'] as List;
    expect(exams.any((e) => (e as Map)['courseName'] == '高等数学'), isTrue);
    expect((exams.first as Map)['location'], 'A101');

    final review =
        await registry['studyOrganizer.suggest_review_plan']!.call({
              'days': 3,
              'sessionMinutes': 60,
            })
            as Map;
    final plans = review['plans'] as List;
    expect(plans, isNotEmpty);
    expect((plans.first as Map)['courseName'], '高等数学');
    expect((plans.first as Map)['suggestions'], isNotEmpty);
  });

  test('本地规则模式复用共享只读工具回答冲突/空档/考试/今日课程', () async {
    final now = DateTime.now();
    await state.addCustomCourse(
      name: '今日课程',
      weekday: now.weekday,
      startSlot: 5,
      endSlot: 6,
      weeks: {},
    );
    final registry = bridge.buildRegistry();
    final conflicts = await tryLocalRulesCopilot('今天有冲突吗', registry, now: now);
    expect(conflicts, contains('课表冲突'));
    final free = await tryLocalRulesCopilot('今天有空档吗', registry, now: now);
    expect(free, contains('今天 08:00-22:00 的空档'));
    state.repository!.document.exams.add(
      ExamRecord(
        id: 'e-local',
        semesterId: state.semester!.id,
        courseName: '大学化学',
        examDate: now.add(const Duration(days: 2)),
        startTime: '09:00',
        endTime: '10:00',
      ),
    );
    final exams = await tryLocalRulesCopilot('近期有什么考试', registry, now: now);
    expect(exams, contains('大学化学'));
    final review = await tryLocalRulesCopilot('考试复习怎么安排', registry, now: now);
    expect(review, contains('考试复习建议'));
    final today = await tryLocalRulesCopilot('今天有什么课', registry, now: now);
    expect(today, contains('今日课程'));
    final tomorrow = await tryLocalRulesCopilot('明天有空档吗', registry, now: now);
    expect(tomorrow, contains('明天 08:00-22:00 的空档'));
    await state.addCustomCourse(
      name: '调课测试',
      weekday: now.weekday,
      startSlot: 1,
      endSlot: 2,
      weeks: {},
    );
    final srcChar = '一二三四五六日'[now.weekday - 1];
    final dstDay = now.weekday == 7 ? 1 : now.weekday + 1;
    final dstChar = '一二三四五六日'[dstDay - 1];
    final adjusted = await tryLocalRulesCopilot(
      '把周$srcChar的调课测试调到周$dstChar第7-8节',
      registry,
      now: now,
    );
    expect(adjusted, contains('调课已提交'));
    expect(
      state
          .sessionsAtWeek(state.currentWeek, dstDay)
          .any((s) => state.repository?.courseById(s.courseId)?.name == '调课测试'),
      isTrue,
    );
    expect(await tryLocalRulesCopilot('完全无法识别的句子', registry, now: now), isNull);
  });

  test('批量日历工具一次确认、一次历史、一次撤销', () async {
    var confirmCount = 0;
    final previews = <String>[];
    final guarded = CampusAgentActionBridge(
      state: state,
      confirmMutation: (spec, args, preview) async {
        confirmCount++;
        previews.add(preview);
        return true;
      },
    );
    final registry = guarded.buildRegistry();
    final result =
        await registry['calendar.add_events_batch']!.call({
              'events': [
                {
                  'title': '复习数学',
                  'startAt': '2026-12-24T10:00:00+08:00',
                  'endAt': '2026-12-24T11:00:00+08:00',
                },
                {
                  'title': '复习物理',
                  'startAt': '2026-12-25T14:00:00+08:00',
                  'endAt': '2026-12-25T15:00:00+08:00',
                  'location': '图书馆',
                },
              ],
            })
            as Map;
    expect(confirmCount, 1);
    expect(previews.single, contains('批量添加 2 个日程'));
    expect(previews.single, contains('复习数学'));
    expect(result['count'], 2);
    expect(state.calendarEvents, hasLength(2));
    expect(state.recentEdits.first.title, '批量添加日程');
    expect(await state.undoLastEdit(), isTrue);
    expect(state.calendarEvents, isEmpty);
    expect(await state.redoLastEdit(), isTrue);
    expect(state.calendarEvents, hasLength(2));
  });

  test('一键安排考试复习：一次确认、批量写入、一条历史、一次撤销', () async {
    state.repository!.document.exams.add(
      ExamRecord(
        id: 'exam-review',
        semesterId: state.semester!.id,
        courseName: '大学化学',
        examDate: DateTime.now().add(const Duration(days: 2)),
        startTime: '09:00',
        endTime: '10:00',
      ),
    );
    var confirmCount = 0;
    final previews = <String>[];
    final guarded = CampusAgentActionBridge(
      state: state,
      confirmMutation: (spec, args, preview) async {
        confirmCount++;
        previews.add(preview);
        return true;
      },
    );
    final registry = guarded.buildRegistry();
    final plans =
        await registry['studyOrganizer.suggest_review_plan']!.call({'days': 3})
            as Map;
    final examId = ((plans['plans'] as List).first as Map)['examId'] as String;
    final result =
        await registry['studyOrganizer.add_review_plan']!.call({
              'examId': examId,
              'maxSessions': 2,
            })
            as Map;
    expect(confirmCount, 1);
    expect(previews.single, contains('安排考试复习：大学化学'));
    expect(previews.single, contains('复习：大学化学'));
    expect(result['count'], greaterThan(0));
    expect(state.calendarEvents.every((e) => e.title == '复习：大学化学'), isTrue);
    expect(state.recentEdits.first.title, '安排考试复习：大学化学');
    expect(await state.undoLastEdit(), isTrue);
    expect(state.calendarEvents, isEmpty);
  });

  test('AI 写动作先展示可读 diff：拒绝不落盘，确认后写入并可撤销', () async {
    final previews = <String>[];
    var approved = false;
    final guarded = CampusAgentActionBridge(
      state: state,
      confirmMutation: (spec, args, preview) async {
        previews.add(preview);
        return approved;
      },
    );
    final registry = guarded.buildRegistry();
    final addArgs = {
      'title': '交实验报告',
      'startAt': '2026-12-23T10:00:00+08:00',
      'endAt': '2026-12-23T11:00:00+08:00',
      'location': '图书馆',
    };
    await expectLater(
      registry['calendar.add_event']!.call(addArgs),
      throwsA(
        isA<AgentException>().having((e) => e.code, 'code', 'ACTION_REJECTED'),
      ),
    );
    expect(previews.single, contains('添加日程：交实验报告'));
    expect(previews.single, contains('图书馆'));
    expect(state.calendarEvents, isEmpty);
    approved = true;
    final added = await registry['calendar.add_event']!.call(addArgs) as Map;
    expect(added['ok'], isTrue);
    expect(state.calendarEvents.single.title, '交实验报告');
    expect(state.recentEdits.first.title, '添加日程');
    expect(await state.undoLastEdit(), isTrue);
    expect(state.calendarEvents, isEmpty);

    final session = state.sessionsAtWeek(1, 1).single;
    previews.clear();
    approved = false;
    final adjustArgs = {
      'sessionId': session.id,
      'week': 1,
      'weekday': 3,
      'startSlot': 3,
      'endSlot': 4,
      'onlyThisWeek': true,
    };
    await expectLater(
      registry['timetable.adjust_session']!.call(adjustArgs),
      throwsA(
        isA<AgentException>().having((e) => e.code, 'code', 'ACTION_REJECTED'),
      ),
    );
    expect(previews.single, contains('调课：高等数学'));
    expect(previews.single, contains('原安排：周一 第1-2节'));
    expect(previews.single, contains('新安排：周三 第3-4节'));
    expect(previews.single, contains('仅第 1 周'));
    expect(state.sessionsAtWeek(1, 1), hasLength(1));
    expect(state.sessionsAtWeek(1, 3), isEmpty);
  });
}

String specName(AgentTool tool) => tool.definition.name;
