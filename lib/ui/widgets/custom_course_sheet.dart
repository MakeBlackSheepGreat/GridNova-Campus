/// 自定义课程编辑弹窗。
///
/// 用于添加教务系统里没有的课程（补课、旁听、个人安排）。
/// 添加后与同步来的课程一起显示在课表上，但标为「自定义」，
/// 且不会被任何一次同步清掉。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/swust_time.dart';
import '../state/app_state.dart';
import '../theme.dart';

/// 打开「添加自定义课程」弹窗。返回 true 表示已添加。
Future<bool?> showCustomCourseSheet(BuildContext context) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _CustomCourseSheet(),
  );
}

class _CustomCourseSheet extends StatefulWidget {
  const _CustomCourseSheet();

  @override
  State<_CustomCourseSheet> createState() => _CustomCourseSheetState();
}

class _CustomCourseSheetState extends State<_CustomCourseSheet> {
  final _name = TextEditingController();
  final _teacher = TextEditingController();
  final _location = TextEditingController();

  int _weekday = 1;
  int _startSlot = 1;
  int _endSlot = 2;

  /// 上课周次范围（含两端）。null 表示用默认（第 1 周 / 最后一周）。
  int? _weekFrom = 1;
  int? _weekTo;

  @override
  void dispose() {
    _name.dispose();
    _teacher.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      _toast('请填写课程名称');
      return;
    }
    if (_endSlot < _startSlot) {
      _toast('结束节次不能早于开始节次');
      return;
    }

    final state = context.read<AppState>();
    final ok = await state.addCustomCourse(
      name: name,
      teacher: _teacher.text,
      location: _location.text,
      weekday: _weekday,
      startSlot: _startSlot,
      endSlot: _endSlot,
      weeks: _buildWeeks(state.totalWeeks),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      _toast('添加失败，请确认已选择学期');
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final schedule = state.schedule;
    final totalWeeks = state.totalWeeks;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceHigh,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: EdgeInsets.fromLTRB(20, 10, 20, 24 + bottom),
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
            Text('添加自定义课程', style: AppTheme.title.copyWith(fontSize: 18)),
            const SizedBox(height: 4),
            Text(
              '教务系统里没有的课（补课、旁听、个人安排）可以手动加。'
              '同步不会删掉它们。',
              style: AppTheme.caption.copyWith(
                fontSize: 11,
                height: 1.6,
                color: AppTheme.textTertiary,
              ),
            ),
            const SizedBox(height: 18),

            _Field(controller: _name, label: '课程名称', hint: '必填'),
            const SizedBox(height: 12),
            _Field(controller: _teacher, label: '任课教师', hint: '选填'),
            const SizedBox(height: 12),
            _Field(controller: _location, label: '上课地点', hint: '选填，如 东9 3-48'),
            const SizedBox(height: 18),

            // 星期
            _Label('星期'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (var d = 1; d <= 7; d++)
                  _Chip(
                    label: const ['一', '二', '三', '四', '五', '六', '日'][d - 1],
                    selected: _weekday == d,
                    onTap: () => setState(() => _weekday = d),
                  ),
              ],
            ),
            const SizedBox(height: 18),

