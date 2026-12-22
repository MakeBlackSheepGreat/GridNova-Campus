/// 西南科技大学校本工具（临时内置）：本地成绩与考试安排查看。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/models.dart';
import '../../../ui/state/app_state.dart';

List<ExamRecord> sortExamsForDisplay(Iterable<ExamRecord> exams) {
  final list = exams.toList();
  list.sort((a, b) {
    final ad = a.examDate;
    final bd = b.examDate;
    if (ad == null && bd == null) return a.courseName.compareTo(b.courseName);
    if (ad == null) return 1;
    if (bd == null) return -1;
    final byDate = ad.compareTo(bd);
    if (byDate != 0) return byDate;
    return (a.startTime ?? '').compareTo(b.startTime ?? '');
  });
  return list;
}

class SwustRecordsPage extends StatelessWidget {
  const SwustRecordsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final grades = state.grades;
    final exams = sortExamsForDisplay(state.exams);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('成绩与考试（本地）'),
          bottom: TabBar(
            tabs: [
              Tab(text: '成绩 ${grades.length}'),
              Tab(text: '考试 ${exams.length}'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            grades.isEmpty
                ? const Center(child: Text('暂无本地已保存成绩；教务同步恢复后会自动显示抓取结果。'))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 28),
                    itemCount: grades.length,
                    itemBuilder: (context, index) {
                      final g = grades[index];
                      final score = g.score != null
                          ? g.score!.toStringAsFixed(1)
                          : (g.scoreText ?? '—');
                      final point =
                          g.gradePoint?.toStringAsFixed(2) ??
                          (g.score != null
                              ? (g.score! < 60
                                    ? '0.00'
                                    : (g.score! / 10 - 5)
                                          .clamp(0, 5)
                                          .toStringAsFixed(2))
                              : '—');
                      return Card(
                        child: ListTile(
                          leading: Icon(
                            g.passed
                                ? Icons.check_circle_outline
                                : Icons.cancel_outlined,
                          ),
                          title: Text(g.courseName),
                          subtitle: Text(
                            '学期 ${g.semesterId} · ${g.credit?.toStringAsFixed(1) ?? '—'} 学分 · 绩点 $point',
                          ),
                          trailing: Text(
                            score,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      );
                    },
                  ),
            exams.isEmpty
                ? const Center(child: Text('暂无本地已保存考试安排；教务同步恢复后会自动显示抓取结果。'))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 28),
                    itemCount: exams.length,
                    itemBuilder: (context, index) {
                      final e = exams[index];
                      final date = e.examDate == null
                          ? '时间待定'
                          : '${e.examDate!.year}-${e.examDate!.month.toString().padLeft(2, '0')}-${e.examDate!.day.toString().padLeft(2, '0')}';
                      final time = [e.startTime, e.endTime]
                          .whereType<String>()
                          .where((s) => s.isNotEmpty)
                          .join('–');
                      final place =
                          [
                                e.location,
                                e.seatNo == null ? null : '座位 ${e.seatNo}',
                              ]
                              .whereType<String>()
                              .where((s) => s.isNotEmpty)
                              .join(' · ');
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.event_note_outlined),
                          title: Text(e.courseName),
                          subtitle: Text(
                            [
                              date,
                              if (time.isNotEmpty) time,
                              if (place.isNotEmpty) place,
                              if (e.examBatch != null) e.examBatch!,
                              if (e.examType != null) e.examType!,
                            ].join('\n'),
                          ),
                          isThreeLine: true,
                        ),
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }
}
