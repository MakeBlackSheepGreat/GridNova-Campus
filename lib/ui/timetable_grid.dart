/// 课表的网格与背景：星期栏、时间栏、分隔线、考试块。
///
/// 从 timetable_page.dart 拆出来，那个文件曾经 1300 行、13 个类，
/// 改一处要在里面翻半天。这里只放「画格子」相关的组件，
/// 与「格子里的内容」（课程卡片）分开。
library;

import 'package:flutter/material.dart';

import '../core/campus_time.dart';
import '../data/models.dart';
import 'theme.dart';

class WeekdayBar extends StatelessWidget {
  const WeekdayBar({
    super.key,
    required this.week,
    required this.semester,
    required this.days,
    this.startWeekday = 1,
    required this.today,
    required this.gutterWidth,
    this.columnWidth,
    this.showDate = true,
  });

  /// 是否显示具体日期（11/30）。
  final bool showDate;

  final int week;
  final Semester? semester;
  final int days;
  final int startWeekday;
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
                child: DayCell(
                  label: _names[(startWeekday - 1 + i) % 7],
                  showDate: showDate,
                  date: semester?.dateOf(week, (startWeekday + i - 1) % 7 + 1),
                  today: today,
                ),
              )
            else
              SizedBox(
                width: columnWidth,
                child: DayCell(
                  label: _names[(startWeekday - 1 + i) % 7],
                  showDate: showDate,
                  date: semester?.dateOf(week, (startWeekday + i - 1) % 7 + 1),
                  today: today,
                ),
              ),
        ],
      ),
    );
  }
}

class DayCell extends StatelessWidget {
  const DayCell({
    super.key,
    required this.label,
    this.showDate = true,
    this.date,
    required this.today,
  });

  final String label;
  final bool showDate;
  final DateTime? date;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final isToday =
        date != null &&
        date!.year == today.year &&
        date!.month == today.month &&
        date!.day == today.day;

    // 法定节假日：整列标红 + 日期后加「休」。
    //
    // 学校学生不调休——校历里的「X月X日班」是教职工补班，
    // 学生那天照常放假，所以这里只标放假，不标补班。
    final holiday = date == null ? null : holidayOf(date!);

    final mainColor = isToday
        ? AppTheme.accent
        : holiday != null
        ? AppTheme.danger
        : AppTheme.textTertiary;
    final subColor = isToday
        ? AppTheme.accent
        : holiday != null
        ? AppTheme.danger
        : AppTheme.textSecondary;

    // 紧凑排列：星期与日期各一行，行高压到刚好不溢出（容器高 42）。
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          !showDate && holiday != null ? '$label 休' : label,
          maxLines: 1,
          style: AppTheme.caption.copyWith(
            color: mainColor,
            fontWeight: isToday || holiday != null
                ? FontWeight.w700
                : FontWeight.w500,
            fontSize: 10,
            height: 1.05,
          ),
        ),
        if (showDate)
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  date == null ? '--' : '${date!.month}/${date!.day}',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 9.5,
                    height: 1.1,
                    fontWeight: isToday || holiday != null
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: subColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (holiday != null)
                  Text(
                    '休',
                    style: TextStyle(
                      fontSize: 7.5,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.danger,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class SlotGutter extends StatelessWidget {
  const SlotGutter({
    super.key,
    required this.schedule,
    required this.slotHeight,
    required this.bandGap,
    this.showTime = true,
    this.topInset = 0,
    this.onToday,
    this.week,
    this.currentWeek,
  });

  final Schedule schedule;
  final double slotHeight;
  final double bandGap;

  /// 是否显示每节的起止时间（08:00 / 08:45）。
  final bool showTime;

  /// 顶部留白（与星期栏同高），用来放「本周」小字。
  ///
  /// 这块原本是空的——星期栏占 34px，时间栏从第 1 节才开始画，
  /// 上方留出一块死白。把「回到本周」塞进去，既省了标题栏的图标，
  /// 又填掉了这块空白。
  final double topInset;

  /// 点「本周」时回到当前周。null 表示不显示。
  final VoidCallback? onToday;

  /// 当前查看的周、真实的本周。
  final int? week;
  final int? currentWeek;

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
                  if (showTime)
                    Text(
                      schedule.slotAt(i).start,
                      style: TextStyle(
                        fontSize: 7.5,
                        height: 1.1,
                        color: AppTheme.textTertiary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  if (showTime)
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
          // bandGap 为 0 时不再插物理间隙——分带改由虚线加深表达，
          // 见 GridBackground。这里保留判断，方便将来调回间隙方案。
          if ((i == 4 || i == 8) && bandGap > 0) SizedBox(height: bandGap),
        ],
      ],
    );
  }
}

