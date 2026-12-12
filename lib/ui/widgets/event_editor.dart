/// 新建/编辑日程。
///
/// 日程和课程是两套东西：
///   * 课程来自教务系统，按「节次」排（第 1-2 节）；
///   * 日程是用户自己加的，按「具体时间」排（14:30-15:20）。
///
/// 课表渲染时要把时间换算成节次位置，见 [TimetablePage] 里的日程块。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../state/app_state.dart';
import '../theme.dart';

/// 打开日程编辑器。
///
/// [date] 是默认日期（通常是当前查看周里点中的那天）。
/// [existing] 非空时是编辑已有日程。
Future<bool?> showEventEditor(
  BuildContext context, {
  DateTime? date,
  CalendarEvent? existing,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => _EventEditorSheet(date: date, existing: existing),
  );
}

class _EventEditorSheet extends StatefulWidget {
  const _EventEditorSheet({this.date, this.existing});

  final DateTime? date;
  final CalendarEvent? existing;

  @override
  State<_EventEditorSheet> createState() => _EventEditorSheetState();
}

class _EventEditorSheetState extends State<_EventEditorSheet> {
  late final TextEditingController _title;
  late final TextEditingController _location;
  late DateTime _date;

  /// 提前多少分钟提醒。null = 不提醒。
  int? _remind;
  late TimeOfDay _start;
  late TimeOfDay _end;

