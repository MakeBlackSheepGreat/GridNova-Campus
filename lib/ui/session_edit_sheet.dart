/// 调课表单：把某一次课挪到别的时间/地点。
///
/// 群反馈 #22「调课设置」。教务系统的临时调课通知往往只发在班级群
/// 里，教务系统查不到，所以让用户自己记下来。
///
/// 两种范围：只调这一次（本周），或从这次起一直改。前者会把原记录
/// 的这一周摘掉、另建一条只含该周的记录；后者直接改原记录。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/campus_time.dart';
import '../data/models.dart';
import '../data/schedule_resolver.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/glass.dart';

/// 打开调课表单。
Future<void> showSessionEditSheet(
  BuildContext context, {
  required Course course,
  required CourseSession session,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _SessionEditSheet(course: course, session: session),
  );
}

class _SessionEditSheet extends StatefulWidget {
  const _SessionEditSheet({required this.course, required this.session});

  final Course course;
  final CourseSession session;

  @override
  State<_SessionEditSheet> createState() => _SessionEditSheetState();
}

class _SessionEditSheetState extends State<_SessionEditSheet> {
  late int _weekday = widget.session.weekday;
  late int _startSlot = widget.session.startSlot;
  late int _endSlot = widget.session.endSlot;
  late final TextEditingController _loc = TextEditingController(
    text: widget.session.location ?? '',
  );
  late bool _onlyThisWeek = true;
  bool _repeatWeekly = false;
  int _repeatThroughWeek = 20;
  bool _saving = false;

  @override
  void dispose() {
    _loc.dispose();
    super.dispose();
  }

  static const _dayNames = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

