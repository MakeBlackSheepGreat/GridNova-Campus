/// 课表主页：整个应用的中心。
///
/// 版式取舍：
///   * 用 Stack 绝对定位而不是 Table，课程块可以自然跨节、跨半天；
///   * 左侧节次列固定，右侧按天横向滚动，手机上能一眼看到 3~4 天；
///   * 上午/下午/晚上之间留出分带间隙，视觉上把 10 节切成三段，
///     符合 SWUST「五讲次、每讲次两节」的实际节奏。
library;


import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../core/swust_time.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/captcha_dialog.dart';
import 'widgets/course_detail_sheet.dart';
import 'widgets/empty_state.dart';
import 'widgets/home_intent.dart';
import 'widgets/timetable_style_sheet.dart';
import 'widgets/week_header.dart';

class TimetablePage extends StatefulWidget {
  const TimetablePage({super.key, this.onSync});

  /// 顶栏的同步动作由 HomePage 提供。
  final VoidCallback? onSync;

  @override
  State<TimetablePage> createState() => _TimetablePageState();
}

class _TimetablePageState extends State<TimetablePage>
    with SingleTickerProviderStateMixin {
  /// 周切换用 PageView 承载：跟手、回弹、相邻页预览全部原生支持，
  /// 比手工做 Transform 位移可靠得多。
  late final PageController _pageController;

  /// 当前显示的周次。
  ///
  /// 用 ValueNotifier 而不是 setState：翻页落定时要更新标签，但如果
  /// 走 setState，会重建整个 build（含正在滑动的 PageView），
  /// 表现为「滑过一半时卡一下」。ValueNotifier 只通知订阅它的组件。
  late final ValueNotifier<int> _displayWeek;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _displayWeek = ValueNotifier<int>(1);
    // 首帧后跳到当前周，避免总是从第 1 周开始
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final w = context.read<AppState>().selectedWeek;
      _displayWeek.value = w;
      if (_pageController.hasClients && w > 1) {
        _pageController.jumpToPage(w - 1);
      }
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    _displayWeek.dispose();
    super.dispose();
  }

  /// 跳到指定周（点周次条、点箭头、回本周都走这里）。
  void _jumpTo(int week, AppState state) {
    final target = week.clamp(1, state.totalWeeks);
    if (target == _displayWeek.value) return;
    HapticFeedback.selectionClick();
    _displayWeek.value = target;
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        target - 1,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
    state.selectWeek(target);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final schedule = state.schedule;
    final semester = state.semester;
    final showWeekend = state.showWeekend;
    final days = showWeekend ? 7 : 5;

    if (!state.hasTimetable) {
      // 按当前所处的阶段给出不同的下一步，而不是永远只让人"去配置"。
      final authenticated = state.isAuthenticated;
      final hasEnabledSource = state.sources.any((s) => s.enabled);

      if (authenticated && hasEnabledSource) {
        // 区分「首次使用」和「切到历史学期但那个学期没数据」。
        // 后者不需要重新登录，同步也只会取当前学期。
        final hasOtherData = state.repository?.document.sessions.isNotEmpty ?? false;
        final historical = hasOtherData && state.semesters.length > 1;

        return EmptyState(
          icon: historical ? Icons.event_busy_outlined : Icons.cloud_download_outlined,
          title: historical ? '这个学期没有课表' : '还没有课表数据',
          message: historical
              ? '「${semester?.name ?? '该学期'}」没有抓取到课程。\n\n'
                  '同步只取当前学期，历史学期需要在那个学期同步过才有数据。'
              : '已通过统一身份认证。点下面的按钮抓取一次，'
                  '课表、成绩、考试会一起取回来。\n\n'
                  '数据保存在本机，之后打开应用不需要联网。',
          actionLabel: state.busy ? '正在同步…' : '立即同步',
          onAction: state.busy ? null : () => _syncNow(context, state),
          secondaryLabel: historical ? '换个学期看看' : '管理数据源',
          onSecondary: historical
              ? () {
                  final other = state.semesters.where((s) => s.id != semester?.id);
                  if (other.isNotEmpty) state.selectSemester(other.first.id);
                }
              : () => _goToSources(context),
        );
      }

      if (authenticated && !hasEnabledSource) {
        return EmptyState(
          icon: Icons.toggle_on_outlined,
          title: '还没有启用数据源',
          message: '已登录统一身份认证，但没有任何教务系统被打开。\n\n'
              '到「数据源」页把新教务系统（或老教务系统）的开关打开。',
          actionLabel: '去启用数据源',
          onAction: () => _goToSources(context),
        );
      }

      return EmptyState(
        icon: Icons.person_outline_rounded,
        title: '还没有登录',
        message: '学校所有教务系统共用同一套统一身份认证。\n\n'
            '用手机号验证一次，之后课表、成绩、考试都能一起同步。',
        actionLabel: '手机号登录',
        onAction: () => _goToSources(context),
      );
    }

    // ── 自适应布局 ────────────────────────────────────────────
    //
    // 目标是「一屏看完整周，不用滑动」。所以列宽和行高都不写死，
    // 按可用空间均分：
    //   列宽 = (屏宽 - 节次栏) / 天数
    //   行高 = (可用高度 - 分带间隙) / 节次数
    // 屏幕太窄时才给列宽下限并允许横向滚动。
    const gutterWidth = 34.0;
    const bandGap = 8.0;

    final screen = MediaQuery.sizeOf(context);

    // 宽度：优先均分。
    //
    // 关键约束：360 逻辑像素的屏幕分给 7 列，每列只有 45px，
    // 减去色条和内边距剩 38px，11px 中文一行只能放 3 个字，
    // 「模拟电子技术」必然被截断——这是物理限制，不是排版问题。
    //
    // 所以给列宽一个「最少能读」的下限（56px ≈ 一行 4.5 字），
    // 放不下时横向滚动。配合默认只显示工作日 5 天，
    // 360px 下每列能有 64px，课程名基本完整。
    // 严格均分，不设下限——目标是「7 天全在一屏」，不允许横向溢出。
    //
    // 代价是列窄：360px 屏 7 列各 45px，减 padding 后约 39px 可用，
    // 11px 中文一行只放 3.5 字。所以字号必须跟着列宽缩，
    // 由 _CourseBlock 里的 LayoutBuilder 按实际宽度计算。
    final availableWidth = screen.width - gutterWidth;
    final colWidth = availableWidth / days;
    final contentWidth = availableWidth;

    // 高度：把可用高度均分给所有节次
    //
    // 拿不到精确可用高度（外层还有 AppBar / 周次头 / 底栏），
    // 按屏幕高度减固定开销估算，留余量避免溢出。
    // 各项开销必须和真实布局对得上，否则底部会留白或溢出。
    //
    // 课表页**没有 AppBar**（顶栏已并入周次头），所以 appBarBudget = 0。
    const headerBudget = 70.0;    // 周次头：38 + 32
    const weekdayBudget = 34.0;   // 星期栏
    const bottomNavBudget = 96.0; // M3 NavigationBar 80 + 余量
    const appBarBudget = 0.0;     // 课表页无 AppBar
    const safeMargin = 28.0;      // 余量：不同机型底栏/状态栏高度有差异，留够才不会溢出
    final padding = MediaQuery.paddingOf(context);
    final usableHeight = screen.height - padding.top - padding.bottom -
        headerBudget - weekdayBudget - bottomNavBudget - appBarBudget - safeMargin;

    // 节次高度按可用高度均分。上限放到 160，确保高分屏也能铺满——
    // 之前卡在 80，12 节只占 578px，下面空一大片，
    // 不仅浪费空间，连 PageView 的手势区域都跟着缩水。
    final rawSlot = (usableHeight - bandGap * 2) / schedule.slotCount;
    final slotHeight = rawSlot.clamp(14.0, 160.0);
    final totalHeight = schedule.slotCount * slotHeight + bandGap * 2;
    return Column(
      children: [
        // 周次头与星期栏订阅 _displayWeek：翻页时只重建这两块，
        // 不波及下面的 PageView——这是消除「滑过一半卡一下」的关键。
        ValueListenableBuilder<int>(
          valueListenable: _displayWeek,
          builder: (context, week, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              WeekHeader(
                semester: semester,
                week: week,
                currentWeek: state.currentWeek,
                totalWeeks: state.totalWeeks,
                onWeekSelected: (w) => _jumpTo(w, state),
                onPrev: () => _jumpTo(week - 1, state),
                onNext: () => _jumpTo(week + 1, state),
                onToday: () => _jumpTo(state.currentWeek, state),
                semesters: state.semesters,
                onSemesterSelected: state.selectSemester,
                onOpenStyle: () => showTimetableStyleSheet(context),
                onSync: widget.onSync,
                syncing: state.syncProgress != null,
              ),
              SizedBox(
                height: 34,
                child: Padding(
                  padding: const EdgeInsets.only(left: gutterWidth),
                  child: _WeekdayBar(
                    week: week,
                    semester: semester,
                    days: days,
                    today: DateTime.now(),
                    gutterWidth: 0,
                    columnWidth: colWidth,
                  ),
                ),
              ),
            ],
          ),
        ),
        // 左右滑动切换周由 PageView 自己处理：跟手、回弹、相邻页预览
        // 都是原生行为。外层不能套 Scrollbar——它会进手势竞技场
        // 抢横向拖动，导致 PageView 完全翻不动。
        Expanded(
          child: Container(
            color: AppTheme.bg,
            // 外面再包一层 GestureDetector 兜底：课块里的 InkWell 会参与
            // 手势竞技场，某些情况下把横滑吃掉。这里用 translucent
            // 让空白区域的手势一定落到这里，直接驱动 PageController。
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragEnd: (d) {
                final v = d.primaryVelocity ?? 0;
                if (v.abs() < 200) return;
                final target = _pageController.page?.round() ?? 0;
                final next = v < 0 ? target + 1 : target - 1;
                if (next < 0 || next >= state.totalWeeks) return;
                HapticFeedback.selectionClick();
                _pageController.animateToPage(
                  next,
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                );
              },
              child: PageView.builder(
                controller: _pageController,
                // PageScrollPhysics 是 PageView 的标准物理效果，
                onPageChanged: (index) {
                  final target = index + 1;
                  if (target == _displayWeek.value) return;
                  HapticFeedback.selectionClick();
                  // 只更新本地 ValueNotifier 让标签跟着走，
                  // 不直接 notifyListeners —— 那会重建整个页面
                  //（含正在滑动的 PageView），表现为滑过一半卡一下。
                  _displayWeek.value = target;
                  // 全局状态延后同步，只用于下次冷启动的默认周
                  Future.microtask(() {
                    if (mounted && target != state.selectedWeek) {
                      state.selectWeek(target);
                    }
                  });
                },
                itemCount: state.totalWeeks,
                itemBuilder: (context, index) {
                  final week = index + 1;
                  // 不能套 SingleChildScrollView：它默认垂直方向，
                  // 会在手势竞技场里抢走横向拖动，导致 PageView 翻不动。
                  return _WeekPage(
                    key: ValueKey(week),
                    state: state,
                    schedule: schedule,
                    week: week,
                    days: days,
                    slotHeight: slotHeight,
                    bandGap: bandGap,
                    gutterWidth: gutterWidth,
                    contentWidth: contentWidth,
                    totalHeight: totalHeight,
                    slotCount: schedule.slotCount,
                    showWeekend: showWeekend,
                    todayColumn: _todayColumn(showWeekend),
                    buildBlocks: (w, sh) => _buildBlocks(
                      state: state,
                      schedule: schedule,
                      days: days,
                      slotHeight: sh,
                      bandGap: bandGap,
                      totalWidth: contentWidth,
                      week: w,
                    ),
                  );
                },
              ),
            ),
            ),
          ),
      ],
    );
  }

  void _goToSources(BuildContext context) {
    // 通过全局 HomePage 的导航切换；这里用一个简单回调约定。
    HomePageIntent.of(context)?.goToTab(3);
  }

  /// 就在课表页触发一次同步，省得用户再去右上角找图标。
  Future<void> _syncNow(BuildContext context, AppState state) async {
    final outcome = await state.sync(
      onCaptcha: (challenge) => showCaptchaDialog(context, challenge),
    );
    if (!context.mounted) return;
    final message = outcome?.summary ?? state.statusMessage;
    if (message != null && message.isNotEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  int? _todayColumn(bool showWeekend) {
    final now = DateTime.now();
    final wd = now.weekday; // 1..7
    if (!showWeekend && wd > 5) return null;
    return wd - 1;
  }

  List<Widget> _buildBlocks({
    required AppState state,
    required Schedule schedule,
    required int days,
    required double slotHeight,
    required double bandGap,
    required double totalWidth,
    required int week,
  }) {
    final blocks = <Widget>[];
    final colWidth = totalWidth / days;
    for (var day = 1; day <= days; day++) {
      // 按「课程名 + 节次」去重。
      //
      // 学校几套教务系统会各自返回同一门课（新教务和老教务都有课表），
      // 数据层用 sourceId 区分来源，所以同一条课会有多条记录。
      // 显示时必须合成一条，否则一个格子被切成三四条窄缝，课程名只能竖排。
      final seen = <String>{};
      final sessions = state.sessionsAtWeek(week, day).where((s) {
        final name = state.courseOf(s)?.name ?? s.courseId;
        return seen.add('$name|${s.startSlot}|${s.endSlot}');
      }).toList();
      // 同一格多门课时横向切分。
      final grouped = _groupBySlot(sessions);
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
        final top = _offsetOfSlot(first.startSlot, slotHeight, bandGap);
        final bottom = _offsetOfSlot(first.endSlot + 1, slotHeight, bandGap) - 3;
        final height = (bottom - top).clamp(24.0, double.infinity);
        final left = (day - 1) * colWidth + 3;
        final width = colWidth - 6;

        blocks.add(Positioned(
          left: left,
          top: top + 1.5,
          width: width,
          height: height,
          child: items.length > 1
              ? _StackedBlock(
                  items: items,
                  onTap: (i) => _openDetail(context, state, items[i].$1, items[i].$2),
                )
              : _CourseBlock(
                  session: first,
                  course: items.first.$1,
                  dense: height < 52,
                  nameFontSize: state.courseFontSize,
                  locationFontSize: state.locationFontSize,
                  showLocation: state.showLocation,
                  opacity: state.cardOpacity,
                  onTap: () => _openDetail(context, state, items.first.$1, first),
                ),
        ));
      }
    }

    // 考试块：叠加在课程之上。
    //
    // 考试只在特定某一天，不像课程按周重复。这里把「第 N 周、周几」
    // 匹配上的考试画成一个小卡片，位置落在它开考的那一节。
    blocks.addAll(_buildExamBlocks(
      state: state,
      schedule: schedule,
      week: week,
      days: days,
      slotHeight: slotHeight,
      bandGap: bandGap,
      colWidth: colWidth,
    ));

    return blocks;
  }

  /// 把当周的考试画成课表格子里的卡片。
  List<Widget> _buildExamBlocks({
    required AppState state,
    required Schedule schedule,
    required int week,
    required int days,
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
      if (day < 1 || day > days) continue;

      final slot = _slotAtTime(schedule, start);
      if (slot == null) continue;

      final top = _offsetOfSlot(slot, slotHeight, bandGap);
      out.add(Positioned(
        left: (day - 1) * colWidth + 1,
        top: top + 1,
        width: colWidth - 2,
        height: slotHeight - 2,
        child: _ExamBlock(exam: e),
      ));
    }
    return out;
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

  void _openDetail(BuildContext context, AppState state, Course course, CourseSession session) {
    HapticFeedback.selectionClick();
    final week = state.selectedWeek;
    // 找出同一门课的其他时段，方便学生看清"这门课这周还有哪几节"。
    final siblings = state.sessionsAt(session.weekday)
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
        session: session,
        schedule: state.schedule,
        week: week,
        semester: state.semester,
        otherSessions: [...siblings, ...sameCourseOtherDays],
        onShowOtherWeek: (w) {
          Navigator.of(context).pop();
          state.selectWeek(w);
        },
      ),
    );
  }

  /// 把同一节次的多个时段分组，用于横向切分显示。
  List<_SlotGroup> _groupBySlot(List<CourseSession> sessions) {
    final map = <String, List<CourseSession>>{};
    for (final s in sessions) {
      final key = '${s.startSlot}-${s.endSlot}';
      map.putIfAbsent(key, () => []).add(s);
    }
    final groups = <_SlotGroup>[];
    for (final entry in map.entries) {
      final list = entry.value..sort((a, b) => a.startSlot.compareTo(b.startSlot));
      groups.add(_SlotGroup(list));
    }
    groups.sort((a, b) => a.startSlot.compareTo(b.startSlot));
    return groups;
  }

  /// 第 slot 节的顶部偏移（slot 从 1 开始；slot = slotCount+1 表示底部）。
  static double _offsetOfSlot(int slot, double slotHeight, double bandGap) {
    var y = 0.0;
    for (var s = 1; s < slot; s++) {
      y += slotHeight;
      // 第 4 节（上午）和第 8 节（下午）之后插入分带间隙。
      if (s == 4 || s == 8) y += bandGap;
    }
    return y;
  }
}

