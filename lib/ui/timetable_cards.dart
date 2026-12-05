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
    super.key,required this.items, required this.onTap});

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
                      child: MiniBlock(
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
class MiniBlock extends StatelessWidget {
  const MiniBlock({
    super.key,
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
