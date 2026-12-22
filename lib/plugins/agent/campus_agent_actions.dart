/// 宿主校园动作桥：只收集当前已启用插件在 `ai.tool` 槽位声明的动作，
/// 并将其映射到 AppState 的受控读写方法。Agent 本身不接触文件或 Shell。
library;

import '../../data/free_time.dart';
import '../../data/models.dart';
import '../../ui/state/app_state.dart';
import '../../ui/state/schedule_edit_history.dart';
import '../app_plugins.dart';
import '../plugin_kernel.dart';
import 'agent_actions.dart';
import 'agent_types.dart';

typedef AgentActionExecutor =
    Future<Object?> Function(Map<String, Object?> args);

/// 写动作确权回调：宿主必须向用户展示 [preview]，返回 true 才允许执行。
typedef AgentActionConfirmation =
    Future<bool> Function(
      AgentActionSpec spec,
      Map<String, Object?> arguments,
      String preview,
    );

class CampusAgentActionBridge {
  CampusAgentActionBridge({
    required this.state,
    PluginKernel? kernel,
    Map<String, AgentActionExecutor> extraExecutors = const {},
    this.confirmMutation,
  }) : kernel = kernel ?? appPlugins,
       _extraExecutors = Map.unmodifiable(extraExecutors);

  final AppState state;
  final PluginKernel kernel;
  final Map<String, AgentActionExecutor> _extraExecutors;

  /// 为空时用于离线测试/显式受控调用；应用内工作台必须注入真实确认对话框。
  final AgentActionConfirmation? confirmMutation;

  static const Set<String> supportedActionNames = {
    'timetable.list_sessions',
    'timetable.adjust_session',
    'timetable.update_course_time',
    'timetable.find_free_slots',
    'timetable.list_conflicts',
    'calendar.list_events',
    'calendar.add_event',
  };

  late final Map<String, AgentActionExecutor> _executors = {
    'timetable.list_sessions': _listSessions,
    'timetable.adjust_session': (args) =>
        _adjustSession(args, recurring: false),
    'timetable.update_course_time': (args) =>
        _adjustSession(args, recurring: true),
    'timetable.find_free_slots': _findFreeSlots,
    'timetable.list_conflicts': _listConflicts,
    'studyOrganizer.list_upcoming_exams': _listUpcomingExams,
    'studyOrganizer.suggest_review_plan': _suggestReviewPlan,
    'studyOrganizer.add_review_plan': _addReviewPlan,
    'calendar.list_events': _listEvents,
    'calendar.add_event': _addEvent,
    'calendar.add_events_batch': _addEventsBatch,
    ..._extraExecutors,
  };

  /// 仅暴露已启用插件声明且宿主有受控处理器的动作；未知声明被忽略。
  List<AgentTool> buildTools() {
    final tools = <AgentTool>[];
    final seen = <String>{};
    for (final spec in kernel.slot<AgentActionSpec>(Slots.aiTool)) {
      final execute = _executors[spec.name];
      if (execute == null || !seen.add(spec.name)) continue;
      if (!kernel.isEnabled(spec.ownerPluginId)) continue;
      tools.add(
        AgentActionTool(
          spec: spec,
          execute: (args) => _runAction(spec, execute, args),
        ),
      );
    }
    return List.unmodifiable(tools);
  }

  AgentToolRegistry buildRegistry() =>
      AgentToolRegistry.fromTools(buildTools());

  Future<Object?> _runAction(
    AgentActionSpec spec,
    AgentActionExecutor execute,
    Map<String, Object?> args,
  ) async {
    if (spec.mutatesState && confirmMutation != null) {
      final preview = describeMutation(spec.name, args);
      final approved = await confirmMutation!(
        spec,
        Map.unmodifiable(args),
        preview,
      );
      if (!approved) {
        throw const AgentException('ACTION_REJECTED', '用户取消了该操作，未写入任何数据');
      }
    }
    return execute(args);
  }

