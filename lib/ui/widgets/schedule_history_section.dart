/// 设置页最近排程操作：展示最近编辑并支持撤销/重做。
///
/// 分组标题、卡片、行项全部走主题页 kit：之前这里用的是 Material 原生
/// `Card` + 写死 `Colors.grey` 的 12px 标题，既不吃玻璃开关，也不跟深色主题。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme.dart';
import '../state/app_state.dart';
import 'settings_kit.dart';
import 'theme_page_kit.dart';

class ScheduleHistorySection extends StatelessWidget {
  const ScheduleHistorySection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final edits = state.recentEdits.take(5).toList();
    final scheme = Theme.of(context).colorScheme;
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
        // 分组标题在卡片之外（与其它分组一致）：撤销/重做作为 trailing
        // 动作，之前是标题行里塞两个 TextButton、标题还是写死的灰色小字。
        ThemePageSectionLabel(
          '最近操作',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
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
        ThemePageCard(
          children: [
            if (edits.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                child: Text(
                  '暂无排程编辑记录',
                  style: AppTheme.caption.copyWith(
                    fontSize: 12.5,
                    height: 1.45,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.78),
                  ),
                ),
              )
            else
              for (var i = 0; i < edits.length; i++) ...[
                if (i > 0) const SettingsDivider(),
                SettingsTile(
                  icon: Icons.history_rounded,
                  title: edits[i].title,
                  subtitle: edits[i].detail,
                ),
              ],
          ],
        ),
      ],
    );
  }
}
