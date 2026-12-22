/// 设置页最近排程操作：展示最近编辑并支持撤销/重做。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';

class ScheduleHistorySection extends StatelessWidget {
  const ScheduleHistorySection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final edits = state.recentEdits.take(5).toList();
    Future<void> run(Future<bool> Function() action) async {
      final ok = await action();
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('操作未完成，已保留当前数据')));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
          child: Row(
            children: [
              const Text(
                '最近操作',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: state.canUndoEdit
                    ? () => run(state.undoLastEdit)
                    : null,
                child: const Text('撤销'),
              ),
              TextButton(
                onPressed: state.canRedoEdit
                    ? () => run(state.redoLastEdit)
                    : null,
                child: const Text('重做'),
              ),
            ],
          ),
        ),
        Card(
          child: edits.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(14),
                  child: Text('暂无排程编辑记录'),
                )
              : Column(
                  children: [
                    for (final e in edits)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.history_rounded, size: 18),
                        title: Text(e.title),
                        subtitle: Text(e.detail),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
