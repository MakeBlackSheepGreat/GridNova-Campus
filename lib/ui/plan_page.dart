/// 培养方案页面：按学期看整份课程表。
///
/// 数据来自 assets/plans/swust/，是各学院官网发布的官方培养方案。
/// 和学分页的区别：学分页算的是教务系统的计划课程，这里是**方案原文**——
/// 学校要求修哪些课、各在第几学期、多少学分。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../school/degree_courses.dart';
import 'breakpoints.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/glass.dart';

/// 培养方案页。
class PlanPage extends StatelessWidget {
  const PlanPage({super.key, this.overrideMajor});

  /// 指定专业，绕过学籍信息。
  ///
  /// 只给测试和预览用：没同步学籍时页面只能显示空状态，而空状态看不
  /// 出「有方案时长得对不对」。
  final String? overrideMajor;

  @override
  Widget build(BuildContext context) {
    final catalog = DegreeCourseCatalog.instance;
    final state = context.watch<AppState>();
    final major = overrideMajor ?? state.profile.major;
    final plan = catalog.planFor(major);

    return Scaffold(
      appBar: AppBar(title: const Text('培养方案')),
      body: plan == null
          ? _Empty(major: major, total: catalog.plans.length)
          : _PlanBody(plan: plan),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({this.major, required this.total});

  final String? major;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.menu_book_outlined,
              size: 48,
              color: AppTheme.textTertiary,
            ),
            const SizedBox(height: 16),
            Text(
              major == null ? '还没同步学籍信息' : '没有找到「$major」的培养方案',
              textAlign: TextAlign.center,
              style: AppTheme.body,
            ),
            const SizedBox(height: 8),
            Text(
              '已内置 $total 份方案。其余学院还没抓到，详见 tools/swust_plans。',
              textAlign: TextAlign.center,
              style: AppTheme.caption.copyWith(color: AppTheme.textTertiary),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanBody extends StatelessWidget {
  const _PlanBody({required this.plan});

  final DegreeCoursePlan plan;

  @override
  Widget build(BuildContext context) {
    final bySem = plan.bySemester;
    final terms = bySem.keys.toList()..sort();
    final pad = Breakpoint.of(context).pagePadding;

    return ListView(
      padding: EdgeInsets.fromLTRB(pad, 8, pad, bottomNavPadding(context)),
      children: [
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
    return GlassContainer(
      enabled: GlassContainer.blurSupported,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(plan.major, style: AppTheme.title),
            const SizedBox(height: 4),
            Text(
              [
                if (plan.college != null) plan.college!,
                if (plan.version != null) '${plan.version} 版',
              ].join(' · '),
              style: AppTheme.caption.copyWith(color: AppTheme.textTertiary),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _Stat(label: '课程', value: '${plan.allCourses.length} 门'),
                const SizedBox(width: 24),
                _Stat(
                  label: '总学分',
                  value: plan.totalCredits == null
                      ? '—'
                      : plan.totalCredits!.toStringAsFixed(1),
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
    return GlassContainer(
      enabled: GlassContainer.blurSupported,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '第 $term 学期',
                  style: AppTheme.title.copyWith(fontSize: 15),
                ),
                const Spacer(),
                Text(
                  '${courses.length} 门 · ${credits.toStringAsFixed(1)} 学分',
                  style: AppTheme.caption.copyWith(
                    color: AppTheme.textTertiary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final c in courses)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        c.name,
                        style: AppTheme.body.copyWith(fontSize: 13),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      c.credit == null
                          ? '—'
                          : c.credit!
                                .toStringAsFixed(2)
                                .replaceAll(RegExp(r'\.?0+$'), ''),
                      style: AppTheme.caption.copyWith(
                        color: AppTheme.textTertiary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
