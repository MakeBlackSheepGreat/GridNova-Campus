/// 课表主页：整个应用的中心。
///
/// 版式取舍：
///   * 用 Stack 绝对定位而不是 Table，课程块可以自然跨节、跨半天；
///   * 左侧节次列固定，右侧按天横向滚动，手机上能一眼看到 3~4 天；
///   * 上午/下午/晚上之间留出分带间隙，视觉上把 10 节切成三段，
///     默认按常见的 12 节、每节 45 分钟网格排布，可在设置中调整。
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/course_location.dart';
import '../data/models.dart';
import '../data/repository.dart';

import '../core/campus_time.dart';
import 'state/app_state.dart';
import 'agent_workbench_page.dart';
import 'breakpoints.dart';
import 'immersive.dart';
import 'theme.dart';
import 'timetable_view_models.dart';

import 'widgets/course_detail_sheet.dart';
import 'widgets/custom_course_sheet.dart';
import 'widgets/glass.dart';
import 'widgets/exam_detail_sheet.dart';
import 'widgets/empty_state.dart';
import 'widgets/event_editor.dart';
import 'widgets/timetable_transfer.dart';
import 'widgets/timetable_settings_page.dart';
import 'timetable_cards.dart';
import 'timetable_grid.dart';
import 'timetable_clock.dart';
import 'widgets/week_header.dart';
import 'session_edit_sheet.dart';

part 'timetable/week_page.dart';
part 'timetable/timetable_widgets.dart';

String timeUntilClass(DateTime start, DateTime now) {
  final minutes = (start.difference(now).inMilliseconds / 60000).ceil();
  if (minutes <= 0) return '已开始';
  final days = minutes ~/ 1440, hours = minutes ~/ 60 % 24, rest = minutes % 60;
  return '距上课还有 ${[if (days > 0) '$days 天', if (hours > 0) '$hours 小时', if (rest > 0) '$rest 分钟'].join(' ')}';
}

/// 课表右侧留白。
///
/// 周日那一列之前紧贴屏幕边缘，看起来挤。留 2px 让整块课表「透口气」，
/// 同时保证格子不会因为浮点误差被裁掉最后一条边。
const double kTimetableRightInset = 2.0;

class TimetablePage extends StatefulWidget {
  const TimetablePage({super.key});

  /// 顶栏的同步动作由 HomePage 提供。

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

  /// PageView 的实时横向位移（像素，相对当前页）。
  ///
  /// 时间栏在每一页内部，会跟着 PageView 一起滑。
  /// 用这个值反向平移即可把它固定在左边，
  /// 不需要改动 Row/Expanded 的嵌套（那样容易把布局搞乱）。
  final ValueNotifier<double> _pageShift = ValueNotifier<double>(0);
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
    _pageController = PageController();
    _displayWeek = ValueNotifier<int>(1);
    // 时间栏反向补偿用：记录 PageView 的连续位移。
    _pageController.addListener(_onPageScroll);

