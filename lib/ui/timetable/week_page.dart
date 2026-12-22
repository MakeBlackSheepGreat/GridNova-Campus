part of '../timetable_page.dart';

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
    required this.bandGap,
    required this.gutterWidth,
    required this.shift,

    required this.slotCount,
    required this.showTimeInGutter,
    this.bgPath,
    this.bgOpacity = 0.18,
    this.bgBlur = 0.0,
    required this.showWeekend,
    required this.buildBlocks,
    required this.todayColumn,
  });

  final AppState state;
  final Schedule schedule;
  final int week;
  final int days;
  final double bandGap;
  final double gutterWidth;

  /// PageView 的实时横向位移，用于把时间栏反向平移固定住。
  final ValueListenable<double> shift;

  /// 节次总数。用于在 LayoutBuilder 里按真实可用高度重算每节高度。
  final int slotCount;

  /// 时间列是否显示具体时间。
  final bool showTimeInGutter;

  /// 课表背景图路径（null 表示不用）。
  final String? bgPath;
  final double bgOpacity;
  final double bgBlur;
  final bool showWeekend;
  final List<Widget> Function(int week, double slotHeight, double width)
  buildBlocks;
  final int? todayColumn;

  /// 浮动底栏占用空间，包含系统手势区与少量网格间距。
  double _bottomNavReserved(BuildContext context) => bottomNavPadding(context);

  @override
  Widget build(BuildContext context) {
    // 每节高度 = (真实可用高度 - 分带间隙) / 节次数。
    //
    // 只用 LayoutBuilder 量到的真实高度，不再和上层估算的 slotHeight 取小值。
    // 之前那行 `h = fitted.clamp(0, slotHeight)` 会在估算值偏小时
    // 把课表压扁、底部留白——而估算值必然不准，因为底栏高度随机型
    //（手势条 / 三键导航）和系统设置变化。
    //
    // 所有节次共用同一个 h，所以 12 节严格等高。
    return LayoutBuilder(
      builder: (context, box) {
        // 扣掉浮动底栏占的高度。
        //
        // boxH 是 PageView 的高度，它一直延伸到屏幕底部——底栏是
        // Stack + Positioned 浮在上面的，不参与布局，所以 boxH
        // **包含**底栏覆盖的那 117px。必须减掉，否则 11、12 节被盖住。
        //
        // 之前的问题不是「减了」，而是**减了两次**：外层 usableHeight
        // 也扣了 118，导致总共扣 230px，多扣的部分全变成底部空白。
        // 现在只在这里减一次。
        // 沉浸时底栏已滑出屏幕，不该再为它留空间——否则底部空一截。
        final reserved = state.immersive ? 0.0 : _bottomNavReserved(context);
        final available = box.maxHeight - reserved - 2;
        final h = ((available - bandGap * 2) / slotCount).clamp(14.0, 200.0);
        final total = slotCount * h + bandGap * 2;

        // 网格与格子必须用**同一个**宽度，否则 colWidth 不一致，
        // 格子会相对网格线系统性偏移。
        //
        // 之前这里减了 kTimetableRightInset，但 Expanded 会把子组件
        // 强制撑满（SizedBox 的 width 在 Expanded 里不生效），
        // 于是 GridBackground 拿到的是完整宽度、buildBlocks 拿到的是
        // 减过留白的宽度，两者相差 2px，colWidth 差 0.29px，
        // 7 列累积下来格子就整体偏左。
        //
        // 现在两边都用 realWidth。
        //
        // 注意要减掉 kTimetableRightInset：外层 Padding(right: inset)
        // 会让 Row 的可用宽度变成 maxWidth - inset，
        // 所以 realWidth 必须用同一个值，否则又会对不齐。
        final realWidth = (box.maxWidth - gutterWidth - kTimetableRightInset)
            .clamp(0.0, 1e6);
        final currentTimeOffset = todayColumn == null
            ? null
            : _currentTimeOffset(schedule, h, state, week);

        return Padding(
          // 右侧留白：给整块课表留出 2px，周日列不贴屏幕边缘。
          // 放在 Row 外面，这样内部宽度计算不受影响。
          padding: const EdgeInsets.only(right: kTimetableRightInset),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 时间栏固定：用 Transform 反向平移抵消 PageView 的滑动。
              SizedBox(
                width: gutterWidth,
                height: total,
                child: ValueListenableBuilder<double>(
                  valueListenable: shift,
                  builder: (context, dx, child) =>
                      Transform.translate(offset: Offset(dx, 0), child: child),
                  child: SlotGutter(
                    schedule: schedule,
                    slotHeight: h,
                    bandGap: bandGap,
                    showTime: showTimeInGutter,
                  ),
                ),
              ),
              Expanded(
                child: SizedBox(
                  height: total,
                  child: SizedBox(
                    width: realWidth,
                    height: total,
                    child: Stack(
                      children: [
                        // 背景图铺在最底层，压在半透明蒙版下，
                        // 保证课程卡片始终读得清。
                        if (bgPath != null)
                          Positioned.fill(
                            child: _TimetableBackground(
                              path: bgPath!,
                              opacity: bgOpacity,
                              blur: bgBlur,
                            ),
                          ),
                        Positioned(
                          left: 0,
                          top: 0,
                          // 显式给宽度：Expanded 会把子组件强制撑满，
                          // GridBackground 若用 constraints.maxWidth 会
                          // 拿到比 realWidth 大的值，列宽就和格子对不上。
                          width: realWidth,
                          height: total,
                          child: GridBackground(
                            dayCount: days,
                            slotCount: schedule.slotCount,
                            slotHeight: h,
                            bandGap: bandGap,
                            todayColumn: todayColumn,
                            week: week,
                            currentWeek: state.realWeekInActiveSemester ?? 0,
                            currentTimeOffset: currentTimeOffset,
                          ),
                        ),
                        // buildBlocks 现在拿到的是真实宽度（见上面 realWidth）
                        ...buildBlocks(week, h, realWidth),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

double? _currentTimeOffset(
  Schedule schedule,
  double slotHeight,
  AppState state,
  int week,
) {
  final now = DateTime.now();
  final semester = state.repository?.semesterOf(now);
  if (semester == null ||
      semester.id != state.semester?.id ||
      semester.weekOf(now) != week) {
    return null;
  }
  return timetableClockOffset(schedule, slotHeight, now);
}
