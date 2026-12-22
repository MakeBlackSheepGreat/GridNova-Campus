/// 西南科技大学校本工具（临时内置）：本地学分进度页面。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../ui/state/app_state.dart';
import 'credit_model.dart';
import 'swust_general_requirements.dart';

class SwustCreditPage extends StatelessWidget {
  const SwustCreditPage({super.key});
  @override
  Widget build(BuildContext context) {
    final courses = context.watch<AppState>().planCourses;
    final summary = CreditSummary.from(courses);
    final general = evaluateGeneralRequirements(
      swustGeneralRequirements,
      courses,
    );
    final groups = groupBySemester(courses);
    return Scaffold(
      appBar: AppBar(title: const Text('学分进度（本地）')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const Text('数据来自本机已保存的培养计划；仅作进度参考，以教务系统正式审核为准。'),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '培养计划总览',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text('计划要求 ${summary.requiredTotal.toStringAsFixed(1)} 学分'),
                    Text(
                      '计划内已修 ${summary.planEarned.toStringAsFixed(1)} 学分 · 还差 ${summary.remaining.toStringAsFixed(1)} 学分',
                    ),
                    Text(
                      '全部已修（含计划外） ${summary.earned.toStringAsFixed(1)} 学分 · 在修 ${summary.ongoing.toStringAsFixed(1)} 学分',
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: summary.ratio),
                    const SizedBox(height: 4),
                    Text('完成比例 ${(summary.ratio * 100).toStringAsFixed(1)}%'),
                    Text(
                      '计划内必修已修 ${summary.requiredEarned.toStringAsFixed(1)} 学分 · 计划内选修已修 ${summary.electiveEarned.toStringAsFixed(1)} / ${summary.electiveTotal.toStringAsFixed(1)} 学分',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text('通识学分要求', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            if (courses.isEmpty) const Text('暂未保存培养计划课程'),
            for (final item in general)
              Card(
                child: ListTile(
                  leading: Icon(
                    item.satisfied
                        ? Icons.check_circle_rounded
                        : Icons.pending_outlined,
                  ),
                  title: Text(item.name),
                  subtitle: Text(
                    '${item.requirement.note} · 已获 ${item.earned.toStringAsFixed(1)} / ${item.required.toStringAsFixed(1)} 学分；${item.matchedCourses.isEmpty ? '暂无认定课程' : item.matchedCourses.join('、')}',
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Text('按学期进度', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            if (groups.isEmpty) const Text('暂无学期数据'),
            for (final g in groups)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(g.semester),
                subtitle: Text(
                  '${g.count} 门 · 计划 ${g.credit.toStringAsFixed(1)} 学分',
                ),
                trailing: Text(
                  '已修 ${g.completedCredit.toStringAsFixed(1)} 学分',
                  textAlign: TextAlign.end,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
