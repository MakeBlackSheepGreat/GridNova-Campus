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
import '../theme.dart';
import 'custom_course_sheet.dart';
import 'empty_state.dart';
import 'glass.dart';
import 'settings_kit.dart';
import 'sheet_chrome.dart';
import 'theme_page_kit.dart';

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
    return const ThemePageScaffold(title: '课程列表', body: _CourseListBody());
  }
}

class _CourseListBody extends StatelessWidget {
  const _CourseListBody();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final repo = state.repository;
    final sem = state.semester;
    final scheme = Theme.of(context).colorScheme;

    // 三种状态：没数据时先分「还在读」和「确实没有」。
    // 之前两种情况都渲染成一张「还没有学期数据」卡片，用户分不清是
    // 应用还没启动完还是真的没建学期。
    if (repo == null || sem == null) {
      if (!state.initialized || state.busy) {
        return const _CourseListLoading();
      }
      // 空态直接作为 body：EmptyState 自己是 Center + 内部滚动，
      // 塞进 ListView 会拿到无界高度，反而不能居中。
      return EmptyState(
        icon: Icons.inbox_outlined,
        title: '还没有学期数据',
        message: '先到课表页设置里选择学期，课程会显示在这里。',
        actionLabel: '去课表页设置',
        onAction: () => Navigator.of(context).maybePop(),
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

    return ThemePageListView(
      children: [
        // 顶部统计：用统一的分组标题承载，不再是一行 12px 裸文字。
        ThemePageSectionLabel(
          '本学期课程',
          trailing: Text(
            '共 ${courses.length} 门课'
            '${customCount > 0 ? ' · 自定义 $customCount 门' : ''}',
            style: AppTheme.caption.copyWith(
              fontSize: 12,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.78),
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
          // 空态统一走 EmptyState：图标 + 标题 + 主操作，
          // 之前是一张只有一行小字的卡片。
          EmptyState(
            icon: Icons.menu_book_outlined,
            title: '这个学期还没有课程',
            message: '可以手动添加补课、旁听或个人安排，导入的课程也会出现在这里。',
            actionLabel: '添加自定义课程',
            onAction: () async {
              final ok = await showCustomCourseSheet(context);
              if (ok == true && context.mounted) {
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(const SnackBar(content: Text('已添加自定义课程')));
              }
            },
          )
        else
          ThemePageCard(
            children: [
              for (var i = 0; i < courses.length; i++) ...[
                if (i > 0) const ThemePageDivider(indent: 70),
                _CourseRow(course: courses[i], semester: sem),
              ],
            ],
          ),
      ],
    );
  }
}

/// 读取中：给课程列表一个明确的加载态，避免和「没有学期」混淆。
///
/// 用**静止骨架**而不是 [CircularProgressIndicator]：
///   * 无限循环动画会让 `pumpAndSettle` 永远等不到静止，页面一进加载态
///     测试就超时；
///   * 骨架的灰块本来就比转圈更能说明「马上要出现的是什么」。
class _CourseListLoading extends StatelessWidget {
  const _CourseListLoading();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ThemePageListView(
      children: [
        const ThemePageSectionLabel('本学期课程'),
        // 一张卡片里放 3 行占位行，形状和真实课程行一致（40 图标座 + 两行字）。
        ThemePageCard(
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const ThemePageDivider(indent: 70),
              _SkeletonRow(scheme: scheme),
            ],
          ],
        ),
      ],
    );
  }
}

/// 单行占位骨架：圆形图标座 + 两条圆角灰条。
///
/// 全部用静态几何，不含动画，`pumpAndSettle` 能正常结束。
class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow({required this.scheme});

  final ColorScheme scheme;

  Widget _bar(double widthFactor) {
    return FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: widthFactor,
      child: SizedBox(
        height: 10,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.onSurfaceVariant.withValues(alpha: 0.14),
            // 装饰件档：10px 高 + 10 半径，正好是胶囊形，不刺眼也不方。
            borderRadius: BorderRadius.circular(kDecorRadius),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: kTilePadding,
      child: Row(
        children: [
          Container(
            width: kIconBadgeSize,
            height: kIconBadgeSize,
            decoration: BoxDecoration(
              color: scheme.onSurfaceVariant.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [_bar(0.45), const SizedBox(height: 8), _bar(0.7)],
            ),
          ),
        ],
      ),
    );
  }
}
