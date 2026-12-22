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

part 'course_list_widgets.dart';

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
