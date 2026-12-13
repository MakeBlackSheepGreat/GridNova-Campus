/// 课程详情底部弹窗：从课表格子点进来的第一落点。
///
/// 这里承担"以课表为中心辐射其他信息"的职责：一门课的教师、地点、周次规律、
/// 本学期还有哪几节，都在这里一次说清，不必再跳页面。
library;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/campus_time.dart';
import '../../data/models.dart';
import '../theme.dart';
import 'empty_state.dart';

Uri campusMapUri(String location) => Uri.https('uri.amap.com', '/search', {
  'keyword': '西南科技大学 $location',
  'city': '绵阳',
});

class CourseDetailSheet extends StatelessWidget {
  const CourseDetailSheet({
    super.key,
    required this.course,
    required this.session,
    required this.schedule,
    required this.week,
    required this.semester,
    required this.otherSessions,
    required this.onShowOtherWeek,
    this.onAdjust,
    this.onCancelAdjust,
    this.originHint,
    this.displayName,
    this.onEditAlias,
  });

  final Course course;
  final CourseSession session;
  final Schedule schedule;
  final int week;
  final Semester? semester;
  final List<CourseSession> otherSessions;
  final ValueChanged<int> onShowOtherWeek;

  /// 点「调课」。为 null 时不显示这个入口。
  final VoidCallback? onAdjust;

  /// 撤销这次调课。只有当前格子是调课记录时才有值。
  final VoidCallback? onCancelAdjust;

  /// 「这节是从哪调来的」文案，例如「原为周三第 3-4 节」。
  ///
  /// 调课记录和原记录长得一模一样，不标出来用户会以为教务系统
  /// 就是这么排的，改回去过之后也很难确认自己改对了没有。
  final String? originHint;
  final String? displayName;
  final VoidCallback? onEditAlias;

  static const _weekdayNames = ['一', '二', '三', '四', '五', '六', '日'];

