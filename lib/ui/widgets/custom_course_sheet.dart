/// 自定义课程编辑弹窗。
///
/// 用于添加教务系统里没有的课程（补课、旁听、个人安排）。
/// 添加后与同步来的课程一起显示在课表上，但标为「自定义」，
/// 且不会被任何一次同步清掉。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/campus_time.dart';
import '../state/app_state.dart';
import 'glass.dart';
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

  /// 选中的周次。可以任意勾选，不必连续——
  /// 现实里很多课是「上几周停几周」。
  Set<int> _weeks = {};
  bool _weeksReady = false;

  @override
  void initState() {
    super.initState();
    // 默认全选。用户不想要某些周再点掉即可。
    // 用 postFrame 是因为 initState 里还拿不到 Provider 的 context。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _weeksReady) return;
      final total = context.read<AppState>().totalWeeks;
      if (total > 0) {
        setState(() {
          _weeks = {for (var w = 1; w <= total; w++) w};
          _weeksReady = true;
        });
      }
    });
  }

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
    if (_weeks.isEmpty) {
      _toast('请至少选择一个上课周次');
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
      weeks: _weeks,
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

    // 同 session_edit_sheet：限高交给 GlassSheet，键盘避让它自己做。
    final mq = MediaQuery.of(context);
    return GlassSheet(
      maxHeight: mq.size.height - mq.padding.top - 24,
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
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

            // 节次：直接点选，起止两格
            _Label('节次'),
            const SizedBox(height: 8),
            _SlotRangePicker(
              slotCount: schedule.slotCount,
              start: _startSlot,
              end: _endSlot,
              onChanged: (a, b) => setState(() {
                _startSlot = a;
                _endSlot = b;
              }),
            ),
            const SizedBox(height: 8),
            Text(
              _rangeHint(schedule),
              style: AppTheme.caption.copyWith(
                fontSize: 11,
                color: AppTheme.textTertiary,
              ),
            ),

            const SizedBox(height: 18),

            // 周次：可以任意勾选，不必连续。
            //
            // 现实里很多课是「上几周停几周」，比如 1-8 周上课、
            // 9-10 周实习、11-16 周继续。用「从…到…」表达不了，
            // 所以做成一个个可点的格子。
            Row(
              children: [
                _Label('上课周次'),
                const Spacer(),
                GestureDetector(
                  onTap: () => setState(() {
                    _weeks = _weeks.length == totalWeeks
                        ? <int>{}
                        : {for (var w = 1; w <= totalWeeks; w++) w};
                  }),
                  child: Text(
                    _weeks.length == totalWeeks ? '清空' : '全选',
                    style: AppTheme.caption.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.accent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _WeekPicker(
              totalWeeks: totalWeeks,
              selected: _weeks,
              onToggle: (w) => setState(() {
                if (!_weeks.add(w)) _weeks.remove(w);
              }),
            ),
            const SizedBox(height: 8),
            Text(
              _weekHint(totalWeeks),
              style: AppTheme.caption.copyWith(
                fontSize: 10.5,
                color: _weeks.isEmpty
                    ? AppTheme.warning
                    : AppTheme.textTertiary,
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

  /// 周次的展示文本。
  String _weekHint(int totalWeeks) {
    if (_weeks.isEmpty) return '请至少选一周';
    if (_weeks.length == totalWeeks) return '每周都有（共 $totalWeeks 周）';
    final sorted = _weeks.toList()..sort();
    if (sorted.length <= 8) {
      return '第 ${sorted.join('、')} 周';
    }
    return '已选 ${sorted.length} 周（${sorted.first}~${sorted.last} 之间）';
  }

  /// 把选中的节次换算成时间范围，让用户确认没选错。
  String _rangeHint(Schedule schedule) {
    final a = schedule.slotAt(_startSlot);
    final b = schedule.slotAt(_endSlot);
    return '${a.start} - ${b.end}（第 $_startSlot-$_endSlot 节）';
  }
}

/// 节次选择：点开始和结束两格，中间自动连起来。
class _SlotRangePicker extends StatelessWidget {
  const _SlotRangePicker({
    required this.slotCount,
    required this.start,
    required this.end,
    required this.onChanged,
  });

  final int slotCount;
  final int start;
  final int end;
  final void Function(int start, int end) onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var i = 1; i <= slotCount; i++)
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              // 点在已选范围内：重设起点；点在范围外：扩展范围
              if (i < start) {
                onChanged(i, end);
              } else if (i > end) {
                onChanged(start, i);
              } else if (i == start && i != end) {
                onChanged(i + 1, end);
              } else if (i == end && i != start) {
                onChanged(start, i - 1);
              } else {
                onChanged(i, i);
              }
            },
            child: Container(
              width: 38,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: i >= start && i <= end
                    ? AppTheme.accent
                    : AppTheme.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: i >= start && i <= end
                      ? AppTheme.accent
                      : AppTheme.outline,
                ),
              ),
              child: Text(
                '$i',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: i >= start && i <= end
                      ? FontWeight.w700
                      : FontWeight.w400,
                  color: i >= start && i <= end
                      ? Colors.white
                      : AppTheme.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 周次选择：一格一周，可任意勾选，不要求连续。
class _WeekPicker extends StatelessWidget {
  const _WeekPicker({
    required this.totalWeeks,
    required this.selected,
    required this.onToggle,
  });

  final int totalWeeks;
  final Set<int> selected;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 5,
      runSpacing: 5,
      children: [
        for (var w = 1; w <= totalWeeks; w++)
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              onToggle(w);
            },
            child: Container(
              width: 34,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected.contains(w)
                    ? AppTheme.accent
                    : AppTheme.surface,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: selected.contains(w)
                      ? AppTheme.accent
                      : AppTheme.outline,
                ),
              ),
              child: Text(
                '$w',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected.contains(w)
                      ? FontWeight.w700
                      : FontWeight.w400,
                  color: selected.contains(w)
                      ? Colors.white
                      : AppTheme.textTertiary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
      ],
    );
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
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 13,
          vertical: 13,
        ),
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
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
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
                  style: AppTheme.caption.copyWith(
                    color: AppTheme.textTertiary,
                  ),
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
                          ..showSnackBar(
                            SnackBar(
                              content: Text(ok ? '已删除「${c.name}」' : '删除失败'),
                            ),
                          );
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
