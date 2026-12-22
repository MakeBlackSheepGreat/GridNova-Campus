part of '../timetable_page.dart';

extension _TimetableBuildersPart on _TimetablePageState {
  List<CourseSession> _visibleSessions(AppState state, int week, int day) {
    final sessions = state.sessionsAtWeek(week, day);
    if (!state.showCustomCoursesOnly) return sessions;
    return sessions
        .where(
          (s) =>
              state.courseOf(s)?.provenance?.sourceId ==
              Repository.customSourceId,
        )
        .toList();
  }

  List<Widget> _buildBlocks({
    required AppState state,
    required Schedule schedule,
    required int days,
    required List<int> weekdays,
    required double slotHeight,
    required double bandGap,
    required double totalWidth,
    required int week,
  }) {
    final blocks = <Widget>[];
    final colWidth = totalWidth / days;
    for (var column = 0; column < days; column++) {
      final day = weekdays[column];
      final sessions = _visibleSessions(state, week, day);
      // 同一格多门课时横向切分。
      final grouped = groupSessionsBySlot(sessions);
      for (final group in grouped) {
        // 同一时间格有多门课时，不再横向切成几条窄缝——那样课程名只能竖排。
        // 参考成熟课程表 App 的做法：占满整格，内部纵向堆叠，
        // 顶部打一个「重课」角标提示冲突。
        final items = <(Course, CourseSession)>[];
        for (final s in group.sessions) {
          final course = state.courseOf(s);
          if (course != null) items.add((course, s));
        }
        if (items.isEmpty) continue;

        final first = items.first.$2;

        // 严格贴合网格。
        //
        // 之前上下各缩了一点（top + 1.5、bottom - 3），
        // 格子与网格线精确对齐。
        //
        // 之前 top 加 2、height 减 4，虽然看起来有间隙，
        // 但每格都少 4px，累积下来越往下的格子偏移越大——
        // 这就是「课程格子和背景网格高度不匹配」的原因。
        //
        // 现在：格子的上下边界严格等于网格线的位置，
        // 间隙靠内层 padding 制造，不影响定位。
        final top = slotOffset(first.startSlot, slotHeight, bandGap);
        final bottom = slotOffset(first.endSlot + 1, slotHeight, bandGap);
        final fullHeight = bottom - top;
        final gap = state.columnGap;

        // 这一格有没有日程撞进来。
        //
        // 撞课时**上下分栏**：课程占上半，日程占下半。
        //
        // 试过左右并排，不行——720px 屏 6 列布局下每列约 96px，
        // 减掉间隙再对半只剩约 46px，「高等数学」这种四字课名
        // 会被压成一个字一行，而且 System 还会报 RIGHT OVERFLOWED。
        //
        // 上下分栏保住整列宽度，文字能横排；代价是高度减半，
        // 但课表格子本来就是「高度富裕、宽度紧张」，这个交换划算。
        final clash = _hasEventClash(
          state,
          week,
          day,
          schedule,
          group.sessions,
        );
        final left = column * colWidth + gap;
        final width = colWidth - gap * 2;
        final height = clash ? fullHeight / 2 - 1 : fullHeight;

        blocks.add(
          Positioned(
            left: left,
            top: top,
            width: width,
            height: height,
            // RepaintBoundary 把每个课程块隔成独立图层：
            // 横向翻页时只有新滑入的那一列重绘，已渲染的格子
            // 直接复用缓存的图层。一周 20+ 个块，省下来的重绘很可观。
            child: RepaintBoundary(
              child: Padding(
                padding: const EdgeInsets.all(1.5),
                child: items.length > 1
                    ? StackedBlock(
                        items: items,
                        displayNames: {
                          for (final item in items)
                            item.$1.id: state.displayCourseName(item.$1),
                        },
                        onTap: (i) => _openDetail(
                          context,
                          state,
                          items[i].$1,
                          items[i].$2,
                        ),
                        // 字号跟随设置：之前这里不传，重课堆叠用了写死的 9.5/8，
                        // 于是同一屏里有的格子字号跟手，有的不跟。
                        nameFontSize: state.courseFontSize,
                        locationFontSize: state.locationFontSize,
                      )
                    : CourseBlock(
                        session: first,
                        course: items.first.$1,
                        displayName: state.displayCourseName(items.first.$1),
                        isInProgress: state.isSessionInProgress(first),
                        dense: height < 52,
                        nameFontSize: state.courseFontSize,
                        locationFontSize: state.locationFontSize,
                        showLocation: state.showLocation,
                        opacity: state.cardOpacity,
                        centerContent: state.centerCardContent,
                        locationOnOwnLine: state.locationOnOwnLine,
                        borderWidth: state.cardBorderWidth,
                        // 长按快捷菜单：由「交互 → 长按快捷菜单」控制
                        onLongPress: state.longPressMenu
                            ? () => _showQuickMenu(
                                context,
                                state,
                                items.first.$1,
                                first,
                              )
                            : null,
                        onTap: () =>
                            _openDetail(context, state, items.first.$1, first),
                      ),
              ),
            ),
          ),
        );
      }
    }

    // 考试块：叠加在课程之上。
    //
    // 考试只在特定某一天，不像课程按周重复。这里把「第 N 周、周几」
    // 匹配上的考试画成一个小卡片，位置落在它开考的那一节。
    if (state.showExamInTimetable) {
      blocks.addAll(
        _buildExamBlocks(
          state: state,
          schedule: schedule,
          week: week,
          days: days,
          weekdays: weekdays,
          slotHeight: slotHeight,
          bandGap: bandGap,
          colWidth: colWidth,
        ),
      );
    }

    // ── 自建日程 ──
    //
    // 日程按「具体时间」存（14:30-15:20），课表按「节次」排，
    // 这里把时间换算成覆盖到的节次范围。
    //
    // 放在课程之后添加：日程块叠在课程块上层——用户自己加的
    // 事情更需要被看见，哪怕和某节课时间重叠。
    final sem = state.semester;
    if (sem != null) {
      for (var column = 0; column < days; column++) {
        final day = weekdays[column];
        final dayDate = sem.dateOf(week, day);
        for (final ev in state.calendarEvents) {
          if (ev.startAt.year != dayDate.year ||
              ev.startAt.month != dayDate.month ||
              ev.startAt.day != dayDate.day) {
            continue;
          }

          final startMin = ev.startAt.hour * 60 + ev.startAt.minute;
          final endMin = ev.endAt.hour * 60 + ev.endAt.minute;
          int? firstSlot;
          int? lastSlot;
          for (var i = 1; i <= schedule.slotCount; i++) {
            final s = schedule.slotAt(i);
            final sm = s.startTime.hour * 60 + s.startTime.minute;
            final em = s.endTime.hour * 60 + s.endTime.minute;
            // 有交集就算覆盖
            if (em > startMin && sm < endMin) {
              firstSlot ??= i;
              lastSlot = i;
            }
          }
          if (firstSlot == null || lastSlot == null) continue;

          // 判断这个日程是否与当天某节课时间重叠。
          //
          // 重叠时日程块会盖住课程块，边框加粗提示「这里撞课了」。
          final daySessions = _visibleSessions(state, week, day);
          final overlap = daySessions.any((s) {
            final cs = schedule.slotAt(s.startSlot);
            final ce = schedule.slotAt(s.endSlot);
            final csm = cs.startTime.hour * 60 + cs.startTime.minute;
            final cem = ce.endTime.hour * 60 + ce.endTime.minute;
            return cem > startMin && csm < endMin;
          });

          final top = slotOffset(firstSlot, slotHeight, bandGap);
          final bottom = slotOffset(lastSlot + 1, slotHeight, bandGap);
          final gap = state.columnGap;

          // 撞课时占下半，和课程块（上半）互不遮挡。
          //
          // 演进过程：一律整列宽 → 把课程完全盖住；改成左右各半 →
          // 半宽只剩约 46px，中文被压成竖排还报 RIGHT OVERFLOWED。
          // 现在上下分栏，宽度不损失，两块都能看清、都能点。
          final fullLeft = column * colWidth + gap;
          final fullWidth = colWidth - gap * 2;
          final spanHeight = bottom - top;
          final halfHeight = spanHeight / 2;
          final evTop = overlap ? top + halfHeight + 1 : top;
          final evHeight = overlap ? halfHeight - 1 : spanHeight;

          blocks.add(
            Positioned(
              left: fullLeft,
              top: evTop,
              width: fullWidth,
              height: evHeight,
              child: Padding(
                padding: const EdgeInsets.all(1.5),
                child: _EventBlock(
                  event: ev,
                  isOverlapping: overlap,
                  onTap: () => showEventEditor(context, existing: ev),
                ),
              ),
            ),
          );
        }
      }
    }

    return blocks;
  }

