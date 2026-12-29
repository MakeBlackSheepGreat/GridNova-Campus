/// 空闲查询二级页：按天列出空闲与占用时段，可直接把空档排成自习日程。
///
/// 行项统一走 [SettingsTile]；数据未就绪时给出可重试的错误态，而不是把
/// 「读不到本机数据」误画成「今天没有空闲」。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/free_time.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/settings_kit.dart';
import 'widgets/theme_page_kit.dart';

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
    return ThemePageScaffold(
      title: '空闲查询',
      body: repo == null
          ? _buildUnavailable()
          : _buildBody(
              queryFreeTime(
                repo,
                state.schedule,
                _day,
                minMinutes: _minimumMinutes,
              ),
            ),
    );
  }

  /// 保险库未解锁 / 数据未就绪：给错误态与重试，不伪装成「没有空闲」。
  Widget _buildUnavailable() {
    return ThemePageListView(
      children: [
        ThemePageCard(
          padding: const EdgeInsets.all(24),
          children: [
            Column(
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 40,
                  color: AppTheme.textTertiary,
                ),
                const SizedBox(height: 14),
                Text('读取本机数据失败', style: AppTheme.title.copyWith(fontSize: 16)),
                const SizedBox(height: 8),
                Text(
                  '保险库尚未解锁或数据还没就绪，空闲时段暂时算不出来。解锁后重试。',
                  textAlign: TextAlign.center,
                  style: AppTheme.caption.copyWith(
                    fontSize: 12.5,
                    height: 1.45,
                    color: AppTheme.textSecondary.withValues(alpha: 0.78),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => setState(() {}),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('重试'),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBody(FreeTimeResult result) {
    return ThemePageListView(
      children: [
        ThemePageCard(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: _pickDay,
                  icon: const Icon(Icons.calendar_today_outlined, size: 18),
                  label: Text(
                    '${_day.year}-${_day.month.toString().padLeft(2, '0')}-${_day.day.toString().padLeft(2, '0')}',
                  ),
                ),
                // 裸 DropdownButton 会画默认下划线，而且 48 的行高比左边的
                // 日期按钮更高，两个控件基线对不齐；这里去掉下划线并套一个与
                // 按钮同半径的描边容器，让它们看起来是一组控件。
                Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(kCardRadius),
                    border: Border.all(
                      color: AppTheme.outline,
                      strokeAlign: BorderSide.strokeAlignInside,
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: _minimumMinutes,
                      isDense: true,
                      borderRadius: BorderRadius.circular(kSmallRadius),
                      items: const [30, 45, 60, 90, 120]
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text('$value 分钟以上'),
                            ),
                          )
                          .toList(),
                      onChanged: (value) =>
                          setState(() => _minimumMinutes = value!),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        const ThemePageSectionLabel('空闲时间 · 08:00–22:00'),
        if (result.free.isEmpty)
          _EmptyCard(
            icon: Icons.free_breakfast_outlined,
            message: '没有符合时长的空闲时段',
            actionLabel: '换个日期',
            onAction: _pickDay,
          )
        else
          ThemePageCard(
            children: [
              for (var i = 0; i < result.free.length; i++) ...[
                if (i > 0) const SettingsDivider(),
                SettingsTile(
                  icon: Icons.free_breakfast_outlined,
                  title:
                      '${_time(result.free[i].start)}–${_time(result.free[i].end)}',
                  subtitle: '${result.free[i].minutes} 分钟',
                  onTap: () => _createStudyBlock(result.free[i]),
                  trailing: IconButton(
                    tooltip: '安排自习',
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: () => _createStudyBlock(result.free[i]),
                  ),
                ),
              ],
            ],
          ),
        const ThemePageSectionLabel('占用时间'),
        if (result.busy.isEmpty)
          _EmptyCard(
            icon: Icons.event_busy_outlined,
            message: '当天没有已知课程、考试或日程',
            actionLabel: '换个日期',
            onAction: _pickDay,
          )
        else
          ThemePageCard(
            children: [
              for (var i = 0; i < result.busy.length; i++) ...[
                if (i > 0) const SettingsDivider(),
                SettingsTile(
                  icon: Icons.event_busy_outlined,
                  title: result.busy[i].title,
                  subtitle:
                      '${_time(result.busy[i].start)}–${_time(result.busy[i].end)}',
                ),
              ],
            ],
          ),
      ],
    );
  }

  String _time(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
}

/// 分组内的空态卡片：与行项同一套 24 圆角，带一个可执行的下一步。
class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
    required this.icon,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String message;
  final String actionLabel;
  final Future<void> Function() onAction;

  @override
  Widget build(BuildContext context) {
    return ThemePageCard(
      padding: const EdgeInsets.all(24),
      children: [
        Column(
          children: [
            Icon(icon, size: 32, color: AppTheme.textTertiary),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTheme.caption.copyWith(
                fontSize: 12.5,
                height: 1.45,
                color: AppTheme.textSecondary.withValues(alpha: 0.78),
              ),
            ),
            const SizedBox(height: 12),
            TextButton(onPressed: () => onAction(), child: Text(actionLabel)),
          ],
        ),
      ],
    );
  }
}
