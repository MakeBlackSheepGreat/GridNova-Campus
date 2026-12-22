part of 'app_state.dart';

extension AppStateAdjustmentsPart on AppState {
  /// 调课：把某一次课调整到别的时间 / 地点。
  ///
  /// 本地调课（如「本周三第 3-4 节改到周五第 5-6 节」）由用户手动记录。
  ///
  /// ## 为什么不去改原记录
  ///
  /// 同步时 `Repository.applyBundle` 会先把该数据源的 sessions 整体
  /// `removeWhere` 掉再重建，本地对原记录的 weeks 改动一定会被抓取
  /// 结果覆盖回去——用户调完课，下次同步就白调了。
  ///
  /// 所以这里只**新增**一条带 `adjustedFrom` 的本地记录，原记录原样
  /// 不动；显示时由 [sessionsAtWeek] 把原记录被顶掉的那一周过滤掉。
  /// 同步重建原记录也没关系，过滤是每次渲染现算的。
  ///
  /// [onlyThisWeek] 为 true 时只影响 [week] 这一周，为 false 时该周
  /// 及之后都按新时间。
  Future<bool> adjustSession({
    required CourseSession session,
    required int week,
    required bool onlyThisWeek,
    required int weekday,
    required int startSlot,
    required int endSlot,
    int? repeatThroughWeek,
    String? location,
  }) async {
    final repo = _repository;
    final sem = semester;
    if (repo == null || sem == null) return false;
    if (weekday < 1 ||
        weekday > 7 ||
        startSlot < 1 ||
        endSlot < startSlot ||
        endSlot > schedule.slotCount) {
      return false;
    }
    final doc = repo.document;

    // 键里用 slotKey（不含 weeks），同步重建后仍能对上。
    final source =
        parseAdjustment(session.adjustedFrom)?.source ?? session.slotKey;
    final rangeKey = onlyThisWeek
        ? '$week'
        : repeatThroughWeek == null
        ? '$week+'
        : '$week-$repeatThroughWeek';
    final key = '$source#$rangeKey';
    final originals = repo
        .sessionsOf(sem.id)
        .where((s) => s.adjustedFrom == null && s.slotKey == source);
    if (week < 1 ||
        week > sem.totalWeeks ||
        (repeatThroughWeek != null &&
            (repeatThroughWeek < week || repeatThroughWeek > sem.totalWeeks))) {
      return false;
    }
    final weeks = <int>{
      for (
        var w = week;
        w <= (repeatThroughWeek ?? (onlyThisWeek ? week : sem.totalWeeks));
        w++
      )
        if (repeatThroughWeek != null || originals.any((s) => s.inWeek(w))) w,
    };
    if (weeks.isEmpty) return false;
    final historyBefore = ScheduleEditSnapshot.capture(doc);

    final previousSessions = List<CourseSession>.of(doc.sessions);
    final previousHistory = List<AdjustmentHistoryEntry>.of(
      doc.adjustmentHistory,
    );
    final replacedAdjustments = doc.sessions.where((item) {
      if (item.semesterId != sem.id || item.adjustedFrom == null) return false;
      final existing = parseAdjustment(item.adjustedFrom);
      return existing?.source == source &&
          existing?.week == week &&
          (item.adjustedFrom == key ||
              (!onlyThisWeek && existing?.recurring == true));
    }).toList();
    if (replacedAdjustments.isNotEmpty) {
      doc.adjustmentHistory.add(
        AdjustmentHistoryEntry(
          id: 'ah-${DateTime.now().microsecondsSinceEpoch}',
          semesterId: sem.id,
          sourceSlotKey: source,
          startWeek: week,
          previousAdjustments: replacedAdjustments,
          changedAt: DateTime.now(),
        ),
      );
      if (doc.adjustmentHistory.length > 100) {
        doc.adjustmentHistory.removeAt(0);
      }
    }
    // 同一格同一周重复调课时，先清掉旧的那条，避免叠成一堆。
    doc.sessions.removeWhere((x) {
      if (x.semesterId != sem.id || x.adjustedFrom == null) return false;
      final existing = parseAdjustment(x.adjustedFrom);
      return x.adjustedFrom == key ||
          (!onlyThisWeek &&
              existing?.source == source &&
              existing?.week == week &&
              existing?.recurring == true);
    });

    doc.sessions.add(
      CourseSession(
        // id 由 key 派生，重复调课不会产生多条。
        id: 'adj-${key.hashCode}',
        courseId: session.courseId,
        semesterId: session.semesterId,
        weekday: weekday,
        startSlot: startSlot,
        endSlot: endSlot,
        weeks: weeks,
        location: location ?? session.location,
        teacher: session.teacher,
        topic: session.topic,
        provenance: Provenance(
          sourceId: AppState.localAdjustSource,
          fetchedAt: DateTime.now(),
        ),
        adjustedFrom: key,
      ),
    );

    repo.invalidateIndex();
    try {
      await _vault?.save();
    } catch (_) {
      doc.sessions
        ..clear()
        ..addAll(previousSessions);
      doc.adjustmentHistory
        ..clear()
        ..addAll(previousHistory);
      repo.invalidateIndex();
      _repository = Repository(doc);
      notifyStateChanged();
      return false;
    }
    _recordEdit(
      kind: ScheduleEditKind.sessionAdjust,
      title: '调课',
      detail:
          '${repo.courseById(session.courseId)?.name ?? session.courseId} · 第$week周 周${'一二三四五六日'[weekday - 1]} 第$startSlot-$endSlot节',
      before: historyBefore,
      after: ScheduleEditSnapshot.capture(doc),
    );
    await rescheduleReminders();
    await _refreshCalendar();
    notifyStateChanged();
    return true;
  }

