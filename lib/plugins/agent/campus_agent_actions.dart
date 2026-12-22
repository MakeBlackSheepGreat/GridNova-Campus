/// 宿主校园动作桥：只收集当前已启用插件在 `ai.tool` 槽位声明的动作，
/// 并将其映射到 AppState 的受控读写方法。Agent 本身不接触文件或 Shell。
library;

import '../../ui/state/app_state.dart';
import '../app_plugins.dart';
import '../plugin_kernel.dart';
import 'agent_actions.dart';
import 'agent_types.dart';

typedef AgentActionExecutor =
    Future<Object?> Function(Map<String, Object?> args);

class CampusAgentActionBridge {
  CampusAgentActionBridge({
    required this.state,
    PluginKernel? kernel,
    Map<String, AgentActionExecutor> extraExecutors = const {},
  }) : kernel = kernel ?? appPlugins,
       _extraExecutors = Map.unmodifiable(extraExecutors);

  final AppState state;
  final PluginKernel kernel;
  final Map<String, AgentActionExecutor> _extraExecutors;

  static const Set<String> supportedActionNames = {
    'timetable.list_sessions',
    'timetable.adjust_session',
    'timetable.update_course_time',
    'calendar.list_events',
    'calendar.add_event',
  };

  late final Map<String, AgentActionExecutor> _executors = {
    'timetable.list_sessions': _listSessions,
    'timetable.adjust_session': (args) =>
        _adjustSession(args, recurring: false),
    'timetable.update_course_time': (args) =>
        _adjustSession(args, recurring: true),
    'calendar.list_events': _listEvents,
    'calendar.add_event': _addEvent,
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
      tools.add(AgentActionTool(spec: spec, execute: execute));
    }
    return List.unmodifiable(tools);
  }

  AgentToolRegistry buildRegistry() =>
      AgentToolRegistry.fromTools(buildTools());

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