  bool _saving = false;
  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _title = TextEditingController(text: e.title);
      _location = TextEditingController(text: e.location ?? '');
      _remind = e.remindBeforeMinutes;
      _date = DateTime(e.startAt.year, e.startAt.month, e.startAt.day);
      _start = TimeOfDay(hour: e.startAt.hour, minute: e.startAt.minute);
      _end = TimeOfDay(hour: e.endAt.hour, minute: e.endAt.minute);
    } else {
      _title = TextEditingController();
      _location = TextEditingController();
      // 新建默认提前 15 分钟——「记下来」的目的多半是别忘，
      // 默认不提醒等于建了个备忘录。用户可改成不提醒。
      _remind = 15;
      final d = widget.date ?? DateTime.now();
      _date = DateTime(d.year, d.month, d.day);
      // 默认排在上午 9 点——最像「临时加一件事」的时段。
      _start = const TimeOfDay(hour: 9, minute: 0);
      _end = const TimeOfDay(hour: 10, minute: 0);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    super.dispose();
  }

  DateTime _combine(DateTime day, TimeOfDay t) =>
      DateTime(day.year, day.month, day.day, t.hour, t.minute);

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(_date.year - 1),
      lastDate: DateTime(_date.year + 2),
      helpText: '选择日期',
    );
    if (picked != null) {
      setState(() => _date = DateTime(picked.year, picked.month, picked.day));
    }
  }

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _start : _end,
      helpText: isStart ? '开始时间' : '结束时间',
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _start = picked;
        // 结束早于开始就自动推一小时，省得用户再改一次。
        if (_toMin(_end) <= _toMin(_start)) {
          final m = _toMin(picked) + 60;
          _end = TimeOfDay(hour: (m ~/ 60) % 24, minute: m % 60);
        }
      } else {
        _end = picked;
      }
    });
  }

  /// 提醒时间的展示文案。
  String get _remindLabel {
    final m = _remind;
    if (m == null) return '不提醒';
    if (m <= 0) return '准时提醒';
    if (m < 60) return '提前 $m 分钟';
    if (m % 60 == 0) return '提前 ${m ~/ 60} 小时';
    return '提前 ${m ~/ 60} 小时 ${m % 60} 分';
  }

  Future<void> _pickRemind() async {
    // 用 -1 表示「不提醒」：null 在 showModalBottomSheet 的返回值里
    // 和「用户点了外面取消」没法区分。
    const options = <(int, String)>[
      (-1, '不提醒'),
      (0, '准时提醒'),
      (5, '提前 5 分钟'),
      (15, '提前 15 分钟'),
      (30, '提前 30 分钟'),
      (60, '提前 1 小时'),
      (120, '提前 2 小时'),
      (1440, '提前 1 天'),
    ];

    final current = _remind ?? -1;
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      // 八个选项在窄屏上会顶出底部（实测溢出 3.6px），
      // 所以给高度上限并让内容可滚。
      builder: (sheetContext) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.62,
        ),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  '提醒时间',
                  style: AppTheme.title.copyWith(fontSize: 15),
                ),
              ),
              for (final o in options)
                ListTile(
                  dense: true,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  selected: current == o.$1,
                  title: Text(
                    o.$2,
                    style: AppTheme.body.copyWith(fontSize: 14),
                  ),
                  trailing: current == o.$1
                      ? Icon(
                          Icons.check_rounded,
                          size: 18,
                          color: AppTheme.accent,
                        )
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(o.$1),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;
    setState(() => _remind = picked < 0 ? null : picked);
  }

  static int _toMin(TimeOfDay t) => t.hour * 60 + t.minute;

  /// 24 小时制固定两位，比 Material 的本地化格式短，一行放得下。
  static String _fmtTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  /// 手写格式化，不引 intl 的 locale 数据——那要多加载一份 30KB 的
  /// 语言包，只为显示「12 月 14 日 周一」不划算。
  static String _fmtDate(DateTime d) {
    const names = ['一', '二', '三', '四', '五', '六', '日'];
    return '${d.month} 月 ${d.day} 日 周${names[d.weekday - 1]}';
  }

  Future<void> _save() async {
    final text = _title.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('先写个标题')));
      return;
    }
    if (_toMin(_end) <= _toMin(_start)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('结束时间要晚于开始时间')));
      return;
    }

    final state = context.read<AppState>();
    final startAt = _combine(_date, _start);
    final endAt = _combine(_date, _end);

    if (_saving) return;
    setState(() => _saving = true);
    final saved = await state.addCalendarEvent(
      existingId: widget.existing?.id,
      title: text,
      startAt: startAt,
      endAt: endAt,
      location: _location.text,
      remindBeforeMinutes: _remind,
    );

    if (!mounted) return;
    if (!saved) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('日程未保存，请重试')));
      return;
    }
    if (_remind != null && !state.eventReminders) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('日程已保存，请在「设置 → 通知」开启日程提醒')));
    }
    Navigator.of(context).pop(true);
  }

  Future<void> _delete() async {
    final state = context.read<AppState>();
    await state.removeCalendarEvent(widget.existing!.id);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: BoxDecoration(
          color: cs.surfaceContainerLowest,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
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

            Row(
              children: [
                Icon(
                  Icons.event_available_rounded,
                  size: 18,
                  color: AppTheme.accent,
                ),
                const SizedBox(width: 8),
                Text(
                  _isEdit ? '编辑日程' : '新建日程',
                  style: AppTheme.title.copyWith(fontSize: 15),
                ),
                const Spacer(),
                if (_isEdit)
                  TextButton(
                    onPressed: _saving ? null : _delete,
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.danger,
                      minimumSize: const Size(0, 34),
                    ),
                    child: const Text('删除', style: TextStyle(fontSize: 12.5)),
                  ),
              ],
            ),
            const SizedBox(height: 14),

            // 标题
            TextField(
              controller: _title,
              autofocus: !_isEdit,
              style: AppTheme.body.copyWith(fontSize: 14),
              decoration: InputDecoration(
                hintText: '做什么？比如「小组讨论」',
                hintStyle: AppTheme.caption.copyWith(
                  fontSize: 13,
                  color: AppTheme.textTertiary,
                ),
                filled: true,
                fillColor: cs.surfaceContainer,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppTheme.outline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppTheme.outline),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppTheme.accent),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // 地点
            //
            // 和标题分开而不是塞进备注：AI 解析出的地点、日历页的
            // 小图标、课表事件块的角标都要单独取用这个字段。
            TextField(
              controller: _location,
              style: AppTheme.body.copyWith(fontSize: 14),
              decoration: InputDecoration(
                prefixIcon: Icon(
                  Icons.place_outlined,
                  size: 18,
                  color: AppTheme.textTertiary,
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 42,
                  minHeight: 0,
                ),
                hintText: '在哪？比如「东八」「图书馆」，可不填',
                hintStyle: AppTheme.caption.copyWith(
                  fontSize: 13,
                  color: AppTheme.textTertiary,
                ),
                filled: true,
                fillColor: cs.surfaceContainer,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppTheme.outline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppTheme.outline),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppTheme.accent),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 提醒
            _Row(
              icon: Icons.notifications_none_rounded,
              label: '提醒',
              value: _remindLabel,
              onTap: _pickRemind,
            ),
            const SizedBox(height: 12),

            // 日期
            _Row(
              icon: Icons.today_rounded,
              label: '日期',
              value: _fmtDate(_date),
              onTap: _pickDate,
            ),
            const SizedBox(height: 8),

            // 时间
            Row(
              children: [
                Expanded(
                  child: _Row(
                    icon: Icons.schedule_rounded,
                    label: '',
                    value: _fmtTime(_start),
                    onTap: () => _pickTime(isStart: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _Row(
                    icon: Icons.schedule_outlined,
                    label: '',
                    value: _fmtTime(_end),
                    onTap: () => _pickTime(isStart: false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: Text(_isEdit ? '保存' : '添加到课表'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 一行「标签 + 值」的可点行。
class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
        decoration: BoxDecoration(
          color: cs.surfaceContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.outline),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: AppTheme.textSecondary),
            if (label.isNotEmpty) ...[
              const SizedBox(width: 7),
              Text(
                label,
                style: AppTheme.caption.copyWith(
                  fontSize: 11.5,
                  color: AppTheme.textTertiary,
                ),
              ),
            ],
            // 不用 Spacer：它会把剩余空间全吃掉，value 只剩几像素，
            // 「09:00」被截成「09:...」。Expanded 让 value 拿到
            // 剩余宽度并右对齐。
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                value,
                maxLines: 1,
                softWrap: false,
                textAlign: TextAlign.right,
                style: AppTheme.body.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