    // 首帧后跳到当前周，避免总是从第 1 周开始。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncToSelectedWeek(animate: false);
    });
  }

  /// 把 PageView 和 _displayWeek 对齐到 AppState.selectedWeek。
  ///
  /// 为什么需要这个方法：initState 时数据往往还没加载完
  ///（保险库刚打开、或正在同步），selectedWeek 还是初始值 1。
  /// 等同步完成、selectedWeek 变成真实周次（比如 14）时，
  /// PageController 不会自己跟过去——表现就是
  /// 「周次标签显示第 14 周，课表却停在第 1 周，滑一下才正常」。
  ///
  /// 所以除了首帧调一次，还要在 selectedWeek 变化时再调。
  void _syncToSelectedWeek({bool animate = false}) {
    if (!mounted || !_pageController.hasClients) return;
    final target = context.read<AppState>().selectedWeek;
    if (target <= 0) return;

    if (_displayWeek.value != target) {
      _displayWeek.value = target;
    }
    final current = _pageController.page?.round();
    if (current == target - 1) return;

    if (animate) {
      _pageController.animateToPage(
        target - 1,
        duration: scaleDuration(const Duration(milliseconds: 260)),
        curve: Curves.easeOutCubic,
      );
    } else {
      _pageController.jumpToPage(target - 1);
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    // 先摘监听器再 dispose controller，避免回调里用到已释放的 notifier
    _pageController.removeListener(_onPageScroll);
    _pageController.dispose();
    _displayWeek.dispose();
    _pageShift.dispose();
    super.dispose();
  }

  /// PageView 滚动回调：只更新时间栏的反向补偿位移。
  ///
  /// 抽成具名方法是为了能在 dispose 里 removeListener。
  /// 匿名闭包摘不掉，会在页面销毁后继续被调用。
  void _onPageScroll() {
    final page = _pageController.page;
    if (page == null) return;
    if (!mounted) return;
    final base = (_displayWeek.value - 1).toDouble();
    final w = MediaQuery.maybeOf(context)?.size.width ?? 0;
    final next = (page - base) * w;
    // 位移没变就不通知，减少时间栏无谓重建
    if ((_pageShift.value - next).abs() < 0.5) return;
    _pageShift.value = next;
  }

  /// 「回本周」。
  ///
  /// 和箭头 / 周次条不同，这个可能跨学期：在历史学期里点它，
  /// 要先切回今天所在的学期。切完后 PageView 由 build 里的
  /// needsSync 对齐，这里不用自己跳。
  Future<void> _goToToday(AppState state) async {
    final before = state.semester?.id;
    await state.goToCurrentWeek();
    if (!mounted) return;
    if (state.semester?.id != before) {
      // 学期变了，PageView 会重建，交给 _syncToSelectedWeek
      return;
    }
    _jumpTo(state.selectedWeek, state);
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

  /// 上一次见到的 selectedWeek / 学期，用来判断是否需要同步 PageView。
  int _lastSyncedWeek = 0;
  String? _lastSyncedSemesterId;

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    context.select(
      (AppState s) => (
        s.repository,
        s.settings,
        s.semester,
        s.selectedWeek,
        s.selectedTimetableDay,
        s.immersive,
      ),
    );
    // 同一仓库内也会增删课程或调课，选择列表快照以捕获原地更新。
    context.select((AppState s) => s.semesters.toList(growable: false));
    context.select((AppState s) => s.courses.toList(growable: false));
    context.select((AppState s) => s.sessions.toList(growable: false));
    context.select(
      (AppState s) => s.repository?.document.exams.toList(growable: false),
    );
    context.select((AppState s) => s.calendarEvents.toList(growable: false));
    final schedule = state.schedule;
    final semester = state.semester;
    final showWeekend = state.showWeekendInGrid;
    final viewMode = state.timetableViewMode;
    final firstWeekday = viewMode == 'day' ? state.selectedTimetableDay : 1;
    final visibleWeekdays = switch (viewMode) {
      'day' => [firstWeekday],
      'compactWeek' => [1, 2, 3, 4, 5, 6, 7],
      _ => List.generate(showWeekend ? 7 : 5, (index) => index + 1),
    };
    final days = visibleWeekdays.length;

    // 三种情况都需要把 PageView 对齐到当前周：
    //   1. selectedWeek 变了（用户点周次条、或同步后重新推算）
    //   2. 课表刚出现（首次同步完成，之前是空态）
    //   3. 学期切换了（周次体系整个变了）
    //
    // 之前只处理了首帧一次，所以「同步完成后课表停在第 1 周、
    // 周次标签却显示第 14 周」——必须手动滑一下才对。
    //
    // 用 postFrameCallback 是因为 build 期间不能改 controller 位置。
    final needsSync =
        state.hasTimetable &&
        (state.selectedWeek != _lastSyncedWeek ||
            semester?.id != _lastSyncedSemesterId);
    if (needsSync) {
      _lastSyncedWeek = state.selectedWeek;
      _lastSyncedSemesterId = semester?.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncToSelectedWeek();
      });
    }

    if (!state.hasTimetable) {
      // 默认纯核心：空课表只引导手工添加课程；校本同步入口由第三方插件提供。
      return EmptyState(
        icon: Icons.edit_calendar_outlined,
        title: '自定义课表',
        message:
            '还没有课程。\n\n'
            '添加自己的课程和上课时间，课表会立刻显示在这里。',
        actionLabel: '添加自定义课程',
        onAction: () async {
          final ok = await showCustomCourseSheet(context);
          if (ok == true && context.mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('已添加自定义课程')));
          }
        },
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

    // 分带**不用物理间隙**。
    //
    // 之前是 8px，副作用：第 3-4、4-5、7-8 节这类跨带课程，
    // 高度 = 2×slotHeight + 8；而同带课程（1-2、5-6）是 2×slotHeight。
    // 于是同一屏里 3-4 节的格子比 5-6 节高 8px——用户看到的就是
    // 「5、6 讲课的格子小于上下课程的格子」。
    //
    // 而且 8px 间隙会把可用高度再切掉 16px，12 节全显示时每节只剩
    // 60px 左右，8px 占比超过 13%，差异非常显眼。
    //
    // 现在所有节次严格等分，分带靠 GridBackground 里那条**加深的虚线**
    // 表达（第 4、8 节后透明度 0.55，其余 0.38），视觉上依然能看出
    // 上午/下午/晚上的分界，但格子高度完全一致。
    const bandGap = 0.0;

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
    // 由 CourseBlock 里的 LayoutBuilder 按实际宽度计算。
    // 宽度和高度都不在这里估。
    //
    // 原来这里按 `screen.width - gutterWidth` 算列宽、按
    // `screen.height - 各项开销` 算节高，然后把结果往下传。但在
    // _WeekPage 里又用 LayoutBuilder 实测的 box.maxWidth / box.maxHeight
    // 重算了一遍——两套数不一样：
    //
    //   宽度：估算 (360-34)/7 = 46.57，实测 (360-34-2)/7 = 46.29
    //   高度：估算把底栏之外的开销都扣了，实测只扣底栏
    //
    // 星期栏用估算值、网格用实测值，两边的列边界就差了 2px，
    // 7 列累积下来日期和列线对不齐。
    //
    // 现在只保留一份：全部由 _WeekPage 的 LayoutBuilder 决定。
    return Column(
      children: [
        // 周次头与星期栏订阅 _displayWeek：翻页时只重建这两块，
        // 不波及下面的 PageView——这是消除「滑过一半卡一下」的关键。
        ValueListenableBuilder<int>(
          valueListenable: _displayWeek,
          builder: (context, week, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 沉浸模式下顶栏向上滑出。
              //
              // **不用 AnimatedSize 收高度**——那样课表会跟着重排，
              // 每节高度变化，格子里的文字跟着重新折行，视觉上是
              // 「整屏缩放」，很跳。
              //
              // 改成 ClipRect + AnimatedSlide：顶栏滑到上方裁剪掉，
              // 但它占的高度还在，课表网格的可用空间一秒都没变。
              // 用户要的就是「只把顶栏收起来，课表别动」。
              ClipRect(
                child: AnimatedSlide(
                  duration: scaleDuration(const Duration(milliseconds: 200)),
                  curve: Curves.easeOutCubic,
                  offset: state.immersive
                      ? const Offset(0, -1.05)
                      : Offset.zero,
                  child: WeekHeader(
                    semester: semester,
                    week: week,
                    currentWeek: state.realWeekInActiveSemester ?? 0,
                    totalWeeks: state.totalWeeks,
                    onWeekSelected: (w) => _jumpTo(w, state),
                    onPrev: () => _jumpTo(week - 1, state),
                    onNext: () => _jumpTo(week + 1, state),
                    onToday: state.canReturnToToday(week)
                        ? () => _goToToday(state)
                        : null,
                    semesters: state.semesters,
                    onSemesterSelected: state.selectSemester,
                    onOpenStyle: () => showTimetableSettingsPage(context),
                    onNextClass: () => _showNextClass(state),
                    onCreateEvent: () => showEventEditor(
                      context,
                      date: semester?.dateOf(week, 1) ?? DateTime.now(),
                    ),
                    onTransfer: () => showTimetableTransfer(context),
                  ),
                ),
              ),
              SizedBox(
                height: 34,
                child: Row(
                  children: [
                    // 与下方节次时间栏对齐。
                    SizedBox(width: gutterWidth),
                    Expanded(
                      child: WeekdayBar(
                        showDate: state.showDateInWeekRow,
                        week: week,
                        semester: semester,
                        days: days,
                        startWeekday: firstWeekday,
                        today: DateTime.now(),
                        gutterWidth: 0,
                        // 不传固定列宽，让 7 个 Expanded 均分。
                        //
                        // 传进来的 colWidth 是用 `screen.width - gutterWidth` 估的，
                        // 而下面网格用的是 `box.maxWidth - gutterWidth - inset`
                        // 实测值，两者差 2px。7 列累积下来，星期栏的日期
                        // 会和下面的列线错开——看起来就是「上下格子对不上」。
                        // 均分后两边都由同一个 Expanded 决定宽度，必然一致。
                        columnWidth: null,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // 左右滑动切换周由 PageView 自己处理：跟手、回弹、相邻页预览
        // 都是原生行为。外层不能套 Scrollbar——它会进手势竞技场
        // 抢横向拖动，导致 PageView 完全翻不动。
        Expanded(
          // 课表区域**关闭全局字号缩放**。
          //
          // 每一节的高度是「屏幕可用高度 ÷ 节数」硬算出来的，
          // 课程格子、左侧时间轴、跨节块全按这个高度排。字号一旦
          // 跟着「全局字号」放大，就会撑破格子：320dp 屏 + 130% 字号
          // 实测每一节都溢出 7.9px，左侧时间轴和每个课程格子里全是
          // 红色的 OVERFLOWED BY 警告，整屏没法看。
          //
          // 想调大课表里的字，用「课表样式 → 课程名字号 / 地点字号」
          // 那套独立设置——它是按格子宽高反推的，不会撑破；全局字号
          // 对课表只会破坏布局。
          child: MediaQuery.withNoTextScaling(
            child: Container(
              // 玻璃模式下必须透明，否则整片课表区被一层实色盖住——
              // 底栏玻璃下方就没有任何「可透的东西」，看起来是块白板。
              //
              // 这是玻璃效果看起来「怪」的结构性原因：AmbientBackground
              // 的光斑确实画了（顶部能看到蓝色），但课表区这一层把它
              // 全遮了，于是底栏透出来的永远是纯背景色。
              color: state.glassEffect ? Colors.transparent : AppTheme.bg,
              // 外面再包一层 GestureDetector 兜底：课块里的 InkWell 会参与
              // 手势竞技场，某些情况下把横滑吃掉。这里用 translucent
              // 让空白区域的手势一定落到这里，直接驱动 PageController。
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                // 点空白处进出沉浸。课块自己的 InkWell 会先吃掉点击，
                // 所以这里只会在真正没课的地方触发。
                onTap: () {
                  if (!state.immersiveOnTap) return;
                  state.toggleImmersive();
                  applyImmersiveSystemUi(state.immersive);
                },
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  // 阈值由「交互 → 横滑切换阈值」控制
                  if (v.abs() < state.swipeThreshold) return;
                  final target = _pageController.page?.round() ?? 0;
                  final next = v < 0 ? target + 1 : target - 1;
                  if (next < 0 || next >= state.totalWeeks) return;
                  HapticFeedback.selectionClick();
                  _pageController.animateToPage(
                    next,
                    // 时长按「动画速度」设置缩放
                    duration: scaleDuration(const Duration(milliseconds: 260)),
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
                      bandGap: bandGap,
                      gutterWidth: gutterWidth,
                      shift: _pageShift,

                      slotCount: schedule.slotCount,
                      showTimeInGutter: state.showTimeInGutter,
                      bgPath: state.backgroundImagePath,
                      bgOpacity: state.backgroundImageOpacity,
                      bgBlur: state.backgroundImageBlur,
                      showWeekend: showWeekend,
                      todayColumn: _todayColumn(visibleWeekdays),
                      buildBlocks: (w, sh, wd) => _buildBlocks(
                        state: state,
                        schedule: schedule,
                        days: days,
                        weekdays: visibleWeekdays,
                        slotHeight: sh,
                        bandGap: bandGap,
                        totalWidth: wd,
                        week: w,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 查看下一次上课安排，确认后才跳转到对应周。
  Future<void> _showNextClass(AppState state) async {
    final now = DateTime.now();
    final next = state.nextClasses(now: now);
    final today = state.remainingClassesToday(now);
    final later = today.where(
      (item) => next.isEmpty || item.startsAt.isAfter(next.first.startsAt),
    );
    final repo = state.repository;
    if (repo == null) return;
    final showWeek = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          children: [
            Text('下一节课', style: AppTheme.titleLarge),
            if (next.isNotEmpty)
              Text(
                timeUntilClass(next.first.startsAt, now),
                style: AppTheme.body.copyWith(color: AppTheme.accent),
              ),
            const SizedBox(height: 12),
            if (next.isEmpty) const Text('已保存的课表中，暂时没有尚未开始的课程。'),
            if (next.length > 1)
              Text(
                '有 ${next.length} 门课同时开始，请核对安排。',
                style: TextStyle(color: AppTheme.warning),
              ),
            for (final item in next) ...[
              Text(item.course.name, style: AppTheme.title),
              const SizedBox(height: 6),
              Text(
                '${item.startsAt.year} 年 ${item.startsAt.month} 月 ${item.startsAt.day} 日  周${'一二三四五六日'[item.startsAt.weekday - 1]}  ·  第 ${item.week} 周',
              ),
              Text(
                '${repo.schedule.rangeOf(item.session.startSlot, item.session.endSlot)}  ·  ${item.session.displayLocation ?? '教室待定'}',
              ),
              if ((item.session.teacher ?? item.course.teacher)
                  case final teacher?)
                Text(teacher),
              if (item.session.topic case final topic?) Text(topic),
              if (item.session.adjustedFrom != null) const Text('已按本地调课调整'),
              const SizedBox(height: 16),
            ],
            Text(
              today.isEmpty ? '今天没有待上课程' : '今天还剩 ${today.length} 门课',
              style: AppTheme.title,
            ),
            for (final item in later)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${repo.schedule.slotAt(item.session.startSlot).start}  ${item.course.name} · ${item.session.displayLocation ?? '教室待定'}',
                ),
              ),
            const SizedBox(height: 12),
            if (next.isNotEmpty)
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text('查看第 ${next.first.week} 周课表'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || showWeek != true || !identical(repo, state.repository)) {
      return;
    }
    final target = next.first;
    if (state.semester?.id != target.semester.id) {
      await state.selectSemester(target.semester.id);
    }
    if (mounted && identical(repo, state.repository)) {
      state.selectWeek(target.week);
    }
  }

  int? _todayColumn(List<int> visibleWeekdays) {
    final now = DateTime.now();
    final index = visibleWeekdays.indexOf(now.weekday);
    return index < 0 ? null : index;
  }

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

  /// 第 slot 节的顶部偏移（slot 从 1 开始；slot = slotCount+1 表示底部）。
}

// ─────────────────────────────────────────────────────────────
