/// 提醒调度服务。
///
/// 把课表 / 考试转换成平台层的提醒任务。核心逻辑：
///
///   1. 从当前学期取未来 7 天的所有课时
///   2. 每节课算出「开课前 N 分钟」的时间点
///   3. 过滤掉免打扰时段内的提醒
///   4. 整体提交给平台层重排
///
/// 为什么只排 7 天：课表随时可能变（调课、停课），排太远会留下
/// 陈旧任务；而 Android 对 pending alarm 数量也有软上限。
/// 每次同步、每次启动都会重排，7 天足够覆盖。
library;

import 'package:flutter/foundation.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../platform/platform_bridge.dart';

class ReminderService {
  const ReminderService._();

  /// 提前排多少天。
  static const _horizonDays = 7;

  /// 重排全部提醒。
  ///
  /// 返回实际排入的条数。未开启提醒时返回 0 并清空已有任务。
  static Future<int> reschedule({
    required Repository repo,
    required Semester? semester,
    required bool enabled,
    required int beforeMinutes,
    required int examBeforeMinutes,
    required bool notifyOnExamDay,
    required bool quietHoursEnabled,
    required int quietStart,
    required int quietEnd,
  }) async {
    if (!PlatformBridge.supported) return 0;

    if (!enabled || semester == null) {
      await PlatformBridge.cancelReminders();
      return 0;
    }

    final specs = buildSpecs(
      repo: repo,
      semester: semester,
      now: DateTime.now(),
      beforeMinutes: beforeMinutes,
      examBeforeMinutes: examBeforeMinutes,
      notifyOnExamDay: notifyOnExamDay,
      quietHoursEnabled: quietHoursEnabled,
      quietStart: quietStart,
      quietEnd: quietEnd,
    );

    debugPrint('[reminders] 准备排入 ${specs.length} 条');
    return PlatformBridge.scheduleReminders(specs);
  }

  /// 纯计算：把课表 / 考试换算成待排程的提醒列表。
  ///
  /// 从 [reschedule] 里抽出来是为了可测——原实现把「算」和「提交给
  /// 平台层」揉在一个方法里，而非 Android 平台上 [PlatformBridge.supported]
  /// 为 false 会直接 return 0，导致时间换算逻辑一行都测不到。
  ///
  /// 这里不碰任何平台接口，只依赖传入的数据和 [now]。
  @visibleForTesting
  static List<ReminderSpec> buildSpecs({
    required Repository repo,
    required Semester semester,
    required DateTime now,
    required int beforeMinutes,
    required int examBeforeMinutes,
    required bool notifyOnExamDay,
    required bool quietHoursEnabled,
    required int quietStart,
    required int quietEnd,
  }) {
    final until = now.add(const Duration(days: _horizonDays));
    final specs = <ReminderSpec>[];

    // ── 上课提醒 ──
    for (final session in repo.effectiveSessions(semester.id)) {
      final course = repo.courseById(session.courseId);
      if (course == null) continue;

      for (var d = 0; d <= _horizonDays; d++) {
        final day = DateTime(
          now.year,
          now.month,
          now.day,
        ).add(Duration(days: d));
        final week = semester.weekOf(day);
        if (week <= 0 || week > semester.totalWeeks) continue;
        if (!session.inWeek(week)) continue;
        if (day.weekday != session.weekday) continue;

        final start = _sessionStart(semester, repo, day, session);
        if (start == null) continue;

        final trigger = start.subtract(Duration(minutes: beforeMinutes));
        if (trigger.isBefore(now) || trigger.isAfter(until)) continue;
        if (_inQuietHours(trigger, quietHoursEnabled, quietStart, quietEnd)) {
          continue;
        }

        specs.add(
          ReminderSpec(
            id: '${session.id}|$d'.hashCode,
            triggerAt: trigger,
            channel: 'class',
            title: '${course.name} · $beforeMinutes 分钟后上课',
            body: [
              if (session.location != null) session.location!,
              if (course.teacher != null) course.teacher!,
              _slotText(repo, session),
            ].where((e) => e.isNotEmpty).join(' · '),
            subText: '第 $week 周',
          ),
        );
      }
    }

    // ── 考试提醒 ──
    if (notifyOnExamDay) {
      for (final exam in repo.examsOf(semester.id)) {
        final start = exam.startsAt;
        if (start == null) continue;

        final trigger = start.subtract(Duration(minutes: examBeforeMinutes));
        if (trigger.isBefore(now) || trigger.isAfter(until)) continue;
        if (_inQuietHours(trigger, quietHoursEnabled, quietStart, quietEnd)) {
          continue;
        }

        specs.add(
          ReminderSpec(
            id: 'exam|${exam.id}'.hashCode,
            triggerAt: trigger,
            channel: 'exam',
            title: '${exam.courseName} · $examBeforeMinutes 分钟后开考',
            body: [
              if (exam.location != null) exam.location!,
              if (exam.seatNo != null) '座位 ${exam.seatNo}',
            ].where((e) => e.isNotEmpty).join(' · '),
            subText: '考试提醒',
          ),
        );
      }
    }

    // ── 自建日程提醒 ──
    //
    // 之前这里只有课程和考试，用户自己加的日程建完就是死的——
    // 「明天11点去东八抽签」记下来也不会响。
    for (final event in repo.document.calendarEvents) {
      final before = event.remindBeforeMinutes;
      if (before == null) continue;

      final trigger = event.startAt.subtract(Duration(minutes: before));
      if (trigger.isBefore(now) || trigger.isAfter(until)) continue;
      if (_inQuietHours(trigger, quietHoursEnabled, quietStart, quietEnd)) {
        continue;
      }

      final when = before <= 0 ? '现在开始' : '$before 分钟后开始';
      specs.add(
        ReminderSpec(
          id: 'event|${event.id}'.hashCode,
          triggerAt: trigger,
          channel: 'event',
          title: '${event.title} · $when',
          body: [
            if (event.location != null && event.location!.isNotEmpty)
              event.location!,
            '${_two(event.startAt.hour)}:${_two(event.startAt.minute)}',
          ].join(' · '),
          subText: '日程提醒',
        ),
      );
    }

    return specs;
  }

  static String _two(int v) => v.toString().padLeft(2, '0');

  /// 某节课在指定日期的开始时刻。
  static DateTime? _sessionStart(
    Semester semester,
    Repository repo,
    DateTime day,
    CourseSession session,
  ) {
    final slot = repo.document.settings.schedule.slotAt(session.startSlot);
    final parts = slot.start.split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return DateTime(day.year, day.month, day.day, h, m);
  }

  static String _slotText(Repository repo, CourseSession session) {
    final schedule = repo.document.settings.schedule;
    final a = schedule.slotAt(session.startSlot);
    final b = schedule.slotAt(session.endSlot);
    return '${a.start}-${b.end}';
  }

  /// 是否落在免打扰时段。
  ///
  /// 支持跨零点（如 23:00 ~ 07:00）。
  static bool _inQuietHours(DateTime t, bool enabled, int start, int end) {
    if (!enabled) return false;
    final h = t.hour;
    if (start == end) return false;
    if (start < end) {
      return h >= start && h < end;
    }
    // 跨零点
    return h >= start || h < end;
  }
}
