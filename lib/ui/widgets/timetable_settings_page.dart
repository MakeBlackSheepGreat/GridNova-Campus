/// 课表页设置（二级页）。
///
/// 原来的「课表样式」弹窗只调外观，数据管理（自定义课程）
/// 也挤在里面，职责混杂。现在按用途分层：
///
///   课表页设置
///     ├─ 课表样式   → 外观面板（字号、间距、配色、背景图…）
///     ├─ 课程列表   → 本学期全部课程，自定义课程可增删
///     └─ 导出课表图片 → 独立预览、保存与分享（整学期 / 当前选中周）
///
/// 与「设置 → 主题」一样做成二级页，方便以后继续往里加。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../event_list_page.dart';
import '../free_time_page.dart';
import '../../data/models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'course_list_page.dart';
import 'schedule_history_section.dart';
import 'timetable_image_export.dart';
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

    final courseCount = (repo != null && sem != null)
        ? repo.coursesOf(sem.id).length
        : 0;
    final customCount = state.customCourses.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        // 学期配置放这里而不是主设置页：它直接决定课表怎么排（第几周、
        // 一周几天、这学期到哪天结束），和课表是一体的。用户改课表相关
        // 的东西时不用在两个页面之间来回跳。
        const _SectionLabel('学期'),
        _Card(
          children: [
            _Entry(
              icon: Icons.school_outlined,
              title: '当前学期',
              subtitle: sem?.name ?? '未设置',
              onTap: () => _pickSemester(context, state),
            ),
            const _Divider(),
            _Entry(
              icon: Icons.event_available_outlined,
              title: '开学日期（第 1 周周一）',
              subtitle: sem == null ? '未设置' : _formatDate(sem.startDate),
              onTap: sem == null
                  ? null
                  : () => _pickStartDate(context, state, sem),
            ),
            const _Divider(),
            _Entry(
              icon: Icons.timelapse_rounded,
              title: '学期总周数',
              subtitle: '${sem?.totalWeeks ?? 20} 周',
              onTap: sem == null
                  ? null
                  : () => _pickTotalWeeks(context, state, sem),
            ),
            const _Divider(),
            _Entry(
              icon: Icons.today_rounded,
              title: '当前周',
              subtitle: state.manualWeek != null
                  ? '手动固定为第 ${state.manualWeek} 周'
                  : '按开学日期自动推算（第 ${state.currentWeek} 周）',
              trailing: state.manualWeek != null
                  ? TextButton(
                      onPressed: () => state.setManualWeek(null),
                      child: const Text('恢复自动', style: TextStyle(fontSize: 12)),
                    )
                  : null,
            ),
          ],
        ),

        const SizedBox(height: 20),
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
            _Entry(
              icon: Icons.free_breakfast_outlined,
              title: '空闲查询',
              subtitle: '按课程、考试和日程查找可用时间',
              onTap: () => showFreeTimePage(context),
            ),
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
            // 图片导出从「课表导入导出」面板独立出来：它只读课表、不改数据，
            // 和 .ics 导入导出不是一类操作，放在课表页设置里更容易找到。
            _Entry(
              icon: Icons.image_outlined,
              title: '导出课表图片',
              subtitle: '预览后保存或分享 PNG，可切换整学期或第 ${state.selectedWeek} 周',
              onTap: () => showTimetableImageExport(context),
            ),
          ],
        ),

        const ScheduleHistorySection(),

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
              Icon(
                Icons.info_outline_rounded,
                size: 15,
                color: AppTheme.textTertiary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '外部导入的课程只能查看，需要更正时请在来源中修改后重新导入。',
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

Future<void> _pickSemester(BuildContext context, AppState state) async {
  final semesters = state.semesters;
  if (semesters.isEmpty) return;

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 12),
            child: Text('选择学期', style: AppTheme.title.copyWith(fontSize: 16)),
          ),
          ...semesters.map((s) {
            final active = s.id == state.semester?.id;
            return ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              selected: active,
              selectedTileColor: AppTheme.accent.withValues(alpha: 0.1),
              title: Text(s.name, style: AppTheme.body.copyWith(fontSize: 14)),
              subtitle: Text(
                '第 1 周：${_formatDate(s.startDate)} · 共 ${s.totalWeeks} 周',
                style: AppTheme.caption.copyWith(fontSize: 11),
              ),
              trailing: active
                  ? Icon(Icons.check_rounded, size: 18, color: AppTheme.accent)
                  : null,
              onTap: () async {
                Navigator.of(sheetContext).pop();
                await state.setActiveSemester(s.id);
              },
            );
          }),
        ],
      ),
    ),
  );
}

Future<void> _pickStartDate(
  BuildContext context,
  AppState state,
  Semester sem,
) async {
  final picked = await showDatePicker(
    context: context,
    initialDate: sem.startDate,
    firstDate: DateTime(2015),
    lastDate: DateTime(2040),
    helpText: '选择第 1 周周一',
    builder: (context, child) => Theme(
      data: Theme.of(context).copyWith(
        datePickerTheme: DatePickerThemeData(
          backgroundColor: AppTheme.surfaceHigh,
          surfaceTintColor: Colors.transparent,
        ),
      ),
      child: child ?? const SizedBox.shrink(),
    ),
  );
  if (picked == null) return;
  // 对齐到当周周一。
  final monday = picked.subtract(Duration(days: picked.weekday - 1));
  await state.updateSemester(
    sem.copyWith(startDate: DateTime(monday.year, monday.month, monday.day)),
  );
}

Future<void> _pickTotalWeeks(
  BuildContext context,
  AppState state,
  Semester sem,
) async {
  final value = await showModalBottomSheet<int>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text('学期总周数', style: AppTheme.title.copyWith(fontSize: 16)),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final w in [16, 17, 18, 19, 20, 21, 22, 24])
                GestureDetector(
                  onTap: () => Navigator.of(sheetContext).pop(w),
                  child: Container(
                    width: 58,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: w == sem.totalWeeks
                          ? AppTheme.accent.withValues(alpha: 0.18)
                          : AppTheme.surface,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: w == sem.totalWeeks
                            ? AppTheme.accent
                            : AppTheme.outline,
                      ),
                    ),
                    child: Text(
                      '$w',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: w == sem.totalWeeks
                            ? AppTheme.accent
                            : AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );
  if (value == null) return;
  await state.updateSemester(sem.copyWith(totalWeeks: value));
}

String _formatDate(DateTime d) => '${d.year} 年 ${d.month} 月 ${d.day} 日';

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
    this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  /// null 表示这一项只展示、点不开（比如「当前周」）。
  final VoidCallback? onTap;

  /// 右侧附加控件（比如「恢复自动」按钮）。
  final Widget? trailing;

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
            if (trailing != null)
              trailing!
            else if (onTap != null)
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

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Divider(
    height: 0.5,
    thickness: 0.5,
    indent: 16,
    endIndent: 16,
    color: AppTheme.outline,
  );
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