  /// 生成人类可读的写前差异/摘要；只读动作返回空串。
  String describeMutation(String action, Map<String, Object?> args) {
    final sem = state.semester;
    String day(int value) =>
        value >= 1 && value <= 7 ? '一二三四五六日'[value - 1] : '?';
    if (action == 'calendar.add_events_batch') {
      final events = (args['events'] as List? ?? const []).cast<Map>();
      final lines = events
          .asMap()
          .entries
          .map((e) {
            final ev = e.value;
            return '${e.key + 1}. ${ev['title']}  ${ev['startAt']} → ${ev['endAt']}${ev['location'] == null ? '' : ' · ${ev['location']}'}';
          })
          .join('\n');
      return '批量添加 ${events.length} 个日程（确认后作为一条历史，可一次撤销）：\n$lines';
    }
    if (action == 'calendar.add_event') {
      final title = '${args['title'] ?? ''}';
      return '添加日程：$title\n时间：${args['startAt']} → ${args['endAt']}'
          '${args['location'] == null ? '' : '\n地点：${args['location']}'}'
          '${args['remindBeforeMinutes'] == null ? '' : '\n提前 ${args['remindBeforeMinutes']} 分钟提醒'}';
    }
    if (action == 'timetable.adjust_session' ||
        action == 'timetable.update_course_time') {
      final id = args['sessionId'];
      final session = state.sessions
          .where((s) => s.id == id && s.semesterId == sem?.id)
          .firstOrNull;
      final name = session == null
          ? '课程'
          : (state.repository?.courseById(session.courseId)?.name ??
                session.courseId);
      final oldPart = session == null
          ? '原安排：按 sessionId 定位'
          : '原安排：周${day(session.weekday)} 第${session.startSlot}-${session.endSlot}节${session.location == null ? '' : ' · ${session.location}'}';
      final only =
          args['onlyThisWeek'] == true ||
          (action == 'timetable.adjust_session' &&
              args['onlyThisWeek'] is! bool);
      final range =
          action == 'timetable.update_course_time' &&
              args['repeatThroughWeek'] != null
          ? '持续到第 ${args['repeatThroughWeek']} 周'
          : (only ? '仅第 ${args['week']} 周' : '自第 ${args['week']} 周起');
      final newTime =
          '周${day(args['weekday'] as int? ?? 0)} 第${args['startSlot']}-${args['endSlot']}节';
      return '${session == null ? '修改课程时间' : '调课'}：$name\n$oldPart\n新安排：$newTime$range'
          '${args['location'] == null ? '' : ' · ${args['location']}'}';
    }
    if (action == 'studyOrganizer.add_review_plan') {
      final examId = args['examId'];
      final plans = _reviewPlans(
        days: 21,
        sessionMinutes: args['sessionMinutes'] as int? ?? 60,
      );
      final match = plans.where((p) => p['examId'] == examId).toList();
      if (match.isEmpty) return '安排考试复习：未找到对应考试';
      final p = match.first;
      final suggestions = (p['suggestions'] as List)
          .cast<Map>()
          .take(args['maxSessions'] as int? ?? 3)
          .toList();
      final lines = suggestions
          .asMap()
          .entries
          .map((e) {
            final s = e.value;
            final st = DateTime.parse(s['start'] as String);
            final et = DateTime.parse(s['end'] as String);
            String hm(DateTime d) =>
                '${d.month}/${d.day} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
            return '${e.key + 1}. ${hm(st)}-${hm(et)}';
          })
          .join('\n');
      return '安排考试复习：${p['courseName']}\n确认后批量写入 ${suggestions.length} 个「复习：${p['courseName']}」日程（一条历史，可一次撤销）：\n$lines';
    }
    return '将修改本地排程数据：${action.replaceAll('_', ' ')}';
  }

  Future<Object?> _findFreeSlots(Map<String, Object?> args) async {
    final repo = state.repository;
    if (repo == null) throw const AgentException('NOT_READY', '课表数据尚未加载');
    final rawDate = args['date']! as String;
    final parts = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(rawDate);
    final date = DateTime.tryParse(rawDate);
    if (parts == null ||
        date == null ||
        date.year != int.parse(parts.group(1)!) ||
        date.month != int.parse(parts.group(2)!) ||
        date.day != int.parse(parts.group(3)!)) {
      throw const AgentException(
        'ACTION_ARGUMENT_INVALID',
        'date 须为 YYYY-MM-DD',
      );
    }
    final fromHour = args['fromHour'] as int? ?? 8;
    final toHour = args['toHour'] as int? ?? 22;
    if (fromHour >= toHour) {
      throw const AgentException(
        'ACTION_ARGUMENT_INVALID',
        'fromHour 须小于 toHour',
      );
    }
    final result = queryFreeTime(
      repo,
      state.schedule,
      date,
      minMinutes: args['minMinutes'] as int? ?? 30,
      fromHour: fromHour,
      toHour: toHour,
    );
    return {
      'ok': true,
      'date': rawDate,
      'free': [
        for (final f in result.free)
          {
            'start': f.start.toIso8601String(),
            'end': f.end.toIso8601String(),
            'minutes': f.minutes,
          },
      ],
      'busy': [
        for (final b in result.busy)
          {
            'start': b.start.toIso8601String(),
            'end': b.end.toIso8601String(),
            'title': b.title,
          },
      ],
    };
  }