            // 节次
            _Label('节次'),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _SlotPicker(
                    label: '开始',
                    value: _startSlot,
                    maxSlot: schedule.slotCount,
                    onChanged: (v) => setState(() {
                      _startSlot = v;
                      if (_endSlot < v) _endSlot = v;
                    }),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SlotPicker(
                    label: '结束',
                    value: _endSlot,
                    minSlot: _startSlot,
                    maxSlot: schedule.slotCount,
                    onChanged: (v) => setState(() => _endSlot = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              _rangeHint(schedule),
              style: AppTheme.caption.copyWith(
                fontSize: 11,
                color: AppTheme.textTertiary,
              ),
            ),

            const SizedBox(height: 18),

            // 周次
            Row(
              children: [
                _Label('上课周次'),
                const Spacer(),
                Text(
                  _weekHint(totalWeeks),
                  style: AppTheme.caption.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _SlotPicker(
                    label: '从',
                    value: _weekFrom ?? 1,
                    maxSlot: totalWeeks,
                    onChanged: (v) => setState(() {
                      _weekFrom = v;
                      if ((_weekTo ?? totalWeeks) < v) {
                        _weekTo = v;
                      }
                    }),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SlotPicker(
                    label: '到',
                    value: _weekTo ?? totalWeeks,
                    minSlot: _weekFrom ?? 1,
                    maxSlot: totalWeeks,
                    onChanged: (v) => setState(() => _weekTo = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '默认值表示每周都有',
              style: AppTheme.caption.copyWith(
                fontSize: 10.5,
                color: AppTheme.textTertiary,
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 46),
                    ),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: _submit,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 46),
                    ),
                    child: const Text('添加'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 由范围生成周次集合。
  ///
  /// 空集合表示「每周都有」（inWeek 对空集合返回 true）。
  Set<int> _buildWeeks(int totalWeeks) {
    final from = _weekFrom ?? 1;
    final to = _weekTo ?? totalWeeks;
    if (from <= 1 && to >= totalWeeks) return const {};
    return {for (var w = from; w <= to && w <= totalWeeks; w++) w};
  }

  /// 周次的展示文本。
  String _weekHint(int totalWeeks) {
    final from = _weekFrom ?? 1;
    final to = _weekTo ?? totalWeeks;
    if (from <= 1 && to >= totalWeeks) return '每周';
    if (from == to) return '第 $from 周';
    return '第 $from - $to 周';
  }
  /// 把选中的节次换算成时间范围，让用户确认没选错。
  String _rangeHint(Schedule schedule) {
    final a = schedule.slotAt(_startSlot);
    final b = schedule.slotAt(_endSlot);
    return '${a.start} - ${b.end}（第 $_startSlot-$_endSlot 节）';
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTheme.caption.copyWith(
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        color: AppTheme.textTertiary,
        letterSpacing: 0.3,
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.hint,
  });

  final TextEditingController controller;
  final String label;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      style: AppTheme.body.copyWith(fontSize: 14),
      decoration: InputDecoration(
        isDense: true,
        labelText: label,
        hintText: hint,
        labelStyle: AppTheme.caption.copyWith(fontSize: 12.5),
        hintStyle: AppTheme.caption.copyWith(
          fontSize: 12.5,
          color: AppTheme.textTertiary.withValues(alpha: 0.6),
        ),
        filled: true,
        fillColor: AppTheme.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide(color: AppTheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide(color: AppTheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide(color: AppTheme.accent),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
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
        width: 40,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppTheme.accent : AppTheme.surface,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: selected ? AppTheme.accent : AppTheme.outline,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
            color: selected ? Colors.white : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _SlotPicker extends StatelessWidget {
  const _SlotPicker({
    required this.label,
    required this.value,
    required this.onChanged,
    required this.maxSlot,
    this.minSlot = 1,
  });

  final String label;
  final int value;
  final int minSlot;
  final int maxSlot;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(label, style: AppTheme.caption.copyWith(fontSize: 12)),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 40,
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppTheme.outline),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _StepButton(
                  icon: Icons.remove_rounded,
                  onTap: value > minSlot
                      ? () {
                          HapticFeedback.selectionClick();
                          onChanged(value - 1);
                        }
                      : null,
                ),
                Text(
                  '$value',
                  style: AppTheme.body.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                _StepButton(
                  icon: Icons.add_rounded,
                  onTap: value < maxSlot
                      ? () {
                          HapticFeedback.selectionClick();
                          onChanged(value + 1);
                        }
                      : null,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 36,
        height: 40,
        child: Icon(
          icon,
          size: 17,
          color: onTap == null
              ? AppTheme.textTertiary.withValues(alpha: 0.35)
              : AppTheme.textSecondary,
        ),
      ),
    );
  }
}

/// 打开「管理自定义课程」弹窗：列出当前学期的自定义课程，可删除。
Future<void> showCustomCourseManager(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _CustomCourseManager(),
  );
}

class _CustomCourseManager extends StatelessWidget {
  const _CustomCourseManager();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final courses = state.customCourses;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceHigh,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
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
          Text('自定义课程', style: AppTheme.title.copyWith(fontSize: 18)),
          const SizedBox(height: 12),
          if (courses.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  '这个学期还没有自定义课程',
                  style: AppTheme.caption.copyWith(color: AppTheme.textTertiary),
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: courses.length,
                separatorBuilder: (context, index) => Divider(
                  height: 1,
                  color: AppTheme.outline.withValues(alpha: 0.5),
                ),
                itemBuilder: (context, i) {
                  final c = courses[i];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      c.name,
                      style: AppTheme.body.copyWith(fontSize: 14),
                    ),
                    subtitle: c.teacher == null
                        ? null
                        : Text(
                            c.teacher!,
                            style: AppTheme.caption.copyWith(fontSize: 11),
                          ),
                    trailing: IconButton(
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 19,
                        color: AppTheme.danger,
                      ),
                      onPressed: () async {
                        final ok = await state.removeCustomCourse(c.id);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(SnackBar(
                            content: Text(ok ? '已删除「${c.name}」' : '删除失败'),
                          ));
                      },
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
