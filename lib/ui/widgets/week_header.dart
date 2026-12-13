/// 课表页顶部：周次导航 + 学期切换 + 页面动作。
///
/// 布局只有两行，尽量不占垂直空间：
///   1. 「第 14 周」+ 学期下拉 + 样式/同步按钮（38）
///   2. 细周次选择条（32）
///
/// 课表页没有 AppBar，所以样式与同步按钮放在第一行右侧。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models.dart';
import '../theme.dart';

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
  final VoidCallback onToday;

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

  @override
  void didUpdateWidget(WeekHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.week != widget.week) _scrollToSelected();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected());
  }

  void _scrollToSelected() {
    if (!_chips.hasClients) return;
    const itemExtent = 38.0;
    final target = (widget.week - 1) * itemExtent - 100;
    _chips.animateTo(
      target.clamp(0.0, _chips.position.maxScrollExtent),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _chips.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sem = widget.semester;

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
                // 「回到本周」已移到时间栏顶部（见 SlotGutter.topInset）——
                // 那里原本是一块空白，放小字既不占新空间，也比图标更直白。
                //
                // 新建日程放右上角最右：它是这一屏唯一的「写入」动作，
                // 和 tune（调整课表外观）性质不同，排在前面更显眼。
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

        // ── 第二行：周次标题 + 细周次条（合并到一行）──────────
        //
        // 「第 N 周」原来独占一行，加上周次条、星期栏，顶部要吃掉
        // 38 + 32 + 44 = 114px。把标题并进周次条这行省下 38px，
        // 一周能多露出将近一节课的高度。
        SizedBox(
          height: 48,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 12, right: 8),
                child: Text(
                  '第 ${widget.week} 周',
                  style: AppTheme.titleLarge.copyWith(
                    fontSize: 15,
                    height: 1.1,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  controller: _chips,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(right: 10),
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
                        onTap: () {
                          HapticFeedback.selectionClick();
                          widget.onWeekSelected(w);
                        },
                        child: Container(
                          width: 44,
                          height: 48,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: selected
                                ? AppTheme.accent
                                : (current
                                      ? AppTheme.accent.withValues(alpha: 0.1)
                                      : Colors.transparent),
                            borderRadius: BorderRadius.circular(7),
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
                              // 周次数字**不跟随全局字号**。
                              //
                              // chip 宽度写死 34px，如果字号跟着「全局字号」缩放，
                              // 130% 时两位数就折成「1」在上、「2」在下，整条周次
                              // 条看着像坏了。
                              //
                              // 试过 FittedBox(scaleDown) 兜底，实测压不住——它只在
                              // 子级拿到约束后才缩放，而这里 Text 在 Column 里先按
                              // 无约束测量、自己换了行，缩放就无从谈起。
                              //
                              // 所以直接从根上关掉缩放：周次条是紧凑的导航元素，
                              // 放大字号只会把更多周次挤到屏幕外，对可读性没帮助。
                              // 「第 N 周」那个标题仍然跟随全局字号——它是标题。
                              MediaQuery.withNoTextScaling(
                                child: Text(
                                  '$w',
                                  maxLines: 1,
                                  softWrap: false,
                                  style: TextStyle(
                                    fontSize: 11,
                                    height: 1.05,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: selected
                                        ? Colors.white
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
                                  margin: const EdgeInsets.only(top: 1),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? Colors.white
                                        : AppTheme.accent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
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
        style: AppTheme.caption.copyWith(
          fontSize: 10.5,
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
        borderRadius: BorderRadius.circular(12),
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
                const SizedBox(width: 9),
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
                fontSize: 10.5,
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