class _SlotGroup {
  _SlotGroup(this.sessions);
  final List<CourseSession> sessions;
  int get startSlot => sessions.first.startSlot;
}

// ─────────────────────────────────────────────────────────────

/// 单周的课表网格。
///
/// 抽成独立组件是为了让 PageView 能同时渲染相邻两周——
/// 只有左右两侧都画出真实课表，拖动时才不会露出空白。
class _WeekPage extends StatelessWidget {
  const _WeekPage({
    super.key,
    required this.state,
    required this.schedule,
    required this.week,
    required this.days,
    required this.slotHeight,
    required this.bandGap,
    required this.gutterWidth,
    required this.contentWidth,
    required this.totalHeight,
    required this.slotCount,
    required this.showWeekend,
    required this.buildBlocks,
    required this.todayColumn,
  });

  final AppState state;
  final Schedule schedule;
  final int week;
  final int days;
  final double slotHeight;
  final double bandGap;
  final double gutterWidth;
  final double contentWidth;
  final double totalHeight;

  /// 节次总数。用于在 LayoutBuilder 里按真实可用高度重算每节高度。
  final int slotCount;
  final bool showWeekend;
  final List<Widget> Function(int week, double slotHeight) buildBlocks;
  final int? todayColumn;

  @override
  Widget build(BuildContext context) {
    // 用真实可用高度重算每节高度。
    //
    // 上层给的 slotHeight 是按「屏幕高度 - 估算的固定开销」算出来的，
    // 但底栏高度因机型而异（有的带手势条、有的是三键导航），
    // 估小了第 6 讲就会被底栏截断。这里直接量 Expanded 实际剩多少。
    return LayoutBuilder(
      builder: (context, box) {
        final available = box.maxHeight - 2; // 留 2px 余量避免浮点溢出
        final fitted = ((available - bandGap * 2) / slotCount)
            .clamp(14.0, 200.0);
        final h = fitted.clamp(0.0, slotHeight);
        final total = slotCount * h + bandGap * 2;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: gutterWidth,
              height: total,
              child: _SlotGutter(
                schedule: schedule,
                slotHeight: h,
                bandGap: bandGap,
              ),
            ),
            Expanded(
              child: SizedBox(
                height: total,
                child: SizedBox(
                    width: contentWidth,
                    height: total,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: _GridBackground(
                            dayCount: days,
                            slotCount: schedule.slotCount,
                            slotHeight: h,
                            bandGap: bandGap,
                            todayColumn: todayColumn,
                            week: week,
                            currentWeek: state.currentWeek,
                          ),
                        ),
                        ...buildBlocks(week, h),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
      },
    );
  }
}
class _WeekdayBar extends StatelessWidget {
  const _WeekdayBar({
    required this.week,
    required this.semester,
    required this.days,
    required this.today,
    required this.gutterWidth,
    this.columnWidth,
  });