  /// 这一格有没有日程撞进来。
  ///
  /// 课程块要知道「要不要收窄」，得先问日程。判据和日程块自己算
  /// overlap 时完全一致：按分钟区间求交。
  bool _hasEventClash(
    AppState state,
    int week,
    int day,
    Schedule schedule,
    List<CourseSession> sessions,
  ) {
    final sem = state.semester;
    if (sem == null) return false;
    final dayDate = sem.dateOf(week, day);
    if (sessions.isEmpty) return false;

    for (final ev in state.calendarEvents) {
      if (ev.startAt.year != dayDate.year ||
          ev.startAt.month != dayDate.month ||
          ev.startAt.day != dayDate.day) {
        continue;
      }
      final startMin = ev.startAt.hour * 60 + ev.startAt.minute;
      final endMin = ev.endAt.hour * 60 + ev.endAt.minute;
      for (final s in sessions) {
        final cs = schedule.slotAt(s.startSlot);
        final ce = schedule.slotAt(s.endSlot);
        final csm = cs.startTime.hour * 60 + cs.startTime.minute;
        final cem = ce.endTime.hour * 60 + ce.endTime.minute;
        if (cem > startMin && csm < endMin) return true;
      }
    }
    return false;
  }

  /// 把当周的考试画成课表格子里的卡片。
  List<Widget> _buildExamBlocks({
    required AppState state,
    required Schedule schedule,
    required int week,
    required int days,
    required List<int> weekdays,
    required double slotHeight,
    required double bandGap,
    required double colWidth,
  }) {
    final out = <Widget>[];
    final sem = state.semester;
    if (sem == null) return out;

    final exams = state.repository?.document.exams ?? const <ExamRecord>[];
    for (final e in exams) {
      if (e.semesterId != sem.id) continue;
      final start = e.startsAt;
      if (start == null) continue;

      // 必须落在当前显示的周
      if (sem.weekOf(start) != week) continue;

      final day = start.weekday;
      final column = weekdays.indexOf(day);
      if (column < 0) continue;

      final slot = _slotAtTime(schedule, start);
      if (slot == null) continue;

      // 考试占 2 小节（一场 100 分钟 ≈ 两节）。
      // 只画 1 节会让它看起来像普通一节课，和课程混在一起分不清。
      final span = (slot + 1 <= schedule.slotCount) ? 2 : 1;

      // 与课程块用完全相同的定位与留白参数。
      //
      // 之前这里写死 left +1 / width -2 / top +1 / height -2，
      // 而课程块用的是 columnGap 与内层 Padding(1.5)——两套参数
      // 导致考试格子比课程格子窄、矮，内容还容易溢出。
      final top = slotOffset(slot, slotHeight, bandGap);
      final bottom = slotOffset(slot + span, slotHeight, bandGap);
      final gap = state.columnGap;
      out.add(
        Positioned(
          left: column * colWidth + gap,
          top: top,
          width: colWidth - gap * 2,
          height: bottom - top,
          // 与课程块一致：间隙靠 Padding 制造，不影响 Positioned 边界
          child: Padding(
            padding: const EdgeInsets.all(1.5),
            child: ExamBlock(
              exam: e,
              onTap: () => _openExamDetail(context, e),
              // 与课程格子用完全相同的参数，只多一个「考试」角标。
              nameFontSize: state.courseFontSize,
              locationFontSize: state.locationFontSize,
              opacity: state.cardOpacity,
              borderWidth: state.cardBorderWidth,
              centerContent: state.centerCardContent,
              colorSeed: e.courseName.hashCode,
            ),
          ),
        ),
      );
    }
    return out;
  }
}
