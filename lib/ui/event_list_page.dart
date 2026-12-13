/// 日程管理：把加过的日程列出来统一管。
///
/// 之前日程只能在两处碰到：课表格子里点一块、或者用 AI 说一句话新建。
/// 攒到十几条之后想删某一条，得先在课表上找到它——跨周的日程要么翻页
/// 找，要么根本想不起来加在哪天。
///
/// 这个页面按日期分组全部列出来，支持点改、滑删。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import 'breakpoints.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/event_editor.dart';

Future<void> showEventListPage(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const EventListPage()));
}

class EventListPage extends StatelessWidget {
  const EventListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('日程'),
        titleTextStyle: AppTheme.titleLarge.copyWith(fontSize: 19),
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          IconButton(
            tooltip: '新建日程',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => showEventEditor(context),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: const _EventListBody(),
    );
  }
}

class _EventListBody extends StatelessWidget {
  const _EventListBody();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final events = [...state.calendarEvents]
      ..sort((a, b) => a.startAt.compareTo(b.startAt));

    if (events.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.event_note_outlined,
                size: 44,
                color: AppTheme.textTertiary,
              ),
              const SizedBox(height: 14),
              Text('还没有日程', style: AppTheme.title.copyWith(fontSize: 15)),
              const SizedBox(height: 6),
              Text(
                '右上角 + 新建，或者在课表空白处点「+」',
                textAlign: TextAlign.center,
                style: AppTheme.caption.copyWith(
                  fontSize: 11.5,
                  height: 1.6,
                  color: AppTheme.textTertiary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // 按天分组：同一天的日程放一块，标题写「12 月 7 日 周一」。
    final groups = <String, List<CalendarEvent>>{};
    for (final e in events) {
      final d = DateTime(e.startAt.year, e.startAt.month, e.startAt.day);
      groups.putIfAbsent(_dayKey(d), () => []).add(e);
    }
    final keys = groups.keys.toList()..sort();

    return ContentClamp(
      maxWidth: 760,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          Breakpoint.of(context).pagePadding,
          8,
          Breakpoint.of(context).pagePadding,
          32,
        ),
        children: [
          for (final k in keys) ...[
            Padding(
              padding: const EdgeInsets.only(left: 4, top: 6, bottom: 8),
              child: Row(
                children: [
                  Text(
                    _dayLabel(groups[k]!.first.startAt),
                    style: AppTheme.caption.copyWith(
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.3,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Divider(color: AppTheme.outline, height: 1)),
                ],
              ),
            ),
            for (final e in groups[k]!)
              _EventRow(
                event: e,
                onCompletedChanged: (value) => context
                    .read<AppState>()
                    .setCalendarEventCompleted(e.id, value),
              ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  static String _dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static String _dayLabel(DateTime d) {
    const names = ['一', '二', '三', '四', '五', '六', '日'];
    return '${d.month} 月 ${d.day} 日 周${names[d.weekday - 1]}';
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.onCompletedChanged});

  final CalendarEvent event;
  final ValueChanged<bool> onCompletedChanged;

  String get _timeRange {
    String two(int v) => v.toString().padLeft(2, '0');
    final s = '${two(event.startAt.hour)}:${two(event.startAt.minute)}';
    final e = '${two(event.endAt.hour)}:${two(event.endAt.minute)}';
    return '$s–$e';
  }

  /// 时间 · 地点 · 提醒，一行把要素说全。
  ///
  /// 以前只有时间和地点，用户看不出这条日程会不会响——
  /// 得点进编辑器才知道提醒设成了什么。
  String get _metaLine {
    final parts = <String>[_timeRange];
    if (event.location != null && event.location!.isNotEmpty) {
      parts.add('@${event.location!}');
    }
    final m = event.remindBeforeMinutes;
    if (m != null) parts.add(_remindText(m));
    return parts.join(' · ');
  }

  static String _remindText(int m) {
    if (m <= 0) return '准时提醒';
    if (m < 60) return '提前 $m 分钟';
    if (m % 60 == 0) return '提前 ${m ~/ 60} 小时';
    return '提前 ${m ~/ 60}h${m % 60}m';
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent;
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Dismissible(
        key: ValueKey(event.id),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 18),
          decoration: BoxDecoration(
            color: AppTheme.danger.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            Icons.delete_outline_rounded,
            size: 20,
            color: AppTheme.danger,
          ),
        ),
        confirmDismiss: (_) async {
          return await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(
                    '删除日程',
                    style: AppTheme.title.copyWith(fontSize: 16),
                  ),
                  content: Text(
                    '「${event.title}」会被删掉，不可恢复。',
                    style: AppTheme.body.copyWith(fontSize: 13),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('取消'),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.danger,
                      ),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('删除'),
                    ),
                  ],
                ),
              ) ??
              false;
        },
        onDismissed: (_) {
          context.read<AppState>().removeCalendarEvent(event.id);
        },
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => showEventEditor(context, existing: event),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.fromLTRB(13, 11, 11, 11),
              decoration: BoxDecoration(
                color: cs.surfaceContainer,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.outline),
              ),
              child: Row(
                children: [
                  // 左侧色条：一眼区分于课程
                  Container(
                    width: 3,
                    height: 30,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          event.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _metaLine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.caption.copyWith(
                            fontSize: 10.5,
                            color: AppTheme.textTertiary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (event.relatedExamId != null)
                    IconButton(
                      tooltip: event.completed ? '标记未完成' : '标记完成',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onCompletedChanged(!event.completed),
                      icon: Icon(
                        event.completed
                            ? Icons.check_circle
                            : Icons.circle_outlined,
                        color: event.completed
                            ? AppTheme.success
                            : AppTheme.textTertiary,
                        size: 19,
                      ),
                    ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 17,
                    color: AppTheme.textTertiary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
