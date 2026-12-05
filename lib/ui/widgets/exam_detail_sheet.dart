/// 考试详情弹窗。
///
/// 和课程详情用同一套版式：顶部标题、信息行、底部提示。
/// 抽成独立文件是因为课表页和考试页都要用，且内容与课程无关。
library;

import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../theme.dart';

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

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceHigh,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 拖拽条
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
          const SizedBox(height: 18),

          // 标题行：考试角标 + 课程名
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.warning.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(5),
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

          if (start != null)
            _Row(
              icon: Icons.event_rounded,
              label: '时间',
              value: '${start.year} 年 ${start.month} 月 ${start.day} 日'
                  '${week != null ? ' · 第 $week 周' : ''}',
            ),
          if (exam.startTime != null)
            _Row(
              icon: Icons.schedule_rounded,
              label: '时段',
              value: '${exam.startTime}'
                  '${exam.endTime != null ? ' - ${exam.endTime}' : ''}',
            ),
          if (exam.location != null && exam.location!.isNotEmpty)
            _Row(
              icon: Icons.place_outlined,
              label: '考场',
              value: exam.location!,
            ),
          if (exam.seatNo != null && exam.seatNo!.isNotEmpty)
            _Row(
              icon: Icons.event_seat_outlined,
              label: '座位',
              value: exam.seatNo!,
            ),
          if (exam.examType != null && exam.examType!.isNotEmpty)
            _Row(
              icon: Icons.category_outlined,
              label: '类型',
              value: exam.examType!,
            ),
          if (exam.examBatch != null && exam.examBatch!.isNotEmpty)
            _Row(
              icon: Icons.layers_outlined,
              label: '场次',
              value: exam.examBatch!,
            ),
          if (exam.remark != null && exam.remark!.isNotEmpty)
            _Row(
              icon: Icons.notes_rounded,
              label: '备注',
              value: exam.remark!,
            ),

          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: AppTheme.outline),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded,
                    size: 15, color: AppTheme.textTertiary),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    '考试安排以教务系统为准。如有变动，重新同步一次即可更新。',
                    style: AppTheme.caption.copyWith(
                      fontSize: 11,
                      height: 1.6,
                      color: AppTheme.textTertiary,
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

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: AppTheme.textTertiary),
          const SizedBox(width: 12),
          SizedBox(
            width: 42,
            child: Text(
              label,
              style: AppTheme.caption.copyWith(
                fontSize: 12,
                color: AppTheme.textTertiary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTheme.body.copyWith(fontSize: 13.5, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}
