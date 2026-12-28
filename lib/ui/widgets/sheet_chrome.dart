/// 底部弹窗的共用骨架部件。
///
/// 弹窗外壳统一由 [GlassSheet]（glass.dart）提供：24 圆角、玻璃质感、
/// 手势条避让。这里只放「每个弹窗都要画一遍、之前被复制了 6 份」的小件，
/// 避免 36×4 的拖拽条在各文件里各写一套、尺寸还各不相同。
library;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'empty_state.dart';
import 'theme_page_kit.dart';

/// 弹窗顶部拖拽条。
///
/// 尺寸与颜色固定：36×4、r2、outline 语义色。之前 6 个文件各写一份，
/// 颜色和圆角靠人肉对齐，一旦改主题就会有一半不跟。
class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 36,
        height: 4,
        decoration: BoxDecoration(
          color: AppTheme.outline,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

/// 弹窗可用的最大高度（不含键盘避让，[GlassSheet] 自己会做）。
///
/// 比屏幕矮 24，再让开状态栏：不离顶的状态栏底下开始画标题。
double sheetMaxHeight(BuildContext context) {
  final mq = MediaQuery.of(context);
  return mq.size.height - mq.padding.top - 24;
}

/// 弹窗标题行：18px 标题 + 可选右侧动作。
///
/// 弹窗标题原来散落 15/17/18/19 四档，统一到这里。
class SheetTitle extends StatelessWidget {
  const SheetTitle({super.key, required this.text, this.icon, this.trailing});

  final String text;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      // 单行标题 + 图标 + 右侧动作整体垂直居中。
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 18, color: AppTheme.accent),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            text,
            style: AppTheme.title.copyWith(fontSize: 18, height: 1.3),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// 弹窗内的信息块：G20 语义底色容器 + 若干 [InfoRow]。
///
/// 课程详情、考试详情、课程列表明细原来是三份 `_Row`/`_DetailBlock`
/// 副本，圆角 11/10/14 各不相同。现在统一用这一个。
class SheetInfoBlock extends StatelessWidget {
  const SheetInfoBlock({super.key, required this.rows});

  /// (图标, 标签, 值)。
  final List<(IconData, String, String)> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      // 上下等距 8、左右等距 14；原来 14/6 会让首末行离上下边框不等距。
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        // G20 容器 + 内侧描边：居中描边在圆角处是半像素，看着发毛。
        borderRadius: BorderRadius.circular(kCardRadius),
        border: Border.fromBorderSide(
          BorderSide(
            color: AppTheme.outline,
            width: 1,
            strokeAlign: BorderSide.strokeAlignInside,
          ),
        ),
      ),
      child: Column(
        children: [
          for (final r in rows)
            InfoRow(icon: r.$1, label: r.$2, value: r.$3, dense: true),
        ],
      ),
    );
  }
}

/// 弹窗底部的一行浅色说明（提示块）。
///
/// 之前同样的「小字说明」在课程详情、考试详情、课程列表、课表页设置里
/// 各写了一份，圆角 10/11/16 和字号 11/12 都不一致。
class SheetHint extends StatelessWidget {
  const SheetHint({super.key, required this.text, this.icon, this.color});

  final String text;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tone = color ?? AppTheme.textTertiary;
    return Container(
      // 四边等距 12；圆角统一 G20，描边压内侧。
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color == null
            ? Theme.of(context).colorScheme.surfaceContainer
            : tone.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(kCardRadius),
        border: Border.fromBorderSide(
          BorderSide(
            color: color == null
                ? AppTheme.outline
                : tone.withValues(alpha: 0.35),
            width: 1,
            strokeAlign: BorderSide.strokeAlignInside,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon ?? Icons.info_outline_rounded, size: 15, color: tone),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: AppTheme.caption.copyWith(
                fontSize: 11,
                height: 1.6,
                color: tone,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 弹窗内的选择器 chip（日/周/节次一类）。
///
/// 统一 44×[kChipHeight]、G20、选中态 accent + onPrimary；原来 _DayChip 44×?/r9、
/// _Chip 40×38/r9、_SlotRangePicker 38×36/r8、_WeekPicker 34×32/r7 四种。
///
/// 高度取 40 而不是 36，圆角取装饰档 `kDecorRadius`(10) 而不是 G20：
/// 40 高配 20 圆角竖向半径正好等于半高，渲染出来是药丸；chip 属于小件，
/// 与图标座/色卡同档 10 之后才是「圆角方块」，且与卡片同族。文字严格双轴居中。
class SheetChip extends StatelessWidget {
  const SheetChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.width = 44,
    this.height = kChipHeight,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: width,
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected ? AppTheme.accent : scheme.surfaceContainer,
            // 小件档圆角（10）；描边压内侧避免半像素毛边。
            borderRadius: BorderRadius.circular(kDecorRadius),
            border: Border.fromBorderSide(
              BorderSide(
                color: selected ? AppTheme.accent : AppTheme.outline,
                width: 1,
                strokeAlign: BorderSide.strokeAlignInside,
              ),
            ),
          ),
          child: Center(
            child: MediaQuery.withNoTextScaling(
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? scheme.onPrimary : AppTheme.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
