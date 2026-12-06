/// 学分统计（二级页）。
///
/// ## 版式
///
/// 顶部：总览数字（已修 / 需修 / 还差）+ 分段进度条
/// 中部：通识选修 5 学分要求（学校硬性规定，不在培养方案里）
/// 底部：课程列表，按「已修 / 在修 / 未修」分组，每组内按学期排列
///
/// ## 为什么这样分组
///
/// 用户最关心的是「还差什么」——未修的排在最后不好找，
/// 所以顺序是已修 → 在修 → 未修，每个状态内按学期倒序。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import 'breakpoints.dart';
import 'credit_model.dart';
import 'state/app_state.dart';
import 'theme.dart';

Future<void> showCreditPage(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const CreditPage()),
  );
}

class CreditPage extends StatefulWidget {
  const CreditPage({super.key});

  @override
  State<CreditPage> createState() => _CreditPageState();
}

class _CreditPageState extends State<CreditPage> {
  /// 当前展开的状态分组。默认展开「未修」——那是用户最需要看的。
  final Set<StudyStatus> _expanded = {StudyStatus.pending};

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('学分统计'),
        titleTextStyle: AppTheme.titleLarge.copyWith(fontSize: 19),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: !state.hasPlan
          ? _buildEmpty()
          : ContentClamp(
              maxWidth: 760,
              child: _buildBody(state),
            ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.school_outlined,
                size: 44, color: AppTheme.textTertiary),
            const SizedBox(height: 16),
            Text('还没有培养方案数据',
                style: AppTheme.title.copyWith(fontSize: 16)),
            const SizedBox(height: 8),
            Text(
              '在教务系统同步一次后，这里会显示培养方案的全部课程、\n'
              '已修学分与还差多少。',
              textAlign: TextAlign.center,
              style: AppTheme.caption.copyWith(
                height: 1.7,
                color: AppTheme.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(AppState state) {
    final courses = state.planCourses;
    final summary = CreditSummary.from(courses);

    // 按状态分组
    final byStatus = <StudyStatus, List<PlanCourse>>{
      StudyStatus.completed: [],
      StudyStatus.ongoing: [],
      StudyStatus.pending: [],
    };
    for (final c in courses) {
      // 未修只看计划内——计划外的未修课程不是「要修的」
      final st = StudyStatus.of(c);
      if (st == StudyStatus.pending && !c.inPlan) continue;
      byStatus[st]!.add(c);
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
        Breakpoint.of(context).pagePadding,
        8,
        Breakpoint.of(context).pagePadding,
        40,
      ),
      children: [
        _SummaryHeader(summary: summary),
        const SizedBox(height: 14),
        _ProgressBar(summary: summary),
        const SizedBox(height: 20),
        const _Label('通识选修要求'),
        const _GeneralCreditCard(),
        const SizedBox(height: 24),
        const _Label('课程明细'),
        for (final st in [
          StudyStatus.completed,
          StudyStatus.ongoing,
          StudyStatus.pending,
        ])
          if (byStatus[st]!.isNotEmpty)
            _StatusSection(
              status: st,
              courses: byStatus[st]!,
              expanded: _expanded.contains(st),
              onToggle: () => setState(() {
                if (_expanded.contains(st)) {
                  _expanded.remove(st);
                } else {
                  _expanded.add(st);
                }
              }),
            ),
      ],
    );
  }
}

// ── 总览 ────────────────────────────────────────────────

class _SummaryHeader extends StatelessWidget {
  const _SummaryHeader({required this.summary});
  final CreditSummary summary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Row(
        children: [
          Expanded(
            child: _Stat(
              value: summary.earned.toStringAsFixed(1),
              label: '已修',
              color: AppTheme.accent,
            ),
          ),
          _VDivider(),
          Expanded(
            child: _Stat(
              value: summary.requiredTotal.toStringAsFixed(1),
              label: '需修',
              color: AppTheme.textPrimary,
            ),
          ),
          _VDivider(),
          Expanded(
            child: _Stat(
              value: summary.ongoing > 0
                  ? summary.ongoing.toStringAsFixed(1)
                  : '0',
              label: '在修',
              color: AppTheme.success,
            ),
          ),
          _VDivider(),
          Expanded(
            child: _Stat(
              value: summary.remaining.toStringAsFixed(1),
              label: '还差',
              color: AppTheme.warning,
            ),
          ),
        ],
      ),
    );
  }
}

