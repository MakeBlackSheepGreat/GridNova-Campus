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
  const ScheduleHistorySection({super.key, this.note});

  /// 可选说明：与历史记录同卡呈现，作为弱化的次级文字接在列表/空态之后。
  ///
  /// 之前这段说明是页面末尾一张独立的脚注卡，而空态卡就在它上方，两张卡
  /// 的边框与内距上下相叠，读起来像两条并列的独立信息。同一个区域只留一张
  /// 卡，说明退成卡内的次级文字，不再是第二块面板。
  final String? note;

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
              _HistoryAction(
                label: '撤销',
                onPressed: state.canUndoEdit
                    ? () => run(state.undoLastEdit)
                    : null,
              ),
              const SizedBox(width: 4),
              _HistoryAction(
                label: '重做',
                onPressed: state.canRedoEdit
                    ? () => run(state.redoLastEdit)
                    : null,
              ),
            ],
          ),
        ),
        ThemePageCard(
          children: [
            if (edits.isEmpty)
              Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, note == null ? 16 : 6),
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
            // 说明退成同卡内的次级文字：字号更小、颜色更弱，不再单独
            // 占一张带边框的面板。
            // 有历史记录时，列表与说明之间加一条 hairline：否则最后一行
            // 的弱化说明紧贴列表，读起来像又一条记录。空态不加——空态本身
            // 就是一句提示，再加分隔线只是多一条横线。
            if (note != null) ...[
              if (edits.isNotEmpty) const ThemePageDivider(indent: 18),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  edits.isEmpty ? 0 : 14,
                  16,
                  16,
                ),
                child: Text(
                  note!,
                  style: AppTheme.caption.copyWith(
                    fontSize: 12,
                    height: 1.6,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.62),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// 撤销 / 重做动作按钮。
///
/// 不可用时不能只靠 TextButton 的默认禁用色：主题把 TextButton 的
/// foregroundColor 设成 accent，禁用态在深色底上仍偏亮，看着像还能点。
/// 这里显式压到 45% 的次级文字色。
///
/// 观感上仍是标题行里的次要控件（弱化色、字号不变、不加重），但点击
/// 热区必须够大：之前为了让按钮「看着轻」把最小高压到 32、密度设成
/// compact，实际可点高度只剩 24，手指很难命中。现在最小高 44、内距
/// 12×6，密度回到 standard，44 不再被 compact 的 -8 削掉。
class _HistoryAction extends StatelessWidget {
  const _HistoryAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: scheme.primary,
        disabledForegroundColor: scheme.onSurfaceVariant.withValues(
          alpha: 0.45,
        ),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
      ),
      child: Text(label, style: const TextStyle(fontSize: 13)),
    );
  }
}