  Future<Object?> _listConflicts(Map<String, Object?> args) async {
    Map<String, Object?> row(CourseSession s) => {
      'sessionId': s.id,
      'courseId': s.courseId,
      'courseName':
          state.repository?.courseById(s.courseId)?.name ?? s.courseId,
      'weekday': s.weekday,
      'startSlot': s.startSlot,
      'endSlot': s.endSlot,
      'location': s.location,
    };
    return {
      'ok': true,
      'conflicts': [
        for (final c in state.conflicts)
          {'weeks': c.weeks, 'a': row(c.a), 'b': row(c.b)},
      ],
    };
  }

  List<Map<String, Object?>> _reviewPlans({
    int days = 21,
    int sessionMinutes = 60,
    DateTime? now,
  }) {
    final repo = state.repository;
    if (repo == null) return const [];
    final at = now ?? DateTime.now();
    final limit = at.add(Duration(days: days));
    final plans = <Map<String, Object?>>[];
    for (final exam in state.gradeExamQueries.upcomingExamsAt(at)) {
      final startsAt = exam.startsAt;
      if (startsAt == null || startsAt.isAfter(limit)) continue;
      final examDay = DateTime(startsAt.year, startsAt.month, startsAt.day);
      final suggestions = <Map<String, Object?>>[];
      for (
        var d = DateTime(at.year, at.month, at.day);
        d.isBefore(examDay) && suggestions.length < 5;
        d = d.add(const Duration(days: 1))
      ) {
        final free = queryFreeTime(
          repo,
          state.schedule,
          d,
          minMinutes: sessionMinutes,
          fromHour: 8,
          toHour: 22,
        );
        for (final slot in free.free) {
          if (suggestions.length >= 5) break;
          suggestions.add({
            'date':
                '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
            'start': slot.start.toIso8601String(),
            'end': slot.end.toIso8601String(),
            'minutes': slot.minutes,
          });
        }
      }
      plans.add({
        'examId': exam.id,
        'courseName': exam.courseName,
        'examStartsAt': startsAt.toIso8601String(),
        'suggestions': suggestions,
      });
    }
    return plans;
  }

  Future<Object?> _suggestReviewPlan(Map<String, Object?> args) async {
    if (state.repository == null) {
      throw const AgentException('NOT_READY', '课表数据尚未加载');
    }
    final days = args['days'] as int? ?? 21;
    final sessionMinutes = args['sessionMinutes'] as int? ?? 60;
    return {
      'ok': true,
      'days': days,
      'sessionMinutes': sessionMinutes,
      'plans': _reviewPlans(days: days, sessionMinutes: sessionMinutes),
    };
  }

  Future<Object?> _addReviewPlan(Map<String, Object?> args) async {
    final examId = args['examId']! as String;
    final maxSessions = args['maxSessions'] as int? ?? 3;
    final sessionMinutes = args['sessionMinutes'] as int? ?? 60;
    final plans = _reviewPlans(days: 21, sessionMinutes: sessionMinutes);
    final match = plans.where((p) => p['examId'] == examId).toList();
    if (match.isEmpty) {
      throw const AgentException('EXAM_NOT_FOUND', '近期没有该 examId 的考试');
    }
    final plan = match.first;
    final suggestions = (plan['suggestions'] as List)
        .cast<Map>()
        .take(maxSessions)
        .toList();
    if (suggestions.isEmpty) {
      throw const AgentException('NO_FREE_SLOT', '考试前没有可用的复习空档');
    }
    final drafts = [
      for (final s in suggestions)
        CalendarEventDraft(
          title: '复习：${plan['courseName']}',
          startAt: DateTime.parse(s['start']! as String),
          endAt: DateTime.parse(s['end']! as String),
        ),
    ];
    final count = await state.addCalendarEventsBatch(
      drafts,
      historyTitle: '安排考试复习：${plan['courseName']}',
    );
    if (count == 0) throw const AgentException('ACTION_FAILED', '复习日程未写入');
    return {'ok': true, 'count': count, 'examId': examId};
  }

