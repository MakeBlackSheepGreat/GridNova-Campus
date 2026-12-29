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
import 'widgets/sheet_chrome.dart';
import 'widgets/theme_page_kit.dart';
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
part 'timetable/timetable_interactions_part.dart';
part 'timetable/timetable_builders_part.dart';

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
                    // 新建日程的默认日期：看着当前周时用「今天」，翻到别的周才用
                    // 那一周的周一。原来一律取周一，本周二点「+」会得到昨天。
                    onCreateEvent: () {
                      final monday = semester?.dateOf(week, 1);
                      final isCurrentWeek =
                          week == state.realWeekInActiveSemester;
                      showEventEditor(
                        context,
                        date: isCurrentWeek || monday == null
                            ? DateTime.now()
                            : monday,
                      );
                    },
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
          child: !state.hasTimetable
              // 空态：保留顶部的周次头与入口，只把网格区换成引导页。
              // 之前这里没有课程就整页 return EmptyState，用户既看不到
              // 周次条，也找不到「课表页设置 / 课程列表」的入口。
              ? ThemePageBackdrop(child: _emptyTimetable(context))
              : MediaQuery.withNoTextScaling(
                  child: Container(
                    // 始终透明：底色由外层统一提供（开玻璃＝AmbientBackground 的
                    // 色斑，关玻璃＝HomePage 的主题页渐变）。之前非玻璃态在这里
                    // 铺了一层 AppTheme.bg 实色，把页面渐变盖掉，一级 tab 看着
                    // 和二级页不是一个底色。
                    color: Colors.transparent,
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
                          duration: scaleDuration(
                            const Duration(milliseconds: 260),
                          ),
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
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      // 与其它弹窗同一套外壳：GlassSheet（24 圆角 / 玻璃 / 手势条避让）
      // + SheetHandle + 18px 标题，之前这里是裸 ListView 自带拖拽条。
      builder: (context) => GlassSheet(
        maxHeight: sheetMaxHeight(context),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SheetHandle(),
              const SizedBox(height: 14),
              const SheetTitle(text: '下一节课'),
              const SizedBox(height: 6),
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

  /// 空课表引导页。
  ///
  /// 只替换网格区，周次头与顶部操作仍然渲染在上方：用户没有课程时
  /// 也需要能切学期、看周次、进课表页设置和课程列表。
  /// 底部按浮动底栏高度让位，按钮不会被胶囊底栏压住。
  Widget _emptyTimetable(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: bottomNavPadding(context)),
      child: EmptyState(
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
        secondaryLabel: '课表页设置',
        onSecondary: () => showTimetableSettingsPage(context),
      ),
    );
  }

  int? _todayColumn(List<int> visibleWeekdays) {
    final now = DateTime.now();
    final index = visibleWeekdays.indexOf(now.weekday);
    return index < 0 ? null : index;
  }

  /// 第 slot 节的顶部偏移（slot 从 1 开始；slot = slotCount+1 表示底部）。
}

// ─────────────────────────────────────────────────────────────