  @override
  Widget build(BuildContext context) {
    final base = colorForSeed(course.colorSeed);
    final colors = CourseColors(base);
    final activeThisWeek = session.inWeek(week);

    // 本次课的具体内容：优先用 session 上的（实验项目），
    // 其次回退到课程级备注。
    final topicText = session.topic ?? course.remark;
    final topic = (topicText == null || topicText.trim().isEmpty)
        ? null
        : topicText.trim();

    // 本周之后最近一次上课的周次。
    final futureWeeks = session.weeks.where((w) => w > week).toList()..sort();
    final nextWeek = futureWeeks.isEmpty ? null : futureWeeks.first;

    return DraggableScrollableSheet(
      initialChildSize: 0.62,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, controller) {
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            border: Border.all(color: AppTheme.outline, width: 0.5),
          ),
          child: ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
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
              const SizedBox(height: 20),

              // 标题区
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: colors.soft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colors.border),
                    ),
                    child: Icon(
                      Icons.menu_book_rounded,
                      size: 20,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                displayName?.trim().isNotEmpty == true
                                    ? displayName!.trim()
                                    : course.name,
                                style: AppTheme.title.copyWith(
                                  fontSize: 19,
                                  height: 1.3,
                                ),
                              ),
                            ),
                            if (onEditAlias != null)
                              IconButton(
                                tooltip: '设置课表简称',
                                visualDensity: VisualDensity.compact,
                                onPressed: onEditAlias,
                                icon: const Icon(Icons.edit_outlined, size: 18),
                              ),
                          ],
                        ),
                        if (displayName?.trim().isNotEmpty == true &&
                            displayName!.trim() != course.name.trim())
                          Text('教务名称：${course.name}', style: AppTheme.caption),
                        // 实验课：课程名下面单独一行显示本次的实验项目。
                        // 同一个「大学物理实验A1」每周做不同实验，只看课程名分不清。
                        if (topic != null) ...[
                          const SizedBox(height: 7),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: colors.soft,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: colors.border),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.science_outlined,
                                  size: 13,
                                  color: colors.text,
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    topic,
                                    style: AppTheme.caption.copyWith(
                                      fontSize: 12,
                                      height: 1.5,
                                      color: colors.text,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            if (course.courseType != null &&
                                course.courseType!.isNotEmpty)
                              _Tag(text: course.courseType!, color: base),
                            if (course.credit != null) ...[
                              const SizedBox(width: 6),
                              _Tag(
                                text: '${_fmt(course.credit!)} 学分',
                                color: AppTheme.textSecondary,
                              ),
                            ],
                            if (!activeThisWeek) ...[
                              const SizedBox(width: 6),
                              _Tag(text: '本周不上', color: AppTheme.textTertiary),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 22),

              _DetailBlock(
                mapLocation: session.location,
                rows: [
                  (
                    Icons.schedule_rounded,
                    '时间',
                    '周${_weekdayNames[session.weekday - 1]} 第 ${session.startSlot}'
                        '${session.endSlot > session.startSlot ? "-${session.endSlot}" : ""} 节'
                        ' · ${schedule.rangeOf(session.startSlot, session.endSlot)}',
                  ),
                  if (topic != null) (Icons.science_outlined, '内容', topic),
                  if (session.location != null && session.location!.isNotEmpty)
                    (Icons.place_outlined, '地点', session.location!),
                  if (session.teacher != null && session.teacher!.isNotEmpty)
                    (Icons.person_outline_rounded, '教师', session.teacher!),
                  (
                    Icons.date_range_rounded,
                    '周次',
                    '${describeWeeks(session.weeks)}（共 ${session.weeks.length} 周课）',
                  ),
                  if (course.code != null && course.code!.isNotEmpty)
                    (Icons.tag_rounded, '课程号', course.code!),
                ],
              ),

              if (semester != null) ...[
                const SizedBox(height: 12),
                _DateHint(
                  semester: semester!,
                  session: session,
                  week: week,
                  nextWeek: nextWeek,
                  onJump: onShowOtherWeek,
                ),
              ],
              // 调课入口。
              //
              // 放在「本节课日期」之后、「其他时段」之前：
              //
              // 1. 点开一格课是用户最自然的动作，调课属于「针对这一格」
              //    的操作，不该要求用户先知道有长按；
              // 2. 排在前面是因为「其他时段」可能有五六条，调课按钮
              //    压在它们后面就得滚到底才看得见——越常用的操作
              //    越不该藏在长列表尾巴上。
              // 调课来源提示：白纸黑字写清楚这节不是教务排的。
              if (originHint != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.warning.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: AppTheme.warning.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.swap_horiz_rounded,
                        size: 15,
                        color: AppTheme.warning,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          originHint!,
                          style: AppTheme.caption.copyWith(
                            fontSize: 11,
                            height: 1.35,
                            color: AppTheme.warning,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              if (onAdjust != null) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: onAdjust,
                    icon: const Icon(Icons.edit_calendar_rounded, size: 17),
                    label: Text(
                      session.adjustedFrom == null ? '调课（只改这一次）' : '修改这次调课',
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                  ),
                ),
                if (onCancelAdjust != null)
                  Center(
                    child: TextButton(
                      onPressed: onCancelAdjust,
                      child: const Text('撤销调课，恢复原时间'),
                    ),
                  ),
              ],

              if (otherSessions.isNotEmpty) ...[
                const SectionLabel('这门课的其他时段'),
                ...otherSessions.map(
                  (s) => _OtherSessionRow(
                    session: s,
                    schedule: schedule,
                    color: base,
                    active: s.inWeek(week),
                  ),
                ),
              ],

              const SizedBox(height: 12),
              Text(
                '数据来自本地同步，可能与教务系统存在时间差',
                textAlign: TextAlign.center,
                style: AppTheme.caption.copyWith(
                  color: AppTheme.textTertiary,
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  /// 把周次集合描述成人类可读的规律（含单双周识别）。
  static String describeWeeks(Set<int> weeks) {
    if (weeks.isEmpty) return '未标注';
    final sorted = weeks.toList()..sort();
    if (sorted.length == 1) return '第 ${sorted.first} 周';

    // 连续区间。
    final ranges = <String>[];
    var start = sorted.first;
    var prev = sorted.first;
    for (var i = 1; i < sorted.length; i++) {
      final w = sorted[i];
      if (w == prev + 1) {
        prev = w;
        continue;
      }
      ranges.add(start == prev ? '$start' : '$start-$prev');
      start = w;
      prev = w;
    }
    ranges.add(start == prev ? '$start' : '$start-$prev');

    // 单双周识别。
    final isAllOdd = sorted.every((w) => w.isOdd);
    final isAllEven = sorted.every((w) => w.isEven);
    final suffix = isAllOdd && sorted.length > 2
        ? '（单周）'
        : (isAllEven && sorted.length > 2 ? '（双周）' : '');
    return '第 ${ranges.join('、')} 周$suffix';
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _DetailBlock extends StatelessWidget {
  const _DetailBlock({required this.rows, this.mapLocation});

  final List<(IconData, String, String)> rows;
  final String? mapLocation;

  Future<void> _openMap(BuildContext context, String location) async {
    final uri = campusMapUri(location);
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (opened || !context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('无法打开地图，地点信息保留为：$location')));
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('无法打开地图，地点信息保留为：$location')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(
        children: rows
            .map(
              (r) => InfoRow(
                icon: r.$1,
                label: r.$2,
                value: r.$3,
                dense: true,
                onTap: r.$2 == '地点' && mapLocation?.isNotEmpty == true
                    ? () => _openMap(context, mapLocation!)
                    : null,
              ),
            )
            .toList(),
      ),
    );
  }
}

class _DateHint extends StatelessWidget {
  const _DateHint({
    required this.semester,
    required this.session,
    required this.week,
    required this.nextWeek,
    required this.onJump,
  });

  final Semester semester;
  final CourseSession session;
  final int week;
  final int? nextWeek;
  final ValueChanged<int> onJump;

  @override
  Widget build(BuildContext context) {
    if (!session.inWeek(week)) {
      if (nextWeek == null) {
        return const SizedBox.shrink();
      }
      final date = semester.dateOf(nextWeek!, session.weekday);
      return _Banner(
        icon: Icons.info_outline_rounded,
        color: AppTheme.warning,
        text:
            '本周（第 $week 周）没有这节课，下次上课在第 $nextWeek 周 ${date.month}月${date.day}日',
        action: '跳到第 $nextWeek 周',
        onAction: () => onJump(nextWeek!),
      );
    }
    final date = semester.dateOf(week, session.weekday);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        '本节课日期：${date.year}年${date.month}月${date.day}日',
        style: AppTheme.caption.copyWith(
          color: AppTheme.textTertiary,
          fontSize: 11,
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.color,
    required this.text,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final Color color;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.24)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: AppTheme.caption.copyWith(color: color, height: 1.5),
            ),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                action!,
                style: TextStyle(fontSize: 11, color: color),
              ),
            ),
        ],
      ),
    );
  }
}

class _OtherSessionRow extends StatelessWidget {
  const _OtherSessionRow({
    required this.session,
    required this.schedule,
    required this.color,
    required this.active,
  });

  final CourseSession session;
  final Schedule schedule;
  final Color color;
  final bool active;

  static const _names = ['一', '二', '三', '四', '五', '六', '日'];

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 26,
            decoration: BoxDecoration(
              color: active ? color : color.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '周${_names[session.weekday - 1]} · 第 ${session.startSlot}'
                  '${session.endSlot > session.startSlot ? "-${session.endSlot}" : ""} 节',
                  style: AppTheme.body.copyWith(fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    schedule.rangeOf(session.startSlot, session.endSlot),
                    if (session.location != null &&
                        session.location!.isNotEmpty)
                      session.location!,
                    if (session.teacher != null && session.teacher!.isNotEmpty)
                      session.teacher!,
                  ].join(' · '),
                  style: AppTheme.caption.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
          if (active)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '本周',
                style: TextStyle(
                  fontSize: 9.5,
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
