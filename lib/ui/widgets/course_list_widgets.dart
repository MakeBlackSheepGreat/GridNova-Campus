part of 'course_list_page.dart';

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(kCardRadius),
      child: Container(
        // 与 kTilePadding 同值，四边等距。
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppTheme.accent.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(kCardRadius),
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
                    '自行添加补课、旁听或个人安排',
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

/// 一门课的行项。
///
/// 尺寸契约与 [SettingsTile] 一致（40 图标座 / 16-14 内边距 / 标题 16 w500
/// h1.35 / 副标题 12.5 h1.45 78% / chevron 24），仅图标座用课程色；
/// 不用 [SettingsTile] 本体是因为它的图标座色调按 icon.codePoint 散列，
/// 会丢掉课程色（colorSeed 是数据，不是主题色）。
class _CourseRow extends StatelessWidget {
  const _CourseRow({required this.course, required this.semester});

  final Course course;
  final Semester semester;

  bool get _isCustom => course.provenance?.sourceId == 'custom';

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    final scheme = Theme.of(context).colorScheme;
    final tone = colorForSeed(course.colorSeed);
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
        padding: kTilePadding,
        child: Row(
          children: [
            // 课程色图标座：与 SettingsIconBadge 同尺寸（40）。
            Container(
              width: kIconBadgeSize,
              height: kIconBadgeSize,
              decoration: BoxDecoration(
                color: tone.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(Icons.menu_book_rounded, size: 20, color: tone),
            ),
            const SizedBox(width: 14),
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
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            height: 1.35,
                          ),
                        ),
                      ),
                      if (_isCustom) ...[
                        // 装饰角标与课名之间至少 8 的空隙。
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppTheme.accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(kDecorRadius),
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
                      fontSize: 12.5,
                      height: 1.45,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.78),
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
                size: 18,
                color: AppTheme.textTertiary,
              ),
            Icon(
              Icons.chevron_right_rounded,
              size: 24,
              color: AppTheme.textTertiary,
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
///
/// 外壳统一 [GlassSheet]（24 圆角 + 手势条避让），内容可滚动：
/// 时段多的课程一行行排下去，之前不可滚的 Column 会直接溢出。
class _CourseDetail extends StatelessWidget {
  const _CourseDetail({required this.course, required this.sessions});

  final Course course;
  final List<CourseSession> sessions;

  @override
  Widget build(BuildContext context) {
    final isCustom = course.provenance?.sourceId == 'custom';
    final tone = colorForSeed(course.colorSeed);

    return GlassSheet(
      maxHeight: sheetMaxHeight(context),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SheetHandle(),
            const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: tone,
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
            SheetInfoBlock(
              rows: [
                if (course.teacher != null && course.teacher!.isNotEmpty)
                  (Icons.person_outline_rounded, '教师', course.teacher!),
                if (course.credit != null)
                  (Icons.workspace_premium_outlined, '学分', '${course.credit}'),
                if (course.courseType != null && course.courseType!.isNotEmpty)
                  (Icons.category_outlined, '性质', course.courseType!),
                if (sessions.isNotEmpty)
                  (Icons.schedule_rounded, '时段', _sessionsText()),
              ],
            ),
            const SizedBox(height: 12),
            SheetHint(
              icon: isCustom ? Icons.edit_outlined : Icons.lock_outline_rounded,
              text: isCustom
                  ? '这是自定义课程，可以在列表中删除。'
                  : '这门课来自外部导入或同步，只能查看。'
                        '如需更正，请在来源中修改后重新导入。',
            ),
          ],
        ),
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
