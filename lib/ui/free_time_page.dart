import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/free_time.dart';
import 'state/app_state.dart';
import 'theme.dart';

Future<void> showFreeTimePage(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => const FreeTimePage()));

class FreeTimePage extends StatefulWidget {
  const FreeTimePage({super.key});

  @override
  State<FreeTimePage> createState() => _FreeTimePageState();
}

class _FreeTimePageState extends State<FreeTimePage> {
  DateTime _day = DateTime.now();
  int _minimumMinutes = 30;

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (picked != null) setState(() => _day = picked);
  }

  Future<void> _createStudyBlock(FreeInterval interval) async {
    final title = TextEditingController(text: '自习');
    final confirmed = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('安排自习'),
        content: TextField(
          controller: title,
          autofocus: true,
          decoration: const InputDecoration(labelText: '日程名称'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, title.text.trim()),
            child: const Text('添加'),
          ),
        ],
      ),
    );
    title.dispose();
    if (confirmed == null || confirmed.isEmpty || !mounted) return;
    final saved = await context.read<AppState>().addCalendarEvent(
      title: confirmed,
      startAt: interval.start,
      endAt: interval.end,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(saved ? '已添加到日程' : '保存失败，请检查本地数据状态')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final repo = state.repository;
    final result = repo == null
        ? const FreeTimeResult(busy: [], free: [])
        : queryFreeTime(
            repo,
            state.schedule,
            _day,
            minMinutes: _minimumMinutes,
          );
    return Scaffold(
      appBar: AppBar(title: const Text('空闲查询')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickDay,
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(
                    '${_day.year}-${_day.month.toString().padLeft(2, '0')}-${_day.day.toString().padLeft(2, '0')}',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              DropdownButton<int>(
                value: _minimumMinutes,
                items: const [30, 45, 60, 90, 120]
                    .map(
                      (value) => DropdownMenuItem(
                        value: value,
                        child: Text('$value 分钟以上'),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() => _minimumMinutes = value!),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '空闲时间 · 08:00–22:00',
            style: AppTheme.title.copyWith(fontSize: 16),
          ),
          const SizedBox(height: 8),
          if (result.free.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('没有符合时长的空闲时段'),
              ),
            ),
          for (final interval in result.free)
            Card(
              child: ListTile(
                leading: const Icon(Icons.free_breakfast_outlined),
                title: Text('${_time(interval.start)}–${_time(interval.end)}'),
                subtitle: Text('${interval.minutes} 分钟'),
                trailing: IconButton(
                  tooltip: '安排自习',
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: () => _createStudyBlock(interval),
                ),
                onTap: () => _createStudyBlock(interval),
              ),
            ),
          const SizedBox(height: 18),
          Text('占用时间', style: AppTheme.title.copyWith(fontSize: 16)),
          const SizedBox(height: 8),
          if (result.busy.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('当天没有已知课程、考试或日程'),
              ),
            ),
          for (final interval in result.busy)
            ListTile(
              dense: true,
              title: Text(interval.title),
              subtitle: Text('${_time(interval.start)}–${_time(interval.end)}'),
            ),
        ],
      ),
    );
  }

  String _time(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
}