  Future<Object?> _listUpcomingExams(Map<String, Object?> args) async {
    final now = DateTime.now();
    final days = args['days'] as int? ?? 21;
    final limit = now.add(Duration(days: days));
    final rows = <Map<String, Object?>>[];
    for (final exam in state.exams) {
      final start = exam.startsAt;
      if (start == null) continue;
      final end = exam.endsAt ?? start;
      if (end.isBefore(now) || start.isAfter(limit)) continue;
      rows.add({
        'courseName': exam.courseName,
        'date':
            '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}',
        'startTime': exam.startTime,
        'endTime': exam.endTime,
        'startsAt': start.toIso8601String(),
        'location': exam.location,
        'seatNo': exam.seatNo,
      });
    }
    rows.sort(
      (a, b) => (a['startsAt']! as String).compareTo(b['startsAt']! as String),
    );
    return {'ok': true, 'days': days, 'exams': rows};
  }

  Map<String, Object?> _requireSemester() {
    final sem = state.semester;
    if (sem == null) {
      throw const AgentException('NOT_READY', '课表数据尚未加载');
    }
    return {'id': sem.id, 'name': sem.name, 'totalWeeks': sem.totalWeeks};
  }

  Future<Object?> _listSessions(Map<String, Object?> args) async {
    final sem = _requireSemester();
    final totalWeeks = sem['totalWeeks']! as int;
    final week =
        (args['week'] as int?) ?? state.currentWeek.clamp(1, totalWeeks);
    if (week < 1 || week > totalWeeks) {
      throw AgentException(
        'ACTION_ARGUMENT_INVALID',
        'week 超出学期范围 1..$totalWeeks',
      );
    }
    final onlyDay = args['weekday'] as int?;
    final days = onlyDay == null ? [1, 2, 3, 4, 5, 6, 7] : [onlyDay];
    final rows = <Map<String, Object?>>[];
    for (final day in days) {
      for (final s in state.sessionsAtWeek(week, day)) {
        final course = state.courseOf(s);
        rows.add({
          'sessionId': s.id,
          'courseId': s.courseId,
          'courseName': course?.name ?? s.courseId,
          'weekday': s.weekday,
          'startSlot': s.startSlot,
          'endSlot': s.endSlot,
          'time': state.schedule.rangeOf(s.startSlot, s.endSlot),
          'weeks': (s.weeks.toList()..sort()),
          'location': s.location,
          'teacher': s.teacher ?? course?.teacher,
          'adjusted': s.adjustedFrom != null,
        });
      }
    }
    rows.sort((a, b) {
      final d = (a['weekday']! as int).compareTo(b['weekday']! as int);
      return d != 0
          ? d
          : (a['startSlot']! as int).compareTo(b['startSlot']! as int);
    });
    return {
      'ok': true,
      'semesterId': sem['id'],
      'semesterName': sem['name'],
      'week': week,
      'currentWeek': state.currentWeek,
      'totalWeeks': totalWeeks,
      'sessions': rows,
    };
  }

  Future<Object?> _adjustSession(
    Map<String, Object?> args, {
    required bool recurring,
  }) async {
    _requireSemester();
    final id = args['sessionId']! as String;
    final semId = state.semester!.id;
    final matches = state.sessions.where(
      (s) => s.id == id && s.semesterId == semId,
    );
    if (matches.isEmpty) {
      throw AgentException('SESSION_NOT_FOUND', '当前学期没有 sessionId=$id');
    }
    final session = matches.first;
    final week = args['week']! as int;
    final startSlot = args['startSlot']! as int;
    final endSlot = args['endSlot']! as int;
    if (startSlot > endSlot) {
      throw const AgentException(
        'ACTION_ARGUMENT_INVALID',
        'startSlot 须不大于 endSlot',
      );
    }
    final weekday = args['weekday']! as int;
    final onlyThisWeek = recurring
        ? false
        : (args['onlyThisWeek'] as bool? ?? true);
    final repeat = args['repeatThroughWeek'] as int?;
    if (recurring && repeat != null && repeat < week) {
      throw const AgentException(
        'ACTION_ARGUMENT_INVALID',
        'repeatThroughWeek 须不小于 week',
      );
    }
    final ok = await state.adjustSession(
      session: session,
      week: week,
      onlyThisWeek: onlyThisWeek,
      weekday: weekday,
      startSlot: startSlot,
      endSlot: endSlot,
      repeatThroughWeek: recurring ? repeat : null,
      location: args['location'] as String?,
    );
    if (!ok) {
      throw const AgentException('ACTION_FAILED', '调课未生效：请核对周次、节次与当前课表');
    }
    return {
      'ok': true,
      'sessionId': id,
      'courseName': state.courseOf(session)?.name ?? session.courseId,
      'week': week,
      'weekday': weekday,
      'startSlot': startSlot,
      'endSlot': endSlot,
      'onlyThisWeek': onlyThisWeek,
      'time': state.schedule.rangeOf(startSlot, endSlot),
      'location': args['location'] ?? session.location,
    };
  }