class GridBackground extends StatelessWidget {
  const GridBackground({
    super.key,
    required this.dayCount,
    required this.slotCount,
    required this.slotHeight,
    required this.bandGap,
    required this.todayColumn,
    required this.week,
    required this.currentWeek,
    this.currentTimeOffset,
  });

  final int dayCount;
  final int slotCount;
  final double slotHeight;
  final double bandGap;
  final int? todayColumn;
  final int week;
  final int currentWeek;
  final double? currentTimeOffset;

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
                // 不要圆角：圆角会让高亮块比格子小一圈，
                // 看起来「这一列和其他列不一样宽」。
                child: Container(
                  decoration: BoxDecoration(
                    color: AppTheme.accent.withValues(alpha: 0.06),
                  ),
                ),
              ),
            if (currentTimeOffset != null && week == currentWeek)
              Positioned(
                left: 0,
                right: 0,
                top: currentTimeOffset! - 1,
                height: 2,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppTheme.danger,
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.danger.withValues(alpha: 0.35),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                ),
              ),
            // 横向分隔线。
            //
            // 循环从 0 开始，所以**第一格的上边**也会画出来——
            // 原来从 1 开始，顶部那圈格子是敞口的，看着像「格子没封上」。
            //
            // 用颜色区分上下午和晚间，保持每个格子等高。
            for (var i = 0; i <= slotCount; i++)
              Positioned(
                left: 0,
                right: 0,
                // 第 i 节的底边 = 第 i+1 节的顶部；i=0 时就是顶边。
                top: slotOffset(i + 1, slotHeight, bandGap) - 0.5,
                child: DashLine(
                  color: i == 4 || i == 8
                      ? AppTheme.textSecondary.withValues(alpha: 0.55)
                      : AppTheme.outline.withValues(alpha: 0.38),
                ),
              ),
            // 纵向分隔线。同理从 0 到 dayCount，左右两条外边也画上。
            for (var d = 0; d <= dayCount; d++)
              Positioned(
                left: d * colWidth - 0.5,
                top: 0,
                bottom: 0,
                width: 1,
                child: VDashLine(
                  color: AppTheme.outline.withValues(alpha: 0.38),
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
class ExamBlock extends StatelessWidget {
  const ExamBlock({
    super.key,
    required this.exam,
    this.onTap,
    this.nameFontSize = 11,
    this.locationFontSize = 9.5,
    this.colorSeed = 0,
    this.opacity = 1.0,
    this.borderWidth = 1.3,
    this.centerContent = true,
  });

  final ExamRecord exam;
  final VoidCallback? onTap;

  /// 与课程卡片相同的取色种子，让考试也用当前配色方案的颜色。
  final int colorSeed;
  final double opacity;
  final double borderWidth;
  final bool centerContent;

  // 与 CourseBlock 保持一致的参数，由课表页统一传入。
  // 之前考试格子用的是自己写死的字号，和课程格子明显是两套。
  final double nameFontSize;
  final double locationFontSize;

  @override
  Widget build(BuildContext context) {
    // 与课程卡片同一套取色：跟随当前配色方案，不再单独用橙色。
    final colors = CourseColors(colorForSeed(colorSeed));

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: Container(
          decoration: BoxDecoration(
            color: opacity >= 1.0
                ? colors.soft
                : colors.soft.withValues(alpha: opacity),
            borderRadius: BorderRadius.circular(9),
            border: borderWidth > 0
                ? Border.all(color: colors.border, width: borderWidth)
                : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: LayoutBuilder(
            builder: (context, c) {
              // 与 CourseBlock 完全相同的字号推导。
              // CourseBlock 会按可用宽度把字号缩到 0.6~1.0 倍，
              // 这里之前直接用原始值，所以考试格子的字明显大一圈。
              // 与 CourseBlock 一致：扣掉左右 padding（4 + 2）再留 2px 余量
              final usable = c.maxWidth - 8;
              final fitChars = usable / nameFontSize;
              final nameScale = fitChars >= 3.5
                  ? 1.0
                  : (fitChars / 3.5).clamp(0.6, 1.0);
              final nameSize = nameFontSize * nameScale;

              final hasLoc = exam.location != null && exam.location!.isNotEmpty;
              final locText = hasLoc ? '@${exam.location!}' : '';

              double fitLoc(double maxSize, double minSize) {
                if (locText.isEmpty) return maxSize;
                var units = 0.0;
                for (final ch in locText.runes) {
                  units += ch < 128 ? 0.62 : 1.0;
                }
                if (units <= 0) return maxSize;
                return (usable / units).clamp(minSize, maxSize);
              }

              final locSize = hasLoc
                  ? fitLoc(locationFontSize, 6.5)
                  : locationFontSize;

              // 角标占的固定高度（含下方间距）。
              const badgeH = 14.0;
              // 格子太矮就不显示角标，否则它会把课程名挤出去。
              // 单节课的格子高度约 40~50，两节约 90~100。
              final showBadge = c.maxHeight >= 56;

              final rowH = nameSize * 1.25;
              final reserved =
                  (hasLoc ? locSize * 1.25 + 2 : 0) + (showBadge ? badgeH : 0);
              final nameRows = ((c.maxHeight - 6 - reserved) / rowH)
                  .floor()
                  .clamp(1, 3);

              return Padding(
                // 左右对称，与 CourseBlock 保持一致
                padding: const EdgeInsets.fromLTRB(3, 2, 3, 2),
                child: Column(
                  // 角标要贴着格子顶部，所以整列从顶部开始排，
                  // 不能用 Center——那样角标会跟着内容一起垂直居中。
                  mainAxisAlignment: MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  mainAxisSize: MainAxisSize.max,
                  children: [
                    // 「考试」角标：左右居中、位于格子顶部。
                    if (showBadge) ...[
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 3,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: colors.border,
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: const Text(
                            '考试',
                            style: TextStyle(
                              fontSize: 7,
                              height: 1.1,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                    ],
                    // 课程名可伸缩，避免它把地点挤掉。
                    Flexible(
                      child: Text(
                        exam.courseName,
                        maxLines: nameRows,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: nameSize,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                          color: colors.text,
                        ),
                      ),
                    ),
                    // 地点始终显示：考试最要紧的就是去哪考。
                    // 之前加了 roomy 条件，格子稍矮就不显示，
                    // 而课程名又占满行数，结果地点永远看不到。
                    if (hasLoc) ...[
                      const SizedBox(height: 2),
                      // 与课程卡片一样用 FittedBox 兜底：
                      // 字号估算再准也可能和实际渲染有偏差，
                      // 这里保证「无论如何都在一行里放全」，不截断不换行。
                      SizedBox(
                        width: double.infinity,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.center,
                          child: Text(
                            locText,
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              fontSize: locSize,
                              height: 1.25,
                              color: colors.text.withValues(alpha: 0.72),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 横向虚线（1px 高，按 3px 实 3px 空循环）。
class DashLine extends StatelessWidget {
  const DashLine({super.key, required this.color});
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
class VDashLine extends StatelessWidget {
  const VDashLine({super.key, required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    // 用 CustomPaint 而不是拼 Column：
    // Column 在 Positioned(width: 1) 里高度受限，虚线会被裁掉大半。
    return CustomPaint(painter: VDashPainter(color), size: Size.infinite);
  }
}

class VDashPainter extends CustomPainter {
  VDashPainter(this.color);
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
  bool shouldRepaint(VDashPainter old) => old.color != color;
}

/// 同一时间格出现多门课时使用的堆叠卡片。
///
/// 参考成熟课程表 App：占满整格，内部纵向排列每一门课，
/// 右上角打红色「重课」角标。横向切分会把课程名挤成一列单字，
/// 纵向堆叠则每一门都能读到名字。

/// 第 [slot] 节（1 基）距顶部的偏移。
///
/// 分带（第 4、8 节后）会插入额外间隙，所以不能简单乘 slotHeight。
double slotOffset(int slot, double slotHeight, double bandGap) {
  var y = 0.0;
  for (var s = 1; s < slot; s++) {
    y += slotHeight;
    if (s == 4 || s == 8) y += bandGap;
  }
  return y;
}

/// 从第 [fromSlot] 节到第 [toSlotInclusive] 节的高度（含中间跨带间隙）。
///
/// 课程块的高度必须用这个算，**不能**写成 `span * slotHeight`——
/// 那样会漏掉跨带时插入的间隙，正是「跨带格子比同带高」的来源。
/// 现在 bandGap 是 0，两者数值相同，但保留这层语义差：
/// 将来若调回间隙方案，课程块和网格线仍然严格对齐。
double slotHeightOf(
  int fromSlot,
  int toSlotInclusive,
  double slotHeight,
  double bandGap,
) {
  return slotOffset(toSlotInclusive + 1, slotHeight, bandGap) -
      slotOffset(fromSlot, slotHeight, bandGap);
}
