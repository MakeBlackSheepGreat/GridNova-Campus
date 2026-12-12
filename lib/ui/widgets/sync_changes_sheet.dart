import 'package:flutter/material.dart';

import '../../sync/sync_engine.dart';
import '../../sync/sync_changes.dart';
import '../theme.dart';

Future<void> showSyncChangesSheet(
  BuildContext context,
  SyncOutcome outcome,
) async {
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _SyncChangesSheet(outcome: outcome),
  );
}

class _SyncChangesSheet extends StatelessWidget {
  const _SyncChangesSheet({required this.outcome});

  final SyncOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final results = outcome.results.where((result) => result.ok).toList();
    final height = MediaQuery.sizeOf(context).height * 0.72;
    return SafeArea(
      top: false,
      child: SizedBox(
        height: height,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text('同步变更', style: AppTheme.titleLarge),
            const SizedBox(height: 6),
            Text(
              '本次同步读取 ${outcome.totalRecords} 条记录，发现 ${outcome.changeCount} 项变化。',
              style: AppTheme.caption,
            ),
            const SizedBox(height: 14),
            if (outcome.results.isEmpty) Text(outcome.summary),
            for (final result in results) ...[
              Text(result.sourceLabel, style: AppTheme.title),
              if (result.changes.isEmpty &&
                  (result.report?.warnings.isEmpty ?? true))
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 12),
                  child: Text('课表、成绩和考试无变化', style: AppTheme.caption),
                ),
              for (final warning in result.report?.warnings ?? const <String>[])
                Text(
                  warning.split('：').first,
                  style: TextStyle(color: AppTheme.warning),
                ),
              for (final change in result.changes) _ChangeTile(change: change),
              const SizedBox(height: 10),
            ],
            for (final result in outcome.results.where((result) => !result.ok))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.error_outline, color: AppTheme.warning),
                title: Text(result.sourceLabel),
                subtitle: Text(result.message ?? '同步失败'),
              ),
          ],
        ),
      ),
    );
  }
}

class _ChangeTile extends StatelessWidget {
  const _ChangeTile({required this.change});

  final SyncChange change;

  @override
  Widget build(BuildContext context) {
    final label = change.before == null
        ? '新增'
        : change.after == null
        ? '移除'
        : '更新';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label${change.category} · ${change.title}',
            style: AppTheme.body.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          if (change.before case final old?)
            Text('原来  $old', style: TextStyle(color: AppTheme.textSecondary)),
          if (change.after case final current?)
            Text('现在  $current', style: TextStyle(color: AppTheme.accent)),
        ],
      ),
    );
  }
}
