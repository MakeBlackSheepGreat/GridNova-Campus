/// 课表格子里的内容：课程卡片、重课堆叠、实验小卡。
///
/// 与 timetable_grid.dart 分开：那边画格子，这边填内容。
/// 调整卡片样式（字号、配色、边框）只改这一个文件。
library;

import 'package:flutter/material.dart';

import '../data/models.dart';
import 'theme.dart';

class StackedBlock extends StatelessWidget {
  const StackedBlock({
    super.key,
    required this.items,
    required this.onTap,
    this.nameFontSize = 9.5,
    this.locationFontSize = 8,
    this.displayNames = const {},
  });

  final List<(Course, CourseSession)> items;
  final ValueChanged<int> onTap;

  /// 跟随课表样式里的字号设置。
  final double nameFontSize;
  final double locationFontSize;
  final Map<String, String> displayNames;

  @override
  Widget build(BuildContext context) {
    // 重课格子**关闭全局字号缩放**。
    //
    // 这个格子的高度是硬约束（由跨几节决定），里面要平摊 2~4 门课，
    // 每一格的高度是用 LayoutBuilder 实测算出来的逻辑像素。字号一旦
    // 跟着「全局字号」放大，算出来的 54px 实际渲染成 70px，直接溢出——
    // 真机上第 7 周周六 3-4 节就出现过红色的 OVERFLOWED BY 字样糊在
    // 格子外面。
    //
    // 重课本来就挤，字号服从高度是必须的取舍：宁可小，不能溢出。
    // 普通格子（CourseBlock）不受影响，那里是按宽度反推字号的，
    // 放大字号仍能自适应。
    return MediaQuery.withNoTextScaling(
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: AppTheme.warning.withValues(alpha: 0.45)),
        ),
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (context, c) {
            // 「重课」条的高度必须按可用高度自适应。
            //
            // 之前写死 15px，2 节的格子只有 120px，减掉边框和这条后
            // 每个 MiniBlock 只剩约 51px；如果这一天叠了 3 门课，
            // 每块只剩 34px，而「课名 + 地点」两行 = 6+13.2+11.4 = 30.6px，
            // 再加内边距就溢出了——周五 3-4 节那格出现过
            // 「OVERFLOWED BY 2 PIXELS」。
            //
            // 现在按比例收缩：格子高时 15px，格子矮时压到 12px 并
            // 同步缩小字号，保证任何高度都不溢出。
            final h = c.maxHeight - 2; // 扣掉上下各 1px 边框

            // 「重课」条在格子极矮时干脆不画：2 节课的格子本来就只有
            // 100px 出头，3 门课平摊后每块不到 30px，再占 12px 给标题
            // 条纹，课名就会被挤出去。冲突信息在详情弹窗里仍然能看到。
            final showBar = h >= 72;
            final barHeight = showBar ? (h >= 110 ? 15.0 : 12.0) : 0.0;
            final barFont = h >= 110 ? 9.0 : 8.0;

            final perItem = (h - barHeight) / items.length;
            final compact = perItem < 40;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 顶部「重课」条：和参考图一样，用醒目的红色标出冲突。
                if (showBar)
                  Container(
                    height: barHeight,
                    color: AppTheme.danger.withValues(alpha: 0.85),
                    alignment: Alignment.center,
                    child: Text(
                      '重课',
                      style: TextStyle(
                        fontSize: barFont,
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
                            child: MiniBlock(
                              course: items[i].$1,
                              session: items[i].$2,
                              showDivider: i > 0 && perItem >= 34,
                              nameFontSize: compact
                                  ? (nameFontSize * 0.85).clamp(
                                      7.5,
                                      nameFontSize,
                                    )
                                  : nameFontSize,
                              locationFontSize: compact
                                  ? (locationFontSize * 0.85).clamp(
                                      6.5,
                                      locationFontSize,
                                    )
                                  : locationFontSize,
                              displayName: displayNames[items[i].$1.id],
                              // 格子实在太矮时不显示地点——宁可少一行，
                              // 也不能让黄黑条纹盖住课名。
                              showLocation: perItem >= 34,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// 堆叠卡片里的一门课（紧凑版）。
class MiniBlock extends StatelessWidget {
  const MiniBlock({
    super.key,
    required this.course,
    required this.session,
    required this.showDivider,
    required this.nameFontSize,
    required this.locationFontSize,
    this.showLocation = true,
    this.displayName,
  });

  final Course course;
  final CourseSession session;
  final bool showDivider;

  /// 跟随用户设置。之前这里写死 9.5 / 8，导致「同一天挤了两门课」的
  /// 那一格字号和别的格子不一样，调字号时它也不跟着动。
  final double nameFontSize;
  final double locationFontSize;

  /// 是否显示地点。格子太矮时由 [StackedBlock] 关掉，
  /// 避免「课名 + 地点」两行撑破格子。
  final bool showLocation;
  final String? displayName;

  @override
  Widget build(BuildContext context) {
    final colors = CourseColors(colorForSeed(course.colorSeed));
    return Container(
      decoration: BoxDecoration(
        border: showDivider
            ? Border(top: BorderSide(color: AppTheme.outline, width: 0.6))
            : null,
      ),
      // 左右对称：之前是 (5,3,3,3)，加上内层的 (4,2,2,2)，
      // 合计左 9 右 5，内容整体偏右 4px——就是「格子内容偏心」的来源。
      padding: const EdgeInsets.fromLTRB(4, 3, 4, 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            displayName?.trim().isNotEmpty == true
                ? displayName!.trim()
                : course.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: nameFontSize,
              height: 1.2,
              fontWeight: FontWeight.w600,
              color: colors.text,
            ),
          ),
          if (showLocation &&
              session.location != null &&
              session.location!.isNotEmpty)
            Text(
              '@${session.location!}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: locationFontSize,
                height: 1.2,
                color: colors.text,
              ),
            ),
        ],
      ),
    );
  }
}

class CourseBlock extends StatelessWidget {
  const CourseBlock({
    super.key,
    required this.session,
    required this.course,
    required this.dense,
    required this.onTap,
    this.nameFontSize = 11,
    this.locationFontSize = 9.5,
    this.showLocation = true,
    this.opacity = 1.0,
    this.centerContent = true,
    this.locationOnOwnLine = true,
    this.borderWidth = 1.3,
    this.onLongPress,
    this.displayName,
    this.isInProgress = false,
  });

  final CourseSession session;
  final Course course;
  final bool dense;
  final VoidCallback onTap;
  final double nameFontSize;
  final double locationFontSize;
  final bool showLocation;
  final double opacity;

  /// 内容是否垂直居中。
  final bool centerContent;

  /// 地点是否单独占一行。关闭后与课程名合并显示。
  final bool locationOnOwnLine;

  /// 外边框宽度，0 表示不显示边框。
  final double borderWidth;

  /// 长按回调（由「交互 → 长按快捷菜单」控制是否传入）。
  final VoidCallback? onLongPress;
  final String? displayName;
  final bool isInProgress;

  @override
  Widget build(BuildContext context) {
    final base = colorForSeed(course.colorSeed);
    final colors = CourseColors(base);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(9),
        child: Ink(
          decoration: BoxDecoration(
            color: opacity >= 1.0
                ? colors.soft
                : colors.soft.withValues(alpha: opacity),
            borderRadius: BorderRadius.circular(9),
            border: borderWidth > 0 || isInProgress
                ? Border.all(
                    color: isInProgress ? AppTheme.danger : colors.border,
                    width: isInProgress ? 2.2 : borderWidth,
                  )
                : null,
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
                    // 文本可用宽度。扣掉左右 padding（4 + 2）再留 2px 余量。
                    final usable = constraints.maxWidth - 8;

                    final hasLoc =
                        showLocation &&
                        session.location != null &&
                        session.location!.isNotEmpty;
                    final locText = hasLoc ? '@${session.location!}' : '';

                    // 按字符宽度反推字号。
                    //
                    // 估算系数要偏保守（宁可算宽一点，字号小一点）：
                    //   中日韩字符 ≈ 1.0em
                    //   半角字符   ≈ 0.62em（数字在小字号下偏宽）
                    // 之前半角用 0.55，长地点会算窄，结果被截断。
                    double fitFontSize(
                      String text,
                      double maxSize,
                      double minSize,
                    ) {
                      if (text.isEmpty) return maxSize;
                      var units = 0.0;
                      for (final ch in text.runes) {
                        units += ch < 128 ? 0.62 : 1.0;
                      }
                      if (units <= 0) return maxSize;
                      return (usable / units).clamp(minSize, maxSize);
                    }

                    // 地点字号：下限 6.5，保证长地点（如「@东6教学楼E5-07
                    // 软件项目开发与实践实验室」）也能一行放全。
                    // 不换行、不省略——地点是必须看全的信息。
                    // 地点字号的下限跟随用户设置，不再写死 6.5。
                    //
                    // 之前写死 6.5，用户把地点字号调到 7 以下时会被强制
                    // 拉回 6.5，看起来「调小到一定程度就不变了」；
                    // 加上 FittedBox 的缩放，小字号时内容会缩到看不清。
                    final locSize = hasLoc
                        ? fitFontSize(
                            locText,
                            locationFontSize,
                            (locationFontSize * 0.85).clamp(
                              5.0,
                              locationFontSize,
                            ),
                          )
                        : locationFontSize;
                    // 字号上限按「一行至少放 3.5 个字」反算。
                    //
                    // 之前的写法是 nameSize = nameFontSize × nameScale，
                    // 而 nameScale 又由 nameFontSize 反算（字号越大系数越小），
                    // 两者相乘几乎抵消——用户调到某个值后就不再有变化。
                    //
                    // 现在直接给字号封顶：用户设多少就用多少，只有当它
                    // 大到一行放不下 3.5 个字时才压到上限。3.5 这个值
                    // 是实测出来的——低于它「模拟电子技术」会被拆成
                    // 三行，看起来像一列竖排的字。
                    final maxNameSize = usable / 3.5;
                    final nameSize = nameFontSize <= maxNameSize
                        ? nameFontSize
                        : maxNameSize.clamp(7.0, nameFontSize);

                    // 行数上限 4：课程名占满后必须给地点留位置，
                    // 否则地点被挤出格子，界面出现 OVERFLOWED 提示条。
                    final rowH = nameSize * 1.25;

                    // 地点要不要显示，先看放不放得下。
                    //
                    // 格子矮的时候（12 节全显示时每节只有 ~60px），
                    // 「课程名 1 行 + 地点」也可能超出去，Flutter 会画
                    // 黄黑条纹并报 OVERFLOWED。宁可暂时不显示地点，
                    // 也不能让整个格子错位。
                    final locNeeded = hasLoc ? locSize * 1.3 + 3 : 0.0;
                    final showLoc =
                        hasLoc && constraints.maxHeight - rowH >= locNeeded;
                    final reserved = showLoc ? locNeeded : 0.0;

                    // 上下 padding 各 2，共 4；再留 1px 取整余量。
                    final nameRows =
                        ((constraints.maxHeight - 5 - reserved) / rowH)
                            .floor()
                            .clamp(1, 4);

                    // 内容整体垂直居中：课程少时字不会全挤在格子上半截。
                    //
                    // 内容整体垂直居中：课程少时字不会全挤在格子上半截。
                    //
                    // 不再套 FittedBox/ClipRect：FittedBox 会把长课名横向
                    // 缩到看不见，ClipRect 挡不住布局期的溢出警告。
                    // 溢出的真正来源是「键盘弹出压缩 body」，已在
                    // HomePage 用 resizeToAvoidBottomInset: false 从根上解决。
                    final content = Padding(
                      // 与内层一样左右对称
                      padding: EdgeInsets.fromLTRB(
                        dense ? 2 : 3,
                        2,
                        dense ? 2 : 3,
                        2,
                      ),
                      child: Column(
                        // 内容在格子内水平居中。
                        //
                        // 之前是 start（左对齐），加上两层 padding 的
                        // 不对称，文字明显偏右；就算 padding 对称了，
                        // 左对齐在窄格子里看起来仍是「贴着左边」，
                        // 和居中的格子边框不成比例。
                        crossAxisAlignment: CrossAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            displayName?.trim().isNotEmpty == true
                                ? displayName!.trim()
                                : course.name,
                            maxLines: nameRows,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: nameSize,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                              color: colors.text,
                            ),
                          ),
                          if (showLoc && !locationOnOwnLine)
                            Text(
                              ' $locText',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: nameSize * 0.85,
                                height: 1.25,
                                color: colors.text,
                              ),
                            ),
                          if (showLoc && locationOnOwnLine) ...[
                            const SizedBox(height: 2),
                            // 地点强制单行，用 FittedBox 兜底缩放。
                            //
                            // fitFontSize 只是估算，字体度量、字距、
                            // 系统字体缩放都会让实际宽度和估算有偏差。
                            // FittedBox 保证「无论如何都在一行里放全」，
                            // 既不截断也不换行。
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
                                    color: colors.text,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );

                    // 垂直居中由设置控制：关闭时顶对齐，
                    // 方便用户按自己的阅读习惯选择。
                    return centerContent ? Center(child: content) : content;
                  },
                ),

                // 调课标记：右上角一个小圆点。
                //
                // 格子窄，图标放不下；圆点是这个尺寸下还能辨认的最小
                // 信号。作用是让「教务排的」和「我自己调的」在课表上
                // 一眼可分——否则用户下次看到这格会以为本来就这样。
                if (session.adjustedFrom != null)
                  Positioned(
                    top: 3,
                    right: 3,
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: colors.text,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