  Future<void> _save() async {
    if (_saving) return;
    final state = context.read<AppState>();
    final confirmed = await _confirmImpact(state);
    if (!confirmed || !mounted) return;
    setState(() => _saving = true);
    final loc = _loc.text.trim();
    await state.adjustSession(
      session: widget.session,
      week: state.selectedWeek,
      onlyThisWeek: _onlyThisWeek,
      weekday: _weekday,
      startSlot: _startSlot,
      endSlot: _endSlot,
      repeatThroughWeek: _repeatWeekly ? _repeatThroughWeek : null,
      location: loc.isEmpty ? null : loc,
    );
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<bool> _confirmImpact(AppState state) async {
    final repo = state.repository;
    final semester = state.semester;
    if (repo == null || semester == null) return false;
    final week = state.selectedWeek;
    final sourceKey =
        parseAdjustment(widget.session.adjustedFrom)?.source ??
        widget.session.slotKey;
    final originals = repo
        .sessionsOf(semester.id)
        .where(
          (item) => item.adjustedFrom == null && item.slotKey == sourceKey,
        );
    final weeks = <int>{};
    if (_repeatWeekly) {
      for (var current = week; current <= _repeatThroughWeek; current++) {
        weeks.add(current);
      }
    } else if (_onlyThisWeek) {
      weeks.add(week);
    } else {
      for (var current = week; current <= semester.totalWeeks; current++) {
        if (originals.any((item) => item.inWeek(current))) weeks.add(current);
      }
    }
    if (weeks.isEmpty) return false;
    final dates = [
      for (final current in weeks) semester.dateOf(current, _weekday),
    ];
    final clashes = <String>{};
    for (final current in weeks) {
      for (final session in repo.sessionsAt(semester.id, current, _weekday)) {
        if (session.slotKey == sourceKey) continue;
        if (session.startSlot <= _endSlot && _startSlot <= session.endSlot) {
          clashes.add(repo.courseById(session.courseId)?.name ?? '其他课程');
        }
      }
    }
    final proceed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认调课范围'),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('将调整 ${weeks.length} 周，目标节次为第 $_startSlot–$_endSlot 节。'),
                const SizedBox(height: 8),
                for (var i = 0; i < weeks.length; i++)
                  Text('第 ${weeks.elementAt(i)} 周 · ${_formatDate(dates[i])}'),
                if (clashes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('发现课程冲突：${clashes.join('、')}'),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('返回修改'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认保存'),
          ),
        ],
      ),
    );
    return proceed == true;
  }

  String _formatDate(DateTime date) =>
      '${date.month}/${date.day} 周${'一二三四五六日'[date.weekday - 1]}';

  Future<void> _showHistory() async {
    final state = context.read<AppState>();
    final history = state.adjustmentHistoryFor(widget.session);
    if (history.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('这门课还没有可恢复的调课修改记录')));
      return;
    }
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('调课修改历史'),
        content: SizedBox(
          width: 380,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final entry in history)
                ListTile(
                  title: Text(_formatHistory(entry.changedAt)),
                  subtitle: Text(
                    entry.previousAdjustments
                        .map(
                          (item) =>
                              '周${_dayNames[item.weekday - 1]} 第${item.startSlot}-${item.endSlot}节',
                        )
                        .join('、'),
                  ),
                  trailing: const Icon(Icons.restore_rounded),
                  onTap: () => Navigator.pop(context, entry.id),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('恢复这次修改前的调课？'),
        content: const Text('当前调课将被替换，已有课程提醒和系统日历导出会同步更新。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('恢复'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final restored = await state.restoreAdjustmentHistory(selected);
    if (restored && mounted) Navigator.of(context).pop();
  }

  String _formatHistory(DateTime date) =>
      '${date.year}/${date.month}/${date.day} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final schedule = state.schedule;
    final week = state.selectedWeek;
    final oldRange = schedule.rangeOf(
      widget.session.startSlot,
      widget.session.endSlot,
    );
    final newRange = schedule.rangeOf(_startSlot, _endSlot);
    final oldDay = _dayNames[widget.session.weekday - 1];

    // 高度上限交给 GlassSheet：键盘避让它自己会做，这里只负责告诉
    // 它最多能占多高。之前把键盘高度加进 padding，等于把「可用高度」
    // 和「内容高度」混在一起算，弹窗反而更容易顶出屏幕。
    final mq = MediaQuery.of(context);
    return GlassSheet(
      maxHeight: mq.size.height - mq.padding.top - 24,
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      child: SingleChildScrollView(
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
            const SizedBox(height: 16),
            Text('调课', style: AppTheme.title.copyWith(fontSize: 17)),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _showHistory,
                icon: const Icon(Icons.history_rounded, size: 17),
                label: const Text('修改历史'),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.course.name} · 第 $week 周 $oldDay $oldRange',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.caption.copyWith(
                fontSize: 11.5,
                height: 1.5,
                color: AppTheme.textTertiary,
              ),
            ),
            const SizedBox(height: 18),

            const _Label('影响范围'),
            Row(
              children: [
                Expanded(
                  child: _Pill(
                    label: '只调这一次',
                    sub: '第 $week 周',
                    active: _onlyThisWeek,
                    onTap: () => setState(() {
                      _onlyThisWeek = true;
                      _repeatWeekly = false;
                    }),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Pill(
                    label: '从这次起一直改',
                    sub: '保留原上课周次',
                    active: !_onlyThisWeek,
                    onTap: () => setState(() {
                      _onlyThisWeek = false;
                      _repeatWeekly = false;
                    }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _Pill(
              label: '每周新增到指定周',
              sub: '适合固定调课或补课安排',
              active: _repeatWeekly,
              onTap: () => setState(() {
                _repeatWeekly = !_repeatWeekly;
                _onlyThisWeek = !_repeatWeekly;
              }),
            ),
            if (_repeatWeekly) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const Expanded(child: _Label('重复到第几周')),
                  DropdownButton<int>(
                    value: _repeatThroughWeek.clamp(week, state.totalWeeks),
                    items: [
                      for (var value = week; value <= state.totalWeeks; value++)
                        DropdownMenuItem(
                          value: value,
                          child: Text('第 $value 周'),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _repeatThroughWeek = value);
                      }
                    },
                  ),
                ],
              ),
            ],
            const SizedBox(height: 18),

            const _Label('改到哪一天'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var d = 1; d <= 7; d++)
                  _DayChip(
                    label: _dayNames[d - 1],
                    active: _weekday == d,
                    onTap: () => setState(() => _weekday = d),
                  ),
              ],
            ),
            const SizedBox(height: 18),

            const _Label('节次'),
            Row(
              children: [
                Expanded(
                  child: _SlotDropdown(
                    value: _startSlot,
                    count: schedule.slotCount,
                    schedule: schedule,
                    onChanged: (v) => setState(() {
                      _startSlot = v;
                      if (_endSlot < v) _endSlot = v;
                    }),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    '至',
                    style: AppTheme.caption.copyWith(fontSize: 12),
                  ),
                ),
                Expanded(
                  child: _SlotDropdown(
                    value: _endSlot,
                    count: schedule.slotCount,
                    schedule: schedule,
                    minValue: _startSlot,
                    onChanged: (v) => setState(() => _endSlot = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              newRange,
              style: AppTheme.caption.copyWith(
                fontSize: 11,
                color: AppTheme.textTertiary,
              ),
            ),
            const SizedBox(height: 18),

            const _Label('地点'),
            TextField(
              controller: _loc,
              scrollPadding: const EdgeInsets.only(bottom: 92),
              style: AppTheme.body.copyWith(fontSize: 13),
              decoration: InputDecoration(
                isDense: true,
                hintText: '留空表示不变',
                hintStyle: AppTheme.caption.copyWith(
                  fontSize: 12,
                  color: AppTheme.textTertiary,
                ),
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceContainer,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: AppTheme.outline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: AppTheme.outline),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: AppTheme.accent),
                ),
              ),
            ),
            const SizedBox(height: 22),

            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  backgroundColor: AppTheme.accent,
                ),
                child: Text(_saving ? '保存中…' : '保存'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 2),
      child: Text(
        text,
        style: AppTheme.caption.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppTheme.textTertiary,
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.sub,
    required this.active,
    required this.onTap,
  });
  final String label;
  final String sub;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: active
              ? AppTheme.accent.withValues(alpha: 0.14)
              : Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: active ? AppTheme.accent : AppTheme.outline,
            width: active ? 1.4 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: AppTheme.body.copyWith(
                fontSize: 12.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                color: active ? AppTheme.accent : AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              sub,
              style: AppTheme.caption.copyWith(
                fontSize: 10,
                color: AppTheme.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.label,
    required this.active,
    required this.onTap,
  });
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: active ? AppTheme.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: active ? AppTheme.accent : AppTheme.outline,
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: AppTheme.caption.copyWith(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? Colors.white : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _SlotDropdown extends StatelessWidget {
  const _SlotDropdown({
    required this.value,
    required this.count,
    required this.schedule,
    required this.onChanged,
    this.minValue = 1,
  });
  final int value;
  final int count;
  final Schedule schedule;
  final ValueChanged<int> onChanged;
  final int minValue;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.outline),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: value,
          isExpanded: true,
          dropdownColor: Theme.of(context).colorScheme.surfaceContainer,
          style: AppTheme.body.copyWith(fontSize: 12.5),
          items: [
            for (var i = minValue; i <= count; i++)
              DropdownMenuItem(
                value: i,
                child: Text(
                  '第 $i 节  ${schedule.slotAt(i).start}',
                  style: AppTheme.body.copyWith(fontSize: 12.5),
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}
