/// 第一行切换学期和操作课表，第二行选择周次。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models.dart';
import '../theme.dart';
import 'theme_page_kit.dart';

class WeekHeader extends StatefulWidget {
  const WeekHeader({
    super.key,
    required this.semester,
    required this.week,
    required this.currentWeek,
    required this.totalWeeks,
    required this.onWeekSelected,
    required this.onPrev,
    required this.onNext,
    required this.onToday,
    this.semesters = const [],
    this.onSemesterSelected,
    this.onOpenStyle,
    this.onCreateEvent,
    this.onTransfer,
    this.onEventList,
    this.onNextClass,
  });

  final Semester? semester;
  final int week;
  final int currentWeek;
  final int totalWeeks;
  final ValueChanged<int> onWeekSelected;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  /// 当前已在本周或没有可返回的学期时传 null。
  final VoidCallback? onToday;

  /// 可选的历史学期列表。
  final List<Semester> semesters;
  final ValueChanged<String>? onSemesterSelected;

  /// 打开课表样式弹窗。
  final VoidCallback? onOpenStyle;

  /// 新建日程。
  final VoidCallback? onCreateEvent;

  /// 导入 / 导出课表。
  final VoidCallback? onTransfer;

  /// 日程管理（列表页）。
  final VoidCallback? onEventList;

  /// Show the next class based on the effective timetable.
  final VoidCallback? onNextClass;

  @override
  State<WeekHeader> createState() => _WeekHeaderState();
}

class _WeekHeaderState extends State<WeekHeader> {
  final ScrollController _chips = ScrollController();

  (double, int, int)? _lastLayout;

