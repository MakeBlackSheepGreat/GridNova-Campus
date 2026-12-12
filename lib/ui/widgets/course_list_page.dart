/// 课程列表（课表页设置的三级页）。
///
/// 列出本学期的全部课程：
///   - 教务同步来的课程只读，点开看详情，不允许修改
///   - 自定义课程可以删除
///
/// 自定义课程的「添加 / 管理」入口也收在这里，
/// 不再散落在样式面板里——那里是调外观的地方，不该混入数据管理。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../state/app_state.dart';
import 'glass.dart';
import '../theme.dart';
import 'custom_course_sheet.dart';

/// 打开课程列表页。
Future<void> showCourseListPage(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const CourseListPage()));
}

class CourseListPage extends StatelessWidget {
  const CourseListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 读 Theme 而不是静态字段：主题切换时 Flutter 会自动重建，
      // 且不影响 Navigator 的路由栈。
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('课程列表'),
        titleTextStyle: AppTheme.titleLarge.copyWith(fontSize: 19),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: const _CourseListBody(),
    );
  }
}

class _CourseListBody extends StatelessWidget {
  const _CourseListBody();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final repo = state.repository;
    final sem = state.semester;

    if (repo == null || sem == null) {
      return const Center(
        child: Text('还没有学期数据', style: TextStyle(fontSize: 13)),
      );
    }

    // 按「自定义在前、其余按名称」排序，便于核对。
    final courses = repo.coursesOf(sem.id).toList()
      ..sort((a, b) {
        final ac = a.provenance?.sourceId == 'custom' ? 0 : 1;
        final bc = b.provenance?.sourceId == 'custom' ? 0 : 1;
        if (ac != bc) return ac.compareTo(bc);
        return a.name.compareTo(b.name);
      });

    final customCount = courses
        .where((c) => c.provenance?.sourceId == 'custom')
        .length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        // 顶部统计
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 12),
          child: Text(
            '共 ${courses.length} 门课'
            '${customCount > 0 ? ' · 其中自定义 $customCount 门' : ''}',
            style: AppTheme.caption.copyWith(
              fontSize: 11.5,
              color: AppTheme.textTertiary,
            ),
          ),
        ),

        // 添加自定义课程
        _AddTile(
          onTap: () async {
            final ok = await showCustomCourseSheet(context);
            if (ok == true && context.mounted) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(const SnackBar(content: Text('已添加自定义课程')));
            }
          },
        ),
        const SizedBox(height: 14),

        if (courses.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Center(
              child: Text(
                '这个学期还没有课程',
                style: AppTheme.caption.copyWith(color: AppTheme.textTertiary),
              ),
            ),
          )
        else
          _Card(
            children: [
              for (var i = 0; i < courses.length; i++) ...[
                if (i > 0) _Divider(),
                _CourseRow(course: courses[i], semester: sem),
              ],
            ],
          ),
      ],
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(13),
      child: Container(
        padding: const EdgeInsets.fromLTRB(15, 13, 15, 13),
        decoration: BoxDecoration(
          color: AppTheme.accent.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: AppTheme.accent.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Icon(
              Icons.add_circle_outline_rounded,
              size: 19,
              color: AppTheme.accent,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '添加自定义课程',
                    style: AppTheme.body.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.accent,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '教务系统里没有的课，手动加进课表',
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      color: AppTheme.textTertiary,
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

class _CourseRow extends StatelessWidget {
  const _CourseRow({required this.course, required this.semester});

  final Course course;
  final Semester semester;

  bool get _isCustom => course.provenance?.sourceId == 'custom';

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    // 该课程的上课时段
    final sessions =
        state.repository
            ?.effectiveSessions(semester.id)
            .where((s) => s.courseId == course.id)
            .toList() ??
        const <CourseSession>[];

    return InkWell(
      onTap: () => _showDetail(context, sessions),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 12, 12, 12),
        child: Row(
          children: [
            // 课程色点
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: colorForSeed(course.colorSeed),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          course.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (_isCustom) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '自定义',
                            style: AppTheme.caption.copyWith(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.accent,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _subtitle(sessions),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            // 只有自定义课程能删
            if (_isCustom)
              IconButton(
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: AppTheme.danger,
                ),
                onPressed: () => _confirmDelete(context, state),
              )
            else
              Icon(
                Icons.lock_outline_rounded,
                size: 15,
                color: AppTheme.textTertiary.withValues(alpha: 0.5),
              ),
          ],
        ),
      ),
    );
  }

  /// 副标题：教师 · 时段摘要。
  String _subtitle(List<CourseSession> sessions) {
    final parts = <String>[];
    if (course.teacher != null && course.teacher!.isNotEmpty) {
      parts.add(course.teacher!);
    }
    if (sessions.isEmpty) {
      parts.add('无排课');
    } else {
      final first = sessions.first;
      const names = ['一', '二', '三', '四', '五', '六', '日'];
      parts.add(
        '周${names[first.weekday - 1]} 第${first.startSlot}-${first.endSlot}节',
      );
      if (sessions.length > 1) parts.add('等 ${sessions.length} 个时段');
    }
    return parts.join(' · ');
  }

  void _showDetail(BuildContext context, List<CourseSession> sessions) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _CourseDetail(course: course, sessions: sessions),
    );
  }

  Future<void> _confirmDelete(BuildContext context, AppState state) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除课程'),
        content: Text('确定删除「${course.name}」吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final removed = await state.removeCustomCourse(course.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(removed ? '已删除「${course.name}」' : '删除失败')),
      );
  }
}

/// 课程详情（只读）。
class _CourseDetail extends StatelessWidget {
  const _CourseDetail({required this.course, required this.sessions});

  final Course course;
  final List<CourseSession> sessions;

  @override
  Widget build(BuildContext context) {
    final isCustom = course.provenance?.sourceId == 'custom';

    return GlassSheet(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
          Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: colorForSeed(course.colorSeed),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  course.name,
                  style: AppTheme.title.copyWith(fontSize: 18, height: 1.3),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (course.teacher != null && course.teacher!.isNotEmpty)
            _Row(
              icon: Icons.person_outline_rounded,
              label: '教师',
              value: course.teacher!,
            ),
          if (course.credit != null)
            _Row(
              icon: Icons.workspace_premium_outlined,
              label: '学分',
              value: '${course.credit}',
            ),
          if (course.courseType != null && course.courseType!.isNotEmpty)
            _Row(
              icon: Icons.category_outlined,
              label: '性质',
              value: course.courseType!,
            ),
          if (sessions.isNotEmpty)
            _Row(
              icon: Icons.schedule_rounded,
              label: '时段',
              value: _sessionsText(),
            ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: AppTheme.outline),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  isCustom ? Icons.edit_outlined : Icons.lock_outline_rounded,
                  size: 15,
                  color: AppTheme.textTertiary,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    isCustom
                        ? '这是自定义课程，可以在列表中删除。'
                        : '这门课来自教务系统同步，只能查看不能修改。'
                              '如需更正，请在教务系统修改后重新同步。',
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

  String _sessionsText() {
    const names = ['一', '二', '三', '四', '五', '六', '日'];
    return sessions
        .map(
          (s) =>
              '周${names[s.weekday - 1]} 第${s.startSlot}-${s.endSlot}节'
              '${s.location != null ? ' @${s.location}' : ''}',
        )
        .join('\n');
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

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(children: children),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 0.5,
      indent: 35,
      endIndent: 15,
      color: AppTheme.outline,
    );
  }
}
