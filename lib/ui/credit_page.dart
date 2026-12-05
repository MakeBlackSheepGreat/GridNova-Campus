/// 学分统计（二级页）。
///
/// 数据来自教务系统「学业情况」页（gnmkdm=N105515），
/// 包含培养方案里的**全部**课程——已修的带成绩，未修的只有计划学分。
///
/// ## 页面结构
///
///   1. 总览：已修 / 需修 / 缺口 三个大数字
///   2. 进度条：必修 + 选修 分段
///   3. 筛选：全部 / 必修 / 选修 / 未修
///   4. 按学期汇总
///   5. 课程明细
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import 'breakpoints.dart';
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
  /// 筛选：all / required / elective / pending
  String _filter = 'all';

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
          ? _buildEmpty(context)
          : ContentClamp(
              maxWidth: 720,
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  Breakpoint.of(context).pagePadding,
                  8,
                  Breakpoint.of(context).pagePadding,
                  32,
                ),
                children: [
                  _Overview(state: state),
                  const SizedBox(height: 18),
                  _ProgressCard(state: state),
                  const SizedBox(height: 24),
                  _buildFilterRow(),
                  const SizedBox(height: 14),
                  ..._buildSections(state),
                ],
              ),
            ),
    );
  }

  Widget _buildEmpty(BuildContext context) {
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

  Widget _buildFilterRow() {
    final items = [
      ('all', '全部'),
      ('required', '必修'),
      ('elective', '选修'),
      ('pending', '未修'),
      ('extra', '计划外'),
    ];
    // 横向滚动：5 个筛选按钮在窄屏上放不下，硬挤会溢出。
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final (key, label) in items) ...[
            _FilterChip(
              label: label,
              selected: _filter == key,
              onTap: () => setState(() => _filter = key),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildSections(AppState state) {
    // 默认只看计划内课程；「计划外」筛选才显示跨专业选修等。
    final all = _filter == 'extra'
        ? state.planCourses.where((c) => !c.inPlan).toList()
        : state.planCourses.where((c) => c.inPlan).toList();

    // 按学期分组（已修的按 semesterName，未修的归到「未修」）
    final bySemester = <String, List<PlanCourse>>{};
    final pending = <PlanCourse>[];
    for (final c in all) {
      if (!c.completed) {
        pending.add(c);
      } else {
        final key = c.semesterName ?? '未知学期';
        bySemester.putIfAbsent(key, () => []).add(c);
      }
    }

    final out = <Widget>[];

    // ── 按学期（只在「全部」「必修」「选修」筛选下显示）──
    if (_filter != 'pending') {
      final keys = bySemester.keys.toList()
        ..sort((a, b) => b.compareTo(a)); // 新学期在前

      if (keys.isNotEmpty) {
        out.add(const _Label('按学期'));
        for (final k in keys) {
          final list = bySemester[k]!;
          final filtered = _applyFilter(list);
          if (filtered.isEmpty) continue;
          final credit =
              filtered.fold(0.0, (s, c) => s + (c.credit ?? 0));
          out.add(_SemesterRow(
            name: k,
            courseCount: filtered.length,
            credit: credit,
            onTap: () => _showCourses(context, k, filtered),
          ));
        }
        out.add(const SizedBox(height: 20));
      }
    }

    // ── 未修课程 ──
    if (_filter == 'pending' || _filter == 'all') {
      final list = _applyFilter(pending);
      if (list.isNotEmpty) {
        out.add(_Label('未修（${list.length} 门 · '
            '${list.fold(0.0, (s, c) => s + (c.planCredit ?? c.credit ?? 0)).toStringAsFixed(1)} 学分）'));
        for (final c in list) {
          out.add(_CourseRow(course: c));
        }
      }
    } else {
      // 必修 / 选修：显示全部匹配的课程（含已修与未修）
      final list = _applyFilter(all);
      out.add(_Label('${list.length} 门 · '
          '${list.fold(0.0, (s, c) => s + (c.planCredit ?? c.credit ?? 0)).toStringAsFixed(1)} 学分'));
      for (final c in list) {
        out.add(_CourseRow(course: c));
      }
    }

    return out;
  }

  List<PlanCourse> _applyFilter(List<PlanCourse> list) {
    switch (_filter) {
      case 'required':
        return list.where((c) => (c.courseType ?? '').contains('必修')).toList();
      case 'elective':
        return list
            .where((c) =>
                !(c.courseType ?? '').contains('必修') &&
                (c.courseType ?? '').isNotEmpty)
            .toList();
      case 'pending':
        return list.where((c) => !c.completed).toList();
      case 'extra':
        return list.where((c) => !c.inPlan).toList();
      default:
        return list;
    }
  }

  void _showCourses(
      BuildContext context, String semester, List<PlanCourse> courses) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _SemesterSheet(semester: semester, courses: courses),
    );
  }
}

// ── 总览 ────────────────────────────────────────────────

class _Overview extends StatelessWidget {
  const _Overview({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _BigStat(
            value: state.earnedCredit.toStringAsFixed(1),
            label: '已修学分',
            color: AppTheme.accent,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _BigStat(
            value: state.planTotalCredit.toStringAsFixed(1),
            label: '需修学分',
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _BigStat(
            value: state.remainingCredit.toStringAsFixed(1),
            label: '还差',
            color: AppTheme.warning,
          ),
        ),
      ],
    );
  }
}