  /// 撤销某条调课记录。
  Future<void> removeAdjustment(CourseSession adjusted) async {
    final repo = _repository;
    if (repo == null) return;
    final key = adjusted.adjustedFrom;
    if (key == null) return;
    final previousSessions = List<CourseSession>.of(repo.document.sessions);
    repo.document.sessions.removeWhere(
      (x) => x.semesterId == adjusted.semesterId && x.adjustedFrom == key,
    );
    repo.invalidateIndex();
    try {
      await _vault?.save();
    } catch (_) {
      repo.document.sessions
        ..clear()
        ..addAll(previousSessions);
      repo.invalidateIndex();
      _repository = Repository(repo.document);
      notifyStateChanged();
      return;
    }
    await rescheduleReminders();
    await _refreshCalendar();
    notifyStateChanged();
  }

  Future<bool> restoreAdjustmentHistory(String historyId) async {
    final repo = _repository;
    if (repo == null) return false;
    final doc = repo.document;
    final index = doc.adjustmentHistory.indexWhere(
      (entry) => entry.id == historyId,
    );
    if (index < 0) return false;
    final entry = doc.adjustmentHistory[index];
    final previousSessions = List<CourseSession>.of(doc.sessions);
    final previousHistory = List<AdjustmentHistoryEntry>.of(
      doc.adjustmentHistory,
    );
    doc.sessions.removeWhere((item) {
      if (item.semesterId != entry.semesterId || item.adjustedFrom == null) {
        return false;
      }
      final rule = parseAdjustment(item.adjustedFrom);
      return rule?.source == entry.sourceSlotKey &&
          rule?.week == entry.startWeek;
    });
    doc.sessions.addAll(entry.previousAdjustments);
    doc.adjustmentHistory.removeAt(index);
    repo.invalidateIndex();
    try {
      await _vault?.save();
    } catch (_) {
      doc.sessions
        ..clear()
        ..addAll(previousSessions);
      doc.adjustmentHistory
        ..clear()
        ..addAll(previousHistory);
      repo.invalidateIndex();
      _repository = Repository(doc);
      notifyStateChanged();
      return false;
    }
    await rescheduleReminders();
    await _refreshCalendar();
    notifyStateChanged();
    return true;
  }
}