  final int week;
  final Semester? semester;
  final int days;
  final DateTime today;
  final double gutterWidth;

  /// 指定列宽时按固定宽度排列，否则用 Expanded 均分。
  final double? columnWidth;

  static const _names = ['一', '二', '三', '四', '五', '六', '日'];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.zero,
      child: Row(
        children: [
          SizedBox(width: gutterWidth),
          for (var i = 0; i < days; i++)
            if (columnWidth == null)
              Expanded(
                child: _DayCell(
                  label: _names[i],
                  date: semester?.dateOf(week, i + 1),
                  today: today,
                ),
              )
            else
              SizedBox(
                width: columnWidth,
                child: _DayCell(
                  label: _names[i],
                  date: semester?.dateOf(week, i + 1),
                  today: today,
                ),
              ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.label, this.date, required this.today});

  final String label;
  final DateTime? date;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final isToday = date != null &&
        date!.year == today.year &&
        date!.month == today.month &&
        date!.day == today.day;

    // 紧凑排列：星期与日期各一行，行高压到刚好不溢出（容器高 42）。
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          style: AppTheme.caption.copyWith(
            color: isToday ? AppTheme.accent : AppTheme.textTertiary,
            fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
            fontSize: 10,
            height: 1.05,
          ),
        ),
        Text(
          date == null ? '--' : '${date!.month}/${date!.day}',
          maxLines: 1,
          style: TextStyle(
            fontSize: 9.5,
            height: 1.1,
            fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
            color: isToday ? AppTheme.accent : AppTheme.textSecondary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _SlotGutter extends StatelessWidget {
  const _SlotGutter({
    required this.schedule,
    required this.slotHeight,
    required this.bandGap,
  });

  final Schedule schedule;
  final double slotHeight;
  final double bandGap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 1; i <= schedule.slotCount; i++) ...[
          SizedBox(
            height: slotHeight,
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // 三行：节次号 / 开始 / 结束。
                  // 之前只写了开始时间，用户看不出这节课上到几点。
                  Text(
                    '$i',
                    style: TextStyle(
                      fontSize: 10,
                      height: 1.05,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textSecondary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    schedule.slotAt(i).start,
                    style: TextStyle(
                      fontSize: 7.5,
                      height: 1.1,
                      color: AppTheme.textTertiary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    schedule.slotAt(i).end,
                    style: TextStyle(
                      fontSize: 7.5,
                      height: 1.1,
                      color: AppTheme.textTertiary.withValues(alpha: 0.75),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (i == 4 || i == 8) SizedBox(height: bandGap),
        ],
      ],
    );
  }
}

class _GridBackground extends StatelessWidget {
  const _GridBackground({
    required this.dayCount,
    required this.slotCount,
    required this.slotHeight,
    required this.bandGap,
    required this.todayColumn,
    required this.week,
    required this.currentWeek,
  });

  final int dayCount;
  final int slotCount;
  final double slotHeight;
  final double bandGap;
  final int? todayColumn;
  final int week;
  final int currentWeek;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final colWidth = constraints.maxWidth / dayCount;
        return Stack(
          children: [
            // 今天所在列的高亮。
            if (todayColumn != null && week == currentWeek)
              Positioned(
                left: todayColumn! * colWidth,
                top: 0,
                bottom: 0,
                width: colWidth,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppTheme.accent.withValues(alpha: 0.045),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            // 横向分隔线：每一节的底边一条虚线。
            //
            // 之前的写法有两个问题：
            //   1. 循环到 slotCount 时算的是 slotCount+1 的偏移，
            //      多出一行，最后一条线画到格子外面去了
            //   2. 分带处（第 4、8 节后）alpha 设成 0，那里完全不画线，
            //      于是分带上下两块之间是空的——就是「格子没分好」
            for (var i = 1; i <= slotCount; i++)
              Positioned(
                left: 0,
                right: 0,
                top: _TimetablePageState._offsetOfSlot(i, slotHeight, bandGap) +
                    slotHeight -
                    0.5,
                child: _DashLine(
                  color: AppTheme.outline.withValues(
                    alpha: (i == 4 || i == 8) ? 0.55 : 0.32,
                  ),
                ),
              ),
            // 纵向分隔线也用虚线，和参考图一致。
            for (var d = 1; d < dayCount; d++)
              Positioned(
                left: d * colWidth - 0.5,
                top: 0,
                bottom: 0,
                width: 1,
                child: _VDashLine(
                  color: AppTheme.outline.withValues(alpha: 0.28),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// 课表里的考试卡片。
///
/// 与课程块区分：考试用橙色系 + 「考试」角标，
/// 一眼能看出这天有考试，不是普通课程。
class _ExamBlock extends StatelessWidget {
  const _ExamBlock({required this.exam});

  final ExamRecord exam;

  @override
  Widget build(BuildContext context) {
    final warn = AppTheme.warning;
    final bg = AppTheme.isDark
        ? Color.alphaBlend(warn.withValues(alpha: 0.16), const Color(0xFF14161C))
        : Color.alphaBlend(warn.withValues(alpha: 0.10), Colors.white);

    return ClipRRect(
      borderRadius: BorderRadius.circular(7),
      child: Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: warn.withValues(alpha: 0.65), width: 1.3),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, c) {
          final narrow = c.maxWidth < 62;
          // 高度决定能放几行：格子矮时只留角标 + 一行课名。
          final roomy = c.maxHeight > 48;
          return Padding(
            padding: const EdgeInsets.fromLTRB(3, 2, 2, 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // 「考试」角标
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                  decoration: BoxDecoration(
                    color: warn.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: const Text(
                    '考试',
                    style: TextStyle(
                      fontSize: 7.5,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  exam.courseName,
                  maxLines: c.maxHeight > 46 ? 3 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: narrow ? 8 : 8.5,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: warn,
                  ),
                ),
                if (roomy && exam.location != null) ...[
                  const SizedBox(height: 1),
                  Text(
                    '@${exam.location!}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 7.5,
                      height: 1.15,
                      color: warn.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
      ),
    );
  }
}
/// 横向虚线（1px 高，按 3px 实 3px 空循环）。
class _DashLine extends StatelessWidget {
  const _DashLine({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        const dash = 3.0;
        const gap = 3.0;
        final count = (c.maxWidth / (dash + gap)).floor();
        return Row(
          children: [
            for (var i = 0; i < count; i++) ...[
              Container(width: dash, height: 1, color: color),
              if (i < count - 1) const SizedBox(width: gap),
            ],
          ],
        );
      },
    );
  }
}

/// 纵向虚线（1px 宽）。
class _VDashLine extends StatelessWidget {
  const _VDashLine({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    // 用 CustomPaint 而不是拼 Column：
    // Column 在 Positioned(width: 1) 里高度受限，虚线会被裁掉大半。
    return CustomPaint(
      painter: _VDashPainter(color),
      size: Size.infinite,
    );
  }
}

class _VDashPainter extends CustomPainter {
  _VDashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const dash = 3.0;
    const gap = 3.0;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    var y = 0.0;
    while (y < size.height) {
      canvas.drawLine(
        Offset(0.5, y),
        Offset(0.5, (y + dash).clamp(0, size.height)),
        paint,
      );
      y += dash + gap;
    }
  }

  @override
  bool shouldRepaint(_VDashPainter old) => old.color != color;
}
/// 同一时间格出现多门课时使用的堆叠卡片。
///
/// 参考成熟课程表 App：占满整格，内部纵向排列每一门课，
/// 右上角打红色「重课」角标。横向切分会把课程名挤成一列单字，
/// 纵向堆叠则每一门都能读到名字。
class _StackedBlock extends StatelessWidget {
  const _StackedBlock({required this.items, required this.onTap});

  final List<(Course, CourseSession)> items;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppTheme.warning.withValues(alpha: 0.45)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶部「重课」条：和参考图一样，用醒目的红色标出冲突。
          Container(
            height: 15,
            color: AppTheme.danger.withValues(alpha: 0.85),
            alignment: Alignment.center,
            child: const Text(
              '重课',
              style: TextStyle(
                fontSize: 9,
                height: 1,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                letterSpacing: 0.5,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => onTap(i),
                      behavior: HitTestBehavior.opaque,
                      child: _MiniBlock(
                        course: items[i].$1,
                        session: items[i].$2,
                        showDivider: i > 0,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 堆叠卡片里的一门课（紧凑版）。
class _MiniBlock extends StatelessWidget {
  const _MiniBlock({
    required this.course,
    required this.session,
    required this.showDivider,
  });

  final Course course;
  final CourseSession session;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final colors = CourseColors(colorForSeed(course.colorSeed));
    return Container(
      decoration: BoxDecoration(
        border: showDivider
            ? Border(top: BorderSide(color: AppTheme.outline, width: 0.6))
            : null,
      ),
      padding: const EdgeInsets.fromLTRB(5, 3, 3, 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            course.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9.5,
              height: 1.2,
              fontWeight: FontWeight.w600,
              color: colors.text,
            ),
          ),
          if (session.location != null && session.location!.isNotEmpty)
            Text(
              '@${session.location!}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 8,
                height: 1.2,
                color: colors.text.withValues(alpha: 0.75),
              ),
            ),
        ],
      ),
    );
  }
}
class _CourseBlock extends StatelessWidget {
  const _CourseBlock({
    required this.session,
    required this.course,
    required this.dense,
    required this.onTap,
    this.nameFontSize = 11,
    this.locationFontSize = 9.5,
    this.showLocation = true,
    this.opacity = 1.0,
  });

  final CourseSession session;
  final Course course;
  final bool dense;
  final VoidCallback onTap;
  final double nameFontSize;
  final double locationFontSize;
  final bool showLocation;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final base = colorForSeed(course.colorSeed);
    final colors = CourseColors(base);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Ink(
          decoration: BoxDecoration(
            color: opacity >= 1.0 ? colors.soft : colors.soft.withValues(alpha: opacity),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: colors.border, width: 1.3),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Stack(
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    // ── 自适应 ────────────────────────────────
                    //
                    // ── 显示优先级：地点 > 课程名 ──────────────────
                    //
                    // 地点决定「去哪上课」，缺了没法上；课程名能猜，地点不能猜。
                    //   1. 地点独占一行，字号按宽度反推，保证整条放得下
                    //   2. 剩下的高度全给课程名
                    //   3. 实验项目（topic）不在格子里显示，只在详情弹窗给
                    final usable = constraints.maxWidth - (dense ? 8 : 9);

                    final hasLoc = showLocation &&
                        session.location != null &&
                        session.location!.isNotEmpty;
                    final locText = hasLoc ? '@${session.location!}' : '';

                    // 按字符宽度反推字号：中文≈1em，数字/符号≈0.55em
                    double fitFontSize(String text, double maxSize, double minSize) {
                      if (text.isEmpty) return maxSize;
                      var units = 0.0;
                      for (final ch in text.runes) {
                        units += ch < 128 ? 0.55 : 1.0;
                      }
                      if (units <= 0) return maxSize;
                      return (usable / units).clamp(minSize, maxSize);
                    }

                    final locSize = hasLoc
                        ? fitFontSize(locText, locationFontSize, 8.5)
                        : locationFontSize;
                    final fitChars = usable / nameFontSize;
                    final nameScale =
                        fitChars >= 3.5 ? 1.0 : (fitChars / 3.5).clamp(0.6, 1.0);
                    final nameSize = nameFontSize * nameScale;

                    // 行数上限 4：课程名占满后必须给地点留位置，
                    // 否则地点被挤出格子，界面出现 OVERFLOWED 提示条。
                    final rowH = nameSize * 1.25;
                    final reserved = hasLoc ? locSize * 1.35 + 4 : 0;
                    final nameRows = ((constraints.maxHeight - 8 - reserved) / rowH)
                        .floor()
                        .clamp(1, 4);

                    return ClipRect(
                      child: Padding(
                      padding: EdgeInsets.fromLTRB(dense ? 3 : 4, 3, 2, 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            course.name,
                            maxLines: nameRows,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: nameSize,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                              color: colors.text,
                            ),
                          ),
                          if (hasLoc) ...[
                            const SizedBox(height: 3),
                            Text(
                              locText,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: locSize,
                                height: 1.3,
                                color: colors.text.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                        ],
                      ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