class _VDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 0.5,
      height: 34,
      color: AppTheme.outline,
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.value,
    required this.label,
    required this.color,
  });

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w700,
                color: color,
                height: 1.1,
              ),
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          style: AppTheme.caption.copyWith(
            fontSize: 10.5,
            color: AppTheme.textTertiary,
          ),
        ),
      ],
    );
  }
}

// ── 进度条 ──────────────────────────────────────────────

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.summary});
  final CreditSummary summary;

  @override
  Widget build(BuildContext context) {
    // 已修可能超过要求（跨专业修的课也算已修），
    // 进度条按分母截断，避免分段比例超出 100%。
    final reqTotal = summary.requiredTotal - summary.electiveTotal;
    final eleTotal = summary.electiveTotal;
    final reqEarned = summary.requiredEarned.clamp(0.0, reqTotal);
    final eleEarned = summary.electiveEarned.clamp(0.0, eleTotal);

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Text('完成进度',
                  style: AppTheme.caption.copyWith(
                      fontSize: 12, fontWeight: FontWeight.w600)),
              const Spacer(),
              Text(
                '${(summary.ratio * 100).toStringAsFixed(1)}%',
                style: AppTheme.caption.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              child: Row(
                children: [
                  _segment(reqEarned, AppTheme.accent),
                  _segment(reqTotal - reqEarned,
                      AppTheme.accent.withValues(alpha: 0.2)),
                  _segment(eleEarned, AppTheme.success),
                  _segment(eleTotal - eleEarned,
                      AppTheme.success.withValues(alpha: 0.2)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _LegendItem(
                color: AppTheme.accent,
                label: '必修',
                earned: summary.requiredEarned,
                total: reqTotal,
              ),
              const SizedBox(width: 18),
              _LegendItem(
                color: AppTheme.success,
                label: '选修',
                earned: summary.electiveEarned,
                total: eleTotal,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _segment(double value, Color color) => Expanded(
        flex: (value * 10).round().clamp(0, 100000),
        child: Container(color: value > 0 ? color : Colors.transparent),
      );
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.color,
    required this.label,
    required this.earned,
    required this.total,
  });

  final Color color;
  final String label;
  final double earned;
  final double total;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          '$label ${earned.toStringAsFixed(1)}/${total.toStringAsFixed(1)}',
          style: AppTheme.caption.copyWith(
            fontSize: 11,
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}

// ── 通识选修 ────────────────────────────────────────────

class _GeneralCreditCard extends StatelessWidget {
  const _GeneralCreditCard();

  @override
  Widget build(BuildContext context) {
    final totalRequired = kGeneralRequirements
        .fold(0.0, (s, r) => s + r.required);
    final totalEarned =
        kGeneralRequirements.fold(0.0, (s, r) => s + r.earned);

    return Container(
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 13),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.verified_outlined,
                  size: 15, color: AppTheme.warning),
              const SizedBox(width: 8),
              Text(
                '学校要求 $totalRequired 学分',
                style: AppTheme.caption.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                '已修 ${totalEarned.toStringAsFixed(1)}',
                style: AppTheme.caption.copyWith(
                  fontSize: 11,
                  color: AppTheme.textTertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < kGeneralRequirements.length; i++) ...[
            if (i > 0) const SizedBox(height: 9),
            _GeneralRow(req: kGeneralRequirements[i]),
          ],
          const SizedBox(height: 10),
          Text(
            '通识选修课不在培养方案数据里，需自行对照教务系统的选课记录。',
            style: AppTheme.caption.copyWith(
              fontSize: 10,
              height: 1.5,
              color: AppTheme.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _GeneralRow extends StatelessWidget {
  const _GeneralRow({required this.req});
  final GeneralRequirement req;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 5,
          height: 5,
          decoration: BoxDecoration(
            color: req.satisfied ? AppTheme.success : AppTheme.outline,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(req.name,
                  style: AppTheme.body.copyWith(fontSize: 12.5)),
              if (req.note != null)
                Text(
                  req.note!,
                  style: AppTheme.caption.copyWith(
                    fontSize: 9.5,
                    color: AppTheme.textTertiary,
                  ),
                ),
            ],
          ),
        ),
        Text(
          '${req.earned.toStringAsFixed(1)} / ${req.required.toStringAsFixed(1)}',
          style: AppTheme.caption.copyWith(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: req.satisfied ? AppTheme.success : AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}

// ── 状态分组 ────────────────────────────────────────────

class _StatusSection extends StatelessWidget {
  const _StatusSection({
    required this.status,
    required this.courses,
    required this.expanded,
    required this.onToggle,
  });

  final StudyStatus status;
  final List<PlanCourse> courses;
  final bool expanded;
  final VoidCallback onToggle;

  Color get _color => switch (status) {
        StudyStatus.completed => AppTheme.accent,
        StudyStatus.ongoing => AppTheme.success,
        StudyStatus.pending => AppTheme.warning,
      };

  @override
  Widget build(BuildContext context) {
    final credit =
        courses.fold(0.0, (s, c) => s + (c.credit ?? c.planCredit ?? 0));

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        children: [
          InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.outline),
              ),
              child: Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: _color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    status.label,
                    style: AppTheme.body.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${courses.length} 门',
                    style: AppTheme.caption.copyWith(
                      fontSize: 11,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${credit.toStringAsFixed(1)} 学分',
                    style: AppTheme.caption.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 19,
                    color: AppTheme.textTertiary,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            const SizedBox(height: 8),
            for (final g in groupBySemester(courses))
              _SemesterBlock(group: g),
          ],
        ],
      ),
    );
  }
}

class _SemesterBlock extends StatelessWidget {
  const _SemesterBlock({required this.group});
  final SemesterGroup group;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Row(
              children: [
                Text(
                  group.semester,
                  style: AppTheme.caption.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${group.count} 门 · ${group.credit.toStringAsFixed(1)} 分',
                  style: AppTheme.caption.copyWith(
                    fontSize: 10,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          for (final c in group.courses) _CourseTile(course: c),
        ],
      ),
    );
  }
}

class _CourseTile extends StatelessWidget {
  const _CourseTile({required this.course});
  final PlanCourse course;

  @override
  Widget build(BuildContext context) {
    final st = StudyStatus.of(course);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.outline.withValues(alpha: 0.7)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          course.courseName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (course.courseType != null) ...[
                        const SizedBox(width: 6),
                        _MiniTag(text: course.courseType!),
                      ],
                    ],
                  ),
                  if (course.category != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      course.category!,
                      style: AppTheme.caption.copyWith(
                        fontSize: 9.5,
                        color: AppTheme.textTertiary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  (course.credit ?? 0).toStringAsFixed(1),
                  style: AppTheme.caption.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: st == StudyStatus.completed
                        ? AppTheme.textPrimary
                        : AppTheme.textTertiary,
                  ),
                ),
                Text(
                  st == StudyStatus.completed && course.scoreText != null
                      ? '${course.scoreText}'
                      : '学分',
                  style: AppTheme.caption.copyWith(
                    fontSize: 9,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final required = text.contains('必修');
    final color = required ? AppTheme.accent : AppTheme.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        text,
        style: AppTheme.caption.copyWith(
          fontSize: 8.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

// ── 小部件 ──────────────────────────────────────────────

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 9),
      child: Text(
        text,
        style: AppTheme.caption.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
          color: AppTheme.textTertiary,
        ),
      ),
    );
  }
}
