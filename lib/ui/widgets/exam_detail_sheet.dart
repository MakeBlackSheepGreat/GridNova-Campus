/// 考试详情弹窗。
///
/// 和课程详情用同一套版式：顶部标题、信息行、底部提示。
/// 外壳统一 [GlassSheet]，信息块与课程详情共用 [SheetInfoBlock]。
library;

import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../theme.dart';
import 'glass.dart';
import 'sheet_chrome.dart';
import 'theme_page_kit.dart';

/// 打开考试详情弹窗。
Future<void> showExamDetail(
  BuildContext context,
  ExamRecord exam, {
  Semester? semester,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (_) => ExamDetailSheet(exam: exam, semester: semester),
  );
}

class ExamDetailSheet extends StatelessWidget {
  const ExamDetailSheet({super.key, required this.exam, this.semester});

  final ExamRecord exam;
  final Semester? semester;

  @override
  Widget build(BuildContext context) {
    final start = exam.startsAt;
    final week = (start != null && semester != null)
        ? semester!.weekOf(start)
        : null;

    return GlassSheet(
      maxHeight: sheetMaxHeight(context),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SheetHandle(),
            const SizedBox(height: 18),

            // 标题行：考试角标 + 课程名（单行，按中线对齐）
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppTheme.warning.withValues(alpha: 0.16),
                    // 装饰小件：kDecorRadius(10)。
                    borderRadius: BorderRadius.circular(kDecorRadius),
                    border: Border.all(
                      color: AppTheme.warning.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    '考试',
                    style: AppTheme.caption.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.warning,
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    exam.courseName,
                    style: AppTheme.title.copyWith(fontSize: 18, height: 1.3),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            SheetInfoBlock(
              rows: [
                if (start != null)
                  (
                    Icons.event_rounded,
                    '时间',
                    '${start.year} 年 ${start.month} 月 ${start.day} 日'
                        '${week != null ? ' · 第 $week 周' : ''}',
                  ),
                if (exam.startTime != null)
                  (
                    Icons.schedule_rounded,
                    '时段',
                    '${exam.startTime}'
                        '${exam.endTime != null ? ' - ${exam.endTime}' : ''}',
                  ),
                if (exam.location != null && exam.location!.isNotEmpty)
                  (Icons.place_outlined, '考场', exam.location!),
                if (exam.seatNo != null && exam.seatNo!.isNotEmpty)
                  (Icons.event_seat_outlined, '座位', exam.seatNo!),
                if (exam.examType != null && exam.examType!.isNotEmpty)
                  (Icons.category_outlined, '类型', exam.examType!),
                if (exam.examBatch != null && exam.examBatch!.isNotEmpty)
                  (Icons.layers_outlined, '场次', exam.examBatch!),
                if (exam.remark != null && exam.remark!.isNotEmpty)
                  (Icons.notes_rounded, '备注', exam.remark!),
              ],
            ),

            const SizedBox(height: 10),
            const SheetHint(text: '考试安排请以来源为准；通过外部插件导入的内容可在来源更新后重新导入。'),
          ],
        ),
      ),
    );
  }
}
