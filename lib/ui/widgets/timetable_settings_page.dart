/// 课表页设置（二级页）。
///
/// 原来的「课表样式」弹窗只调外观，数据管理（自定义课程）
/// 也挤在里面，职责混杂。现在按用途分层：
///
///   课表页设置
///     ├─ 课表样式   → 外观面板（字号、间距、配色、背景图…）
///     └─ 课程列表   → 本学期全部课程，自定义课程可增删
///
/// 与「设置 → 主题」一样做成二级页，方便以后继续往里加。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../event_list_page.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'course_list_page.dart';
import 'timetable_style_sheet.dart';

/// 打开课表页设置。
Future<void> showTimetableSettingsPage(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const TimetableSettingsPage()),
  );
}

class TimetableSettingsPage extends StatelessWidget {
  const TimetableSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 读 Theme 而不是静态字段：主题切换时 Flutter 会自动重建，
      // 且不影响 Navigator 的路由栈。
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('课表页设置'),
        titleTextStyle: AppTheme.titleLarge.copyWith(fontSize: 19),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: const _SettingsBody(),
    );
  }
}

class _SettingsBody extends StatelessWidget {
  const _SettingsBody();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final repo = state.repository;
    final sem = state.semester;

    final courseCount =
        (repo != null && sem != null) ? repo.coursesOf(sem.id).length : 0;
    final customCount = state.customCourses.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        const _SectionLabel('外观'),
        _Card(
          children: [
            _Entry(
              icon: Icons.tune_rounded,
              title: '课表样式',
              subtitle: '字号、间距、配色、背景图、展示内容',
              onTap: () => showTimetableStyleSheet(context),
            ),
          ],
        ),

        const SizedBox(height: 20),
        const _SectionLabel('管理'),
        _Card(
          children: [
            // 日程管理放这里而不是课表右上角：右上角已经有新建和调节，
            // 再塞一个会把学期名挤掉。日程和课程同属「这一屏有什么」，
            // 摆在课程列表旁边最自然。
            _Entry(
              icon: Icons.event_note_rounded,
              title: '日程管理',
              subtitle: state.calendarEvents.isEmpty
                  ? '还没有日程'
                  : '${state.calendarEvents.length} 条日程 · 点开可改可删',
              onTap: () => showEventListPage(context),
            ),
            _Entry(
              icon: Icons.list_alt_rounded,
              title: '课程列表',
              subtitle: courseCount == 0
                  ? '本学期还没有课程'
                  : '共 $courseCount 门课'
                      '${customCount > 0 ? '，其中自定义 $customCount 门' : ''}',
              onTap: () => showCourseListPage(context),
            ),
          ],
        ),

        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.outline),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded,
                  size: 15, color: AppTheme.textTertiary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '教务同步来的课程只能查看，不能修改——'
                  '改了下次同步也会被覆盖。'
                  '需要更正请在教务系统里改，然后重新同步。',
                  style: AppTheme.caption.copyWith(
                    fontSize: 11,
                    height: 1.65,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        text,
        style: AppTheme.caption.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
          color: AppTheme.textTertiary,
        ),
      ),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        child: Row(
          children: [
            Icon(icon, size: 19, color: AppTheme.textSecondary),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTheme.body.copyWith(fontSize: 14)),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 19,
              color: AppTheme.textTertiary.withValues(alpha: 0.6),
            ),
          ],
        ),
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