  DateTime? _parseDate(Object? raw, String field) {
    if (raw == null) return null;
    final text = raw as String;
    final parsed = DateTime.tryParse(text);
    if (parsed == null) {
      throw AgentException(
        'ACTION_ARGUMENT_INVALID',
        '$field 不是有效 ISO-8601 时间',
      );
    }
    return parsed;
  }

  Future<Object?> _listEvents(Map<String, Object?> args) async {
    final from = _parseDate(args['from'], 'from');
    final to = _parseDate(args['to'], 'to');
    if (from != null && to != null && to.isBefore(from)) {
      throw const AgentException('ACTION_ARGUMENT_INVALID', 'to 须不早于 from');
    }
    final rows = <Map<String, Object?>>[];
    for (final event in state.calendarEvents) {
      if (from != null && event.endAt.isBefore(from)) continue;
      if (to != null && event.startAt.isAfter(to)) continue;
      rows.add({
        'eventId': event.id,
        'title': event.title,
        'startAt': event.startAt.toIso8601String(),
        'endAt': event.endAt.toIso8601String(),
        'location': event.location,
        'remindBeforeMinutes': event.remindBeforeMinutes,
        'completed': event.completed,
      });
    }
    rows.sort(
      (a, b) => (a['startAt']! as String).compareTo(b['startAt']! as String),
    );
    return {'ok': true, 'events': rows};
  }

  Future<Object?> _addEventsBatch(Map<String, Object?> args) async {
    final raw = (args['events']! as List).cast<Map>();
    final drafts = <CalendarEventDraft>[];
    for (final item in raw) {
      final start = DateTime.tryParse(item['startAt']! as String);
      final end = DateTime.tryParse(item['endAt']! as String);
      if (start == null || end == null || !end.isAfter(start)) {
        throw const AgentException(
          'ACTION_ARGUMENT_INVALID',
          'events 的时间格式无效或 endAt 不晚于 startAt',
        );
      }
      drafts.add(
        CalendarEventDraft(
          title: item['title']! as String,
          startAt: start,
          endAt: end,
          location: item['location'] as String?,
          remindBeforeMinutes: item['remindBeforeMinutes'] as int?,
        ),
      );
    }
    final count = await state.addCalendarEventsBatch(drafts);
    if (count == 0) {
      throw const AgentException('ACTION_FAILED', '批量日程未写入；请检查输入或本地保存状态');
    }
    return {'ok': true, 'count': count};
  }

  Future<Object?> _addEvent(Map<String, Object?> args) async {
    final title = (args['title']! as String).trim();
    if (title.isEmpty) {
      throw const AgentException('ACTION_ARGUMENT_INVALID', 'title 不能为空');
    }
    final start = _parseDate(args['startAt'], 'startAt')!;
    final end = _parseDate(args['endAt'], 'endAt')!;
    if (!end.isAfter(start)) {
      throw const AgentException(
        'ACTION_ARGUMENT_INVALID',
        'endAt 须晚于 startAt',
      );
    }
    final existingIds = state.calendarEvents.map((e) => e.id).toSet();
    final ok = await state.addCalendarEvent(
      title: title,
      startAt: start,
      endAt: end,
      location: args['location'] as String?,
      remindBeforeMinutes: args['remindBeforeMinutes'] as int?,
    );
    if (!ok) {
      throw const AgentException('ACTION_FAILED', '日程保存失败，请稍后重试');
    }
    final created = state.calendarEvents
        .where((e) => !existingIds.contains(e.id))
        .firstOrNull;
    return {
      'ok': true,
      'eventId': created?.id,
      'title': title,
      'startAt': start.toIso8601String(),
      'endAt': end.toIso8601String(),
      'location': created?.location ?? args['location'],
      'remindBeforeMinutes':
          created?.remindBeforeMinutes ?? args['remindBeforeMinutes'],
    };
  }
}