  double _layoutWeeks(double width) {
    // 每屏显示整数个周次，靠近学期边界时以首周或末周对齐。
    final visible = (width / 48).floor().clamp(1, 99);
    final extent = width / visible;
    final layout = (width, widget.week, widget.totalWeeks);
    if (_lastLayout == layout) return extent;
    final animate = _lastLayout?.$1 == width;
    _lastLayout = layout;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_chips.hasClients || layout != _lastLayout) return;
      final first = (widget.week - 1 - visible ~/ 2).clamp(
        0,
        widget.totalWeeks,
      );
      final target = (first * extent).clamp(
        0.0,
        _chips.position.maxScrollExtent,
      );
      if (animate) {
        _chips.animateTo(
          target,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      } else {
        _chips.jumpTo(target);
      }
    });
    return extent;
  }

  @override
  void dispose() {
    _chips.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sem = widget.semester;
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── 第一行 ──────────────────────────────────────────
        SizedBox(
          height: 48,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                // 课表下拉放最左：它是这一屏的「数据来源」开关，
                // 切换学期 / 导入的课表都在这里。
                //
                // 之前学期名挤在右侧、被「第 N 周」抢走宽度，学期长一点
                // 就被截断；现在独占左侧，宽度由内容决定。
                // Expanded + 左对齐：让选择器拿满剩余宽度。
                //
                // 之前是 Flexible + Spacer，两者按 flex 分空间，
                // 学期名只分到一半，「2026-2027学年第一学期」被截成
                // 「2026-2027学年第...」。
                Expanded(
                  child: sem == null
                      ? const SizedBox.shrink()
                      : Align(
                          alignment: Alignment.centerLeft,
                          child: _SemesterPicker(
                            current: sem,
                            semesters: widget.semesters,
                            onSelected: widget.onSemesterSelected,
                            onTransfer: widget.onTransfer,
                          ),
                        ),
                ),

                const SizedBox(width: 4),
                if (widget.onNextClass != null)
                  TextButton(
                    onPressed: widget.onNextClass,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      foregroundColor: AppTheme.accent,
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('下节课', maxLines: 1),
                  ),
                if (widget.onCreateEvent != null)
                  _HeaderIconButton(
                    icon: Icons.add_rounded,
                    onTap: widget.onCreateEvent,
                    tooltip: '新建日程',
                  ),
                if (widget.onOpenStyle != null)
                  _HeaderIconButton(
                    icon: Icons.tune_rounded,
                    onTap: widget.onOpenStyle,
                    tooltip: '课表外观',
                  ),
                // 同步按钮已移除：入口统一在「设置 → 数据源」。
              ],
            ),
          ),
        ),

        // 数字块保持紧凑，整格仍可点击。返回入口固定在滚动区域右侧。
        SizedBox(
          height: 48,
          child: Row(
            children: [
              Padding(
                // 左右等距：之前 12/8 让「第 N 周」偏向左侧的星期栏。
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  '第 ${widget.week} 周',
                  // 15/w700 与 ThemePageSectionLabel 一致：之前借用
                  // titleLarge 再压到 14px，层级反而比分组标题还弱。
                  style: AppTheme.titleLarge.copyWith(
                    fontSize: 15,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return ListView.builder(
                      controller: _chips,
                      itemExtent: _layoutWeeks(constraints.maxWidth),
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.zero,
                      itemCount: widget.totalWeeks,
                      itemBuilder: (context, index) {
                        final w = index + 1;
                        final selected = w == widget.week;
                        final current = w == widget.currentWeek;
                        return Semantics(
                          button: true,
                          selected: selected,
                          label: '第 $w 周${current ? '，本周' : ''}',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              widget.onWeekSelected(w);
                            },
                            child: Center(
                              child: Container(
                                // 硬宽 chip：38×40（两位数的周次在 12px 字号下
                                // 左右各留 ≥12）。圆角走装饰档 kDecorRadius(10)——
                                // 40 高配 G20 竖向半径等于半高，会渲染成药丸。
                                // 文字用 withNoTextScaling（见下方），否则全局字号
                                // 调到 130% 时数字会撑破这个写死的框。
                                width: 38,
                                height: kChipHeight,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: selected
                                      ? AppTheme.accent
                                      : (current
                                            ? AppTheme.accent.withValues(
                                                alpha: 0.1,
                                              )
                                            : Colors.transparent),
                                  borderRadius: BorderRadius.circular(
                                    kDecorRadius,
                                  ),
                                  border: current && !selected
                                      ? Border.all(
                                          color: AppTheme.accent.withValues(
                                            alpha: 0.4,
                                          ),
                                        )
                                      : null,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    MediaQuery.withNoTextScaling(
                                      child: Text(
                                        '$w',
                                        maxLines: 1,
                                        softWrap: false,
                                        style: TextStyle(
                                          fontSize: 12,
                                          height: 1.05,
                                          fontWeight: selected
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: selected
                                              ? scheme.onPrimary
                                              : (current
                                                    ? AppTheme.accent
                                                    : AppTheme.textTertiary),
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ),
                                    // 当前周加个小圆点，没选中也能一眼找到
                                    if (current)
                                      Container(
                                        width: 3,
                                        height: 3,
                                        margin: const EdgeInsets.only(top: 2),
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? scheme.onPrimary
                                              : AppTheme.accent,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              if (widget.onToday != null)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Tooltip(
                    message: '回到本周',
                    child: TextButton(
                      onPressed: widget.onToday,
                      style: TextButton.styleFrom(
                        // 与周次 chip 同高：同一行里两种高度会看着「上下不齐」。
                        minimumSize: const Size(56, kChipHeight),
                        tapTargetSize: MaterialTapTargetSize.padded,
                        // 左右 12 的视觉空隙（按钮自带最小内边距，不再叠加）。
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        backgroundColor: AppTheme.accent.withValues(alpha: 0.1),
                        foregroundColor: AppTheme.accent,
                        // 与周次 chip 同档：小件一律 kDecorRadius(10)。
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(kDecorRadius),
                        ),
                      ),
                      child: MediaQuery.withNoTextScaling(
                        child: const Text(
                          '本周',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 学期下拉选择器。
class _SemesterPicker extends StatelessWidget {
  const _SemesterPicker({
    required this.current,
    required this.semesters,
    this.onSelected,
    this.onTransfer,
  });

  final Semester current;
  final List<Semester> semesters;
  final ValueChanged<String>? onSelected;
  final VoidCallback? onTransfer;

  @override
  Widget build(BuildContext context) {
    // 只有一个学期时不做成下拉，避免点了没反应的控件
    if ((semesters.length <= 1 || onSelected == null) && onTransfer == null) {
      return Text(
        current.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.right,
        // 学期名是这一行唯一的数据来源标识，12px 才不至于比周次数字还弱。
        style: AppTheme.caption.copyWith(
          fontSize: 12,
          color: AppTheme.textTertiary,
        ),
      );
    }

    return PopupMenuButton<String>(
      tooltip: '切换学期',
      initialValue: current.id,
      onSelected: (v) {
        if (v == '__transfer__') {
          onTransfer?.call();
        } else {
          onSelected?.call(v);
        }
      },
      offset: const Offset(-120, 28),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      // 菜单宽度不能跟着触发按钮走，否则学期名会被截断
      constraints: const BoxConstraints(minWidth: 240, maxWidth: 300),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kCardRadius),
        side: BorderSide(color: AppTheme.outline),
      ),
      itemBuilder: (context) => [
        for (final s in semesters)
          PopupMenuItem<String>(
            value: s.id,
            height: 42,
            child: Row(
              children: [
                Icon(
                  s.id == current.id
                      ? Icons.check_rounded
                      : Icons.circle_outlined,
                  size: 14,
                  color: s.id == current.id
                      ? AppTheme.accent
                      : AppTheme.textTertiary,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    s.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.body.copyWith(
                      fontSize: 12.5,
                      fontWeight: s.id == current.id
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: s.id == current.id
                          ? AppTheme.accent
                          : AppTheme.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        // 导入 / 导出放在学期菜单最下面：同属「数据」类操作，
        // 塞进第一行会挤掉学期名。
        if (onTransfer != null) ...[
          const PopupMenuDivider(),
          PopupMenuItem<String>(
            value: '__transfer__',
            height: 42,
            child: Row(
              children: [
                Icon(
                  Icons.swap_vert_rounded,
                  size: 14,
                  color: AppTheme.textTertiary,
                ),
                const SizedBox(width: kIconTextGap),
                Text(
                  '导入 / 导出课表…',
                  style: AppTheme.body.copyWith(fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      ],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Flexible 在这里是安全的：外层 Expanded 已经给了确定宽度
          Flexible(
            child: Text(
              current.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.caption.copyWith(
                fontSize: 12,
                color: AppTheme.textTertiary,
              ),
            ),
          ),
          const SizedBox(width: 2),
          Icon(
            Icons.expand_more_rounded,
            size: 14,
            color: AppTheme.textTertiary,
          ),
        ],
      ),
    );
  }
}

/// 周次头里的小图标按钮（替代原 AppBar 的动作）。
class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.icon,
    required this.onTap,
    required this.tooltip,
  });
  final IconData icon;
  final VoidCallback? onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onTap,
    icon: Icon(icon, size: 19, color: AppTheme.textSecondary),
    constraints: const BoxConstraints.tightFor(width: 48, height: 48),
    padding: EdgeInsets.zero,
    style: IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
  );
}
