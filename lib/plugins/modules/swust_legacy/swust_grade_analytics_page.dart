/// 西南科技大学校本工具（测试期临时内置）：本地成绩分析页面。
/// 纯本地计算，不联网、不登录、不改写成绩数据。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../ui/state/app_state.dart';
import 'grade_analytics.dart';

class SwustGradeAnalyticsPage extends StatelessWidget {
  const SwustGradeAnalyticsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final grades = context.watch<AppState>().grades;
    final trend = semesterGradeTrend(grades);
    final distribution = gradeDistribution(grades);
    final included = grades
        .where(
          (g) =>
              (g.credit ?? 0) > 0 && (g.score != null || g.gradePoint != null),
        )
        .toList();
    final credits = included.fold<double>(0, (s, g) => s + g.credit!);
    final points = included.fold<double>(
      0,
      (s, g) => s + g.effectiveGradePoint * g.credit!,
    );
    final overallGpa = credits == 0 ? 0.0 : points / credits;
    final scoreCredit = included
        .where((g) => g.score != null)
        .fold<double>(0, (s, g) => s + g.credit!);
    final weightedSum = included
        .where((g) => g.score != null)
        .fold<double>(0, (s, g) => s + g.score! * g.credit!);
    final weightedAverage = scoreCredit == 0 ? 0.0 : weightedSum / scoreCredit;
    return Scaffold(
      appBar: AppBar(title: const Text('学业分析（本地）')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const Text('数据来自本机已保存成绩；仅作统计参考，以教务系统正式结果为准。'),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '总体概况',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text('纳入统计 ${included.length} 门 · $credits 学分'),
                    Text('加权平均绩点 ${overallGpa.toStringAsFixed(2)}'),
                    Text('加权平均分 ${weightedAverage.toStringAsFixed(2)}'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text('学期趋势', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            if (trend.isEmpty) const Text('暂无足够成绩数据'),
            for (final item in trend)
              Card(
                child: ListTile(
                  title: Text(item.semesterId),
                  subtitle: Text(
                    '${item.count} 门 · ${item.credit.toStringAsFixed(1)} 学分',
                  ),
                  trailing: Text(
                    'GPA ${item.gpa.toStringAsFixed(2)}\n均分 ${item.weightedAverage.toStringAsFixed(1)}',
                    textAlign: TextAlign.end,
                  ),
                  isThreeLine: true,
                ),
              ),
            const SizedBox(height: 12),
            Text('成绩分布', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            for (final bucket in distribution)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: Text(bucket.label)),
                    Text('${bucket.count} 门'),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
