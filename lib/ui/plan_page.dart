/// 培养方案只显示当前保险库中从教务系统 PDF 提取的内容。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../school/degree_courses.dart';
import 'breakpoints.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'sources_page.dart';
import 'widgets/glass.dart';

/// 培养方案页。
class PlanPage extends StatelessWidget {
  const PlanPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final plan = state.pdfPlan;
    final issue = state.pdfPlanIssue;
    return Scaffold(
      appBar: AppBar(title: const Text('培养方案')),
      body: plan == null
          ? Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.picture_as_pdf_outlined,
                      size: 48,
                      color: AppTheme.textTertiary,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      issue ?? '尚未获取培养方案 PDF',
                      textAlign: TextAlign.center,
                      style: AppTheme.title,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '登录后执行全量同步，应用会自动从教务系统下载并解析你的培养方案。',
                      textAlign: TextAlign.center,
                      style: AppTheme.body,
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SourcesPage(),
                        ),
                      ),
                      child: const Text('前往账号与同步'),
                    ),
                  ],
                ),
              ),
            )
          : _PlanBody(plan: plan, issue: issue),
    );
  }
}

class _PlanBody extends StatelessWidget {
  const _PlanBody({required this.plan, this.issue});
  final String? issue;

  final DegreeCoursePlan plan;

  @override
  Widget build(BuildContext context) {
    final bySem = plan.bySemester;
    final terms = bySem.keys.toList()..sort();
    final pad = Breakpoint.of(context).pagePadding;

    return ListView(
      padding: EdgeInsets.fromLTRB(pad, 8, pad, bottomNavPadding(context)),
      children: [
        if (issue != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text('$issue，以下为上次成功解析的内容。'),
          ),
        _Header(plan: plan),
        const SizedBox(height: 16),
        for (final t in terms) ...[
          _SemesterBlock(term: t, courses: bySem[t]!),
          const SizedBox(height: 12),
        ],
        if (terms.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              '这份方案没解析出学期信息，共 ${plan.allCourses.length} 门课。',
              style: AppTheme.caption.copyWith(color: AppTheme.textTertiary),
            ),
          ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.plan});

  final DegreeCoursePlan plan;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: EdgeInsets.zero,
      radius: 16,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(plan.major, style: AppTheme.title),
            const SizedBox(height: 6),
            Text(
              '教务系统 PDF · ${plan.fetchedAt?.toLocal().toString().substring(0, 16) ?? '已缓存'}',
              style: AppTheme.caption,
            ),
            const SizedBox(height: 6),
            Text('仅列出成功识别的课程，完整要求以教务原文为准。', style: AppTheme.caption),
            const SizedBox(height: 4),
            Text(
              [
                if (plan.college != null) plan.college!,
                if (plan.version != null) '${plan.version} 版',
              ].join(' · '),
              style: AppTheme.caption.copyWith(color: AppTheme.textTertiary),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 24,
              runSpacing: 8,
              children: [
                _Stat(label: '课程记录', value: '${plan.allCourses.length} 条'),
                _Stat(
                  label: '总学分',
                  value: plan.totalCredits == null
                      ? '—'
                      : _credit(plan.totalCredits!),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTheme.caption.copyWith(color: AppTheme.textTertiary),
        ),
        const SizedBox(height: 2),
        Text(value, style: AppTheme.title.copyWith(fontSize: 18)),
      ],
    );
  }
}

class _SemesterBlock extends StatelessWidget {
  const _SemesterBlock({required this.term, required this.courses});

  final int term;
  final List<DegreeCourse> courses;

  @override
  Widget build(BuildContext context) {
    final credits = courses.fold<double>(0, (s, c) => s + (c.credit ?? 0));
    // 只合并显示同学期的同一课程，汇总仍按原始记录计算。
    final groups = <(String?, String), List<DegreeCourse>>{};
    for (final c in courses) {
      final name = c.name
          .replaceAll(RegExp(r'\s+'), '')
          .replaceAll(RegExp('[—–－]'), '-');
      (groups[(c.code, name)] ??= []).add(c);
    }
    return GlassCard(
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text('第 $term 学期', style: AppTheme.title.copyWith(fontSize: 15)),
              Text(
                '${courses.length} 条 · ${_credit(credits)} 学分',
                style: AppTheme.caption.copyWith(color: AppTheme.textTertiary),
              ),
            ],
          ),
          Divider(height: 20, color: AppTheme.outline),
          for (final group in groups.values)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          group.first.name,
                          style: AppTheme.body.copyWith(fontSize: 13),
                        ),
                        if (group.length > 1)
                          Text(
                            '原表 ${group.length} 条 · ${group.map((c) => '${_credit(c.credit)} 学分${c.hours == null ? '' : '（${c.hours} 学时）'}').join('、')}',
                            style: AppTheme.caption.copyWith(
                              color: AppTheme.textTertiary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    group.length == 1 ? _credit(group.first.credit) : '待核对',
                    style: AppTheme.caption.copyWith(
                      color: group.length == 1
                          ? AppTheme.textSecondary
                          : AppTheme.accent,
                      fontFeatures: const [FontFeature.tabularFigures()],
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

String _credit(double? value) =>
    value?.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '') ?? '—';
