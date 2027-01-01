part of 'app_state.dart';

extension AppStateCalendarPart on AppState {
  // ── 自建日历 ────────────────────────────────────────

  /// 新建一个日历事件。
  Future<bool> _addCalendarEventImpl({
    String? existingId,
    required String title,
    required DateTime startAt,
    required DateTime endAt,
    String? location,
    int? remindBeforeMinutes,
    String? relatedExamId,
    DateTime? relatedExamAt,
    bool? completed,
  }) async {
    final repo = _repository;
    if (repo == null || title.trim().isEmpty || !endAt.isAfter(startAt)) {
      return false;
    }
    final historyBefore = ScheduleEditSnapshot.capture(repo.document);
    // 回滚粒度统一成文档整卷快照，不再按下标把旧事件塞回去。
    final before = repo.document.clone();
    final list = repo.document.calendarEvents;
    final index = list.indexWhere((e) => e.id == existingId);
    if (existingId != null && index < 0) return false;
    final old = index < 0 ? null : list[index];
    final event = CalendarEvent(
      id: existingId ?? 'ce-${DateTime.now().microsecondsSinceEpoch}',
      note: old?.note,
      title: title.trim(),
      startAt: startAt,
      endAt: endAt,
      location: (location == null || location.trim().isEmpty)
          ? null
          : location.trim(),
      remindBeforeMinutes: remindBeforeMinutes,
      relatedExamId: relatedExamId ?? old?.relatedExamId,
      relatedExamAt: relatedExamAt ?? old?.relatedExamAt,
      completed: completed ?? old?.completed ?? false,
    );
    if (index < 0) {
      list.add(event);
    } else {
      list[index] = event;
    }
    return commitApplied(
      before,
      afterSuccess: () async {
        _recordEdit(
          kind: old == null
              ? ScheduleEditKind.calendarAdd
              : ScheduleEditKind.calendarUpdate,
          title: old == null ? '添加日程' : '修改日程',
          detail: '${event.title} · ${event.startAt.toIso8601String()}',
          before: historyBefore,
          after: ScheduleEditSnapshot.capture(repo.document),
        );
        notifyStateChanged();
        if (remindBeforeMinutes != null || old?.remindBeforeMinutes != null) {
          await rescheduleReminders();
        }
      },
    );
  }

  Future<bool> setCalendarEventCompleted(String id, bool completed) async {
    final event = calendarEvents.where((item) => item.id == id).firstOrNull;
    if (event == null) return false;
    return addCalendarEvent(
      existingId: event.id,
      title: event.title,
      startAt: event.startAt,
      endAt: event.endAt,
      location: event.location,
      remindBeforeMinutes: event.remindBeforeMinutes,
      relatedExamId: event.relatedExamId,
      relatedExamAt: event.relatedExamAt,
      completed: completed,
    );
  }

  /// 批量添加日程：一次保存、一条历史记录、一次撤销即可整体回滚。
  Future<int> addCalendarEventsBatch(
    List<CalendarEventDraft> drafts, {
    String historyTitle = '批量添加日程',
  }) async {
    final repo = _repository;
    if (repo == null || drafts.isEmpty) return 0;
    for (final d in drafts) {
      if (d.title.trim().isEmpty || !d.endAt.isAfter(d.startAt)) return 0;
    }
    final doc = repo.document;
    final historyBefore = ScheduleEditSnapshot.capture(doc);
    // 回滚粒度统一成文档整卷快照。
    final before = doc.clone();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    for (var i = 0; i < drafts.length; i++) {
      final d = drafts[i];
      doc.calendarEvents.add(
        CalendarEvent(
          id: 'ce-$stamp-$i',
          title: d.title.trim(),
          startAt: d.startAt,
          endAt: d.endAt,
          location: d.location,
          remindBeforeMinutes: d.remindBeforeMinutes,
        ),
      );
    }
    _repository = Repository(doc);
    final ok = await commitApplied(
      before,
      afterSuccess: () async {
        _recordEdit(
          kind: ScheduleEditKind.calendarBatchAdd,
          title: historyTitle,
          detail:
              '${drafts.length} 个日程：${drafts.take(3).map((d) => d.title).join('、')}${drafts.length > 3 ? ' …' : ''}',
          before: historyBefore,
          after: ScheduleEditSnapshot.capture(doc),
        );
        await rescheduleReminders();
      },
    );
    return ok ? drafts.length : 0;
  }

  /// 删除一个自建日历事件。
  Future<void> removeCalendarEvent(String id) async {
    final repo = _repository;
    if (repo == null) return;
    final historyBefore = ScheduleEditSnapshot.capture(repo.document);
    final removed = repo.document.calendarEvents
        .where((e) => e.id == id)
        .map((e) => e.remindBeforeMinutes)
        .toList();
    final previous = repo.document.calendarEvents
        .where((e) => e.id == id)
        .toList();
    final before = repo.document.clone();
    repo.document.calendarEvents.removeWhere((e) => e.id == id);
    await commitApplied(
      before,
      afterSuccess: () async {
        if (previous.isNotEmpty) {
          _recordEdit(
            kind: ScheduleEditKind.calendarRemove,
            title: '删除日程',
            detail: previous.first.title,
            before: historyBefore,
            after: ScheduleEditSnapshot.capture(repo.document),
          );
          notifyStateChanged();
        }
        // 删掉的日程如果排过提醒，必须重排一次把它撤掉，
        // 否则闹钟还在原生侧挂着，到点照样响。
        if (removed.any((m) => m != null)) await rescheduleReminders();
      },
    );
  }
}