class _BigStat extends StatelessWidget {
  const _BigStat({
    required this.value,
    required this.label,
    required this.color,
  });

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(
        children: [
          // 用 FittedBox 兜底：236.5 这种带小数的四位数在窄屏上
          // 会换行，缩一下字号比折行好看。
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: color,
                  height: 1.1,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: AppTheme.caption.copyWith(
              fontSize: 11,
              color: AppTheme.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

// ── 进度条 ──────────────────────────────────────────────

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final total = state.planTotalCredit;
    final earned = state.earnedCredit;
    final reqTotal = state.planRequiredCredit;
    final eleTotal = state.planElectiveCredit;
    final reqEarned = state.earnedRequiredCredit;
    final eleEarned = state.earnedElectiveCredit;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('完成进度',
                  style: AppTheme.body.copyWith(
                      fontSize: 13, fontWeight: FontWeight.w600)),
              const Spacer(),
              Text(
                total > 0
                    ? '${(earned / total * 100).toStringAsFixed(1)}%'
                    : '—',
                style: AppTheme.caption.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 分段进度条：必修 + 选修
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              child: Row(
                children: [
                  Expanded(
                    flex: (total * 100).round().clamp(1, 100000),
                    child: Row(
                      children: [
                        Expanded(
                          flex: (reqEarned * 100).round().clamp(0, 100000),
                          child: Container(color: AppTheme.accent),
                        ),
                        Expanded(
                          flex: ((reqTotal - reqEarned) * 100)
                              .round()
                              .clamp(0, 100000),
                          child: Container(
                              color: AppTheme.accent.withValues(alpha: 0.22)),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: (total * 100).round().clamp(1, 100000),
                    child: Row(
                      children: [
                        Expanded(
                          flex: (eleEarned * 100).round().clamp(0, 100000),
                          child: Container(color: AppTheme.success),
                        ),
                        Expanded(
                          flex: ((eleTotal - eleEarned) * 100)
                              .round()
                              .clamp(0, 100000),
                          child: Container(
                              color: AppTheme.success.withValues(alpha: 0.22)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _Legend(
                color: AppTheme.accent,
                label: '必修',
                earned: reqEarned,
                total: reqTotal,
              ),
              const SizedBox(width: 20),
              _Legend(
                color: AppTheme.success,
                label: '选修',
                earned: eleEarned,
                total: eleTotal,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({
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
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          '$label ${earned.toStringAsFixed(1)} / ${total.toStringAsFixed(1)}',
          style: AppTheme.caption.copyWith(
            fontSize: 11.5,
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}

// ── 学期行 ──────────────────────────────────────────────

class _SemesterRow extends StatelessWidget {
  const _SemesterRow({
    required this.name,
    required this.courseCount,
    required this.credit,
    required this.onTap,
  });

  final String name;
  final int courseCount;
  final double credit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.outline),
          ),
          child: Row(
            children: [
              Icon(Icons.calendar_month_outlined,
                  size: 17, color: AppTheme.textSecondary),
              const SizedBox(width: 11),
              Expanded(
                child: Text(name,
                    style: AppTheme.body.copyWith(fontSize: 13.5)),
              ),
              Text(
                '$courseCount 门 · ${credit.toStringAsFixed(1)} 学分',
                style: AppTheme.caption.copyWith(
                  fontSize: 11.5,
                  color: AppTheme.textTertiary,
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded,
                  size: 18, color: AppTheme.textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}

// ── 课程行 ──────────────────────────────────────────────

class _CourseRow extends StatelessWidget {
  const _CourseRow({required this.course});

  final PlanCourse course;

  @override
  Widget build(BuildContext context) {
    final done = course.completed;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.outline),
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
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (course.courseType != null) ...[
                        const SizedBox(width: 7),
                        _Tag(text: course.courseType!),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      if (course.semesterName != null) course.semesterName!,
                      if (!done) '未修',
                      if (course.category != null) course.category!,
                    ].join(' · '),
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  (course.credit ?? 0).toStringAsFixed(1),
                  style: AppTheme.body.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: done ? AppTheme.textPrimary : AppTheme.textTertiary,
                  ),
                ),
                Text(
                  done && course.scoreText != null
                      ? '${course.scoreText} 分'
                      : '学分',
                  style: AppTheme.caption.copyWith(
                    fontSize: 9.5,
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

class _Tag extends StatelessWidget {
  const _Tag({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final required = text.contains('必修');
    final color = required ? AppTheme.accent : AppTheme.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: AppTheme.caption.copyWith(
          fontSize: 9,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

// ── 学期详情弹窗 ────────────────────────────────────────

class _SemesterSheet extends StatelessWidget {
  const _SemesterSheet({required this.semester, required this.courses});

  final String semester;
  final List<PlanCourse> courses;

  @override
  Widget build(BuildContext context) {
    final credit = courses.fold(0.0, (s, c) => s + (c.credit ?? 0));
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.75,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Row(
              children: [
                Text(semester,
                    style: AppTheme.title.copyWith(fontSize: 16)),
                const Spacer(),
                Text(
                  '${courses.length} 门 · ${credit.toStringAsFixed(1)} 学分',
                  style: AppTheme.caption.copyWith(
                    fontSize: 11.5,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                for (final c in courses) _CourseRow(course: c),
              ],
            ),
          ),
        ],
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
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        text,
        style: AppTheme.caption.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
          color: AppTheme.textTertiary,
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.accent.withValues(alpha: 0.14)
              : Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? AppTheme.accent : AppTheme.outline,
          ),
        ),
        child: Text(
          label,
          style: AppTheme.caption.copyWith(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? AppTheme.accent : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }
}
