part of '../timetable_page.dart';

extension _TimetableInteractionsPart on _TimetablePageState {
  /// 打开考试详情。与课程详情用同一套弹窗样式。
  void _openExamDetail(BuildContext context, ExamRecord exam) {
    showExamDetail(context, exam, semester: context.read<AppState>().semester);
  }

  /// 找出某个时刻对应的节次（1 基）。找不到返回 null。
  int? _slotAtTime(Schedule schedule, DateTime t) {
    final minutes = t.hour * 60 + t.minute;
    for (var i = 1; i <= schedule.slotCount; i++) {
      final s = schedule.slotAt(i);
      final parts = s.start.split(':');
      if (parts.length < 2) continue;
      final sm =
          (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
      if (minutes >= sm && minutes < sm + 45) return i;
    }
    // 兜底：早于第一节的按第一节算
    final first = schedule.slotAt(1);
    final fp = first.start.split(':');
    if (fp.length >= 2) {
      final fm = (int.tryParse(fp[0]) ?? 0) * 60 + (int.tryParse(fp[1]) ?? 0);
      if (minutes < fm) return 1;
    }
    return null;
  }

  /// 长按课程弹出的快捷菜单。
  ///
  /// 比「点开详情 → 再找操作」少一步，适合高频操作（看地点、复制课名）。
  void _showQuickMenu(
    BuildContext context,
    AppState state,
    Course course,
    CourseSession session,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => GlassSheet(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              course.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.title.copyWith(fontSize: 17, height: 1.3),
            ),
            const SizedBox(height: 4),
            Text(
              [
                if (course.teacher != null) course.teacher!,
                if (session.displayLocation != null)
                  '@${session.displayLocation}',
              ].join(' · '),
              style: AppTheme.caption.copyWith(
                fontSize: 11.5,
                color: AppTheme.textTertiary,
              ),
            ),
            const SizedBox(height: 18),
            _QuickAction(
              icon: Icons.info_outline_rounded,
              label: '查看详情',
              onTap: () {
                Navigator.of(ctx).pop();
                _openDetail(context, state, course, session);
              },
            ),
            // 本地调课：记录临时改期、换教室等个人调整。
            _QuickAction(
              icon: Icons.edit_calendar_rounded,
              label: '调整本次课（调课）',
              onTap: () {
                Navigator.of(ctx).pop();
                showSessionEditSheet(context, course: course, session: session);
              },
            ),
            _QuickAction(
              icon: Icons.place_outlined,
              label: session.displayLocation == null
                  ? '无地点信息'
                  : '复制地点「${session.displayLocation}」',
              enabled: session.displayLocation != null,
              onTap: () {
                Navigator.of(ctx).pop();
                if (session.displayLocation != null) {
                  Clipboard.setData(
                    ClipboardData(text: session.displayLocation!),
                  );
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        content: Text('已复制「${session.displayLocation}」'),
                      ),
                    );
                }
              },
            ),
            _QuickAction(
              icon: Icons.content_copy_rounded,
              label: '复制课程名',
              onTap: () {
                Navigator.of(ctx).pop();
                Clipboard.setData(ClipboardData(text: course.name));
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(const SnackBar(content: Text('已复制课程名')));
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openDetail(
    BuildContext context,
    AppState state,
    Course course,
    CourseSession session,
  ) {
    HapticFeedback.selectionClick();
    final week = state.selectedWeek;
    // 找出同一门课的其他时段，方便学生看清"这门课这周还有哪几节"。
    final siblings = state
        .sessionsAt(session.weekday)
        .where((s) => s.courseId == course.id && s.id != session.id)
        .toList();
    final sameCourseOtherDays = <CourseSession>[];
    for (var d = 1; d <= 7; d++) {
      if (d == session.weekday) continue;
      sameCourseOtherDays.addAll(
        state.sessionsAt(d).where((s) => s.courseId == course.id),
      );
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => CourseDetailSheet(
        course: course,
        displayName: state.displayCourseName(course),
        session: session,
        schedule: state.schedule,
        week: week,
        semester: state.semester,
        otherSessions: [...siblings, ...sameCourseOtherDays],
        onShowOtherWeek: (w) {
          Navigator.of(context).pop();
          state.selectWeek(w);
        },
        // 调课记录要和普通格子区分开：用户改过之后得能一眼看出来，
        // 否则分不清「导入的原始安排」和「本地手动调整」。
        originHint: originHintFor(state, session),
        onEditAlias: () async {
          final controller = TextEditingController(
            text: state.displayCourseName(course) == course.name
                ? ''
                : state.displayCourseName(course),
          );
          final alias = await showDialog<String>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('设置课表简称'),
              content: TextField(
                controller: controller,
                autofocus: true,
                maxLength: 24,
                decoration: const InputDecoration(
                  labelText: '简称',
                  hintText: '留空可恢复原课程名称',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () =>
                      Navigator.pop(dialogContext, controller.text),
                  child: const Text('保存'),
                ),
              ],
            ),
          );
          controller.dispose();
          if (alias != null) await state.setCourseAlias(course, alias);
        },
        onAskAi: () {
          Navigator.of(context).pop();
          final courseName = state.displayCourseName(course);
          final teacher = session.teacher ?? course.teacher;
          final place = session.location;
          final contextText = [
            '当前选中课程：$courseName',
            '时间：星期${'一二三四五六日'[session.weekday - 1]} 第${session.startSlot}-${session.endSlot}节 · 第$week周',
            if (teacher != null && teacher.trim().isNotEmpty) '教师：$teacher',
            if (place != null && place.trim().isNotEmpty) '地点：$place',
          ].join('\n');
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AgentWorkbenchPage(
                initialPrompt:
                    '请结合我的课表，帮我分析选中的「$courseName」：下次什么时候上课？最近有什么相关考试或安排？',
                extraContext: contextText,
              ),
            ),
          );
        },
        onAdjust: () {
          Navigator.of(context).pop();
          showSessionEditSheet(context, course: course, session: session);
        },
        // 只有调课记录才能撤销——普通格子没有可撤的东西。
        onCancelAdjust: session.adjustedFrom == null
            ? null
            : () {
                Navigator.of(context).pop();
                state.removeAdjustment(session);
              },
      ),
    );
  }
}
