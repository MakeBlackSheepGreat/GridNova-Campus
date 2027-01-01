/// 课表样式设置弹窗。
///
/// 从课表页右上角的调节按钮打开。所有改动即时生效并写入保险库，
/// 不需要点「保存」，关掉弹窗就是保存。
///
/// 放在这里而不是设置页，是因为这些参数全部与课表直接相关：
/// 调字号、调间距、开关地点，眼睛都盯着背后的课表，改完立刻看到结果。
///
/// 版式与二级页对齐：分组标题用 ThemePageSectionLabel，每组行项装进
/// ThemePageCard（24 圆角），行内边距 16/14，外壳统一 GlassSheet。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import 'glass.dart';
import '../theme.dart';
import 'settings_kit.dart';
import 'sheet_chrome.dart';
import 'theme_page_kit.dart';

part 'timetable_style_controls.dart';

/// 打开课表样式弹窗。
Future<void> showTimetableStyleSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _TimetableStyleSheet(),
  );
}

class _TimetableStyleSheet extends StatelessWidget {
  const _TimetableStyleSheet();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.4,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, controller) {
        return GlassSheet(
          // 内边距交给 ListView，滚动区才有统一左右边距。
          padding: EdgeInsets.zero,
          child: ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(
              kPagePadding,
              10,
              kPagePadding,
              40,
            ),
            children: [
              const SheetHandle(),
              const SizedBox(height: 12),
              SheetTitle(
                text: '课表样式',
                trailing: Text(
                  '改动即时生效',
                  style: AppTheme.caption.copyWith(
                    fontSize: 10.5,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ),

              const ThemePageSectionLabel('配色'),
              ThemePageCard(
                children: [
                  _PaletteRow(
                    current: state.coursePalette,
                    onSelect: (p) => state.setCoursePalette(p),
                  ),
                  const ThemePageDivider(indent: 16),
                  _TextModeRow(
                    current: state.cardTextModeValue,
                    onSelect: (m) => state.setCardTextMode(m),
                  ),
                  const ThemePageDivider(indent: 16),
                  _BackgroundImageRow(state: state),
                  if (state.backgroundImagePath != null) ...[
                    const ThemePageDivider(indent: 16),
                    _SliderRow(
                      icon: Icons.opacity_rounded,
                      title: '背景图强度',
                      value: state.backgroundImageOpacity,
                      min: 0.05,
                      max: 0.5,
                      divisions: 45,
                      display: state.backgroundImageOpacity.toStringAsFixed(2),
                      onChanged: (v) => state.updateBackgroundImage(opacity: v),
                    ),
                    const ThemePageDivider(indent: 16),
                    _SliderRow(
                      icon: Icons.blur_on_rounded,
                      title: '背景图模糊',
                      value: state.backgroundImageBlur,
                      min: 0,
                      max: 20,
                      divisions: 20,
                      display: state.backgroundImageBlur.toStringAsFixed(0),
                      onChanged: (v) => state.updateBackgroundImage(blur: v),
                    ),
                  ],
                ],
              ),

              // 预览：用当前设置渲染一小块课表，
              // 调字号/间距/配色时不用退出去看效果。
              const ThemePageSectionLabel('预览'),
              const _StylePreview(),

              const ThemePageSectionLabel('布局'),
              ThemePageCard(
                children: [
                  _SliderRow(
                    icon: Icons.text_fields_rounded,
                    title: '课程名字号',
                    value: state.courseFontSize,
                    min: 8,
                    max: 16,
                    divisions: 16,
                    display: state.courseFontSize.toStringAsFixed(1),
                    onChanged: (v) => state.updateAppearance(courseFontSize: v),
                  ),
                  const ThemePageDivider(indent: 16),
                  _SliderRow(
                    icon: Icons.place_outlined,
                    title: '地点字号',
                    value: state.locationFontSize,
                    min: 7,
                    max: 13,
                    divisions: 12,
                    display: state.locationFontSize.toStringAsFixed(1),
                    onChanged: (v) =>
                        state.updateAppearance(locationFontSize: v),
                  ),
                  const ThemePageDivider(indent: 16),
                  _SliderRow(
                    icon: Icons.opacity_rounded,
                    title: '卡片透明度',
                    value: state.cardOpacity,
                    min: 0.3,
                    max: 1.0,
                    divisions: 14,
                    display: state.cardOpacity.toStringAsFixed(2),
                    onChanged: (v) => state.updateAppearance(cardOpacity: v),
                  ),
                ],
              ),

              const ThemePageSectionLabel('显示内容'),
              ThemePageCard(
                children: [
                  _SwitchRow(
                    icon: Icons.location_on_outlined,
                    title: '显示上课地点',
                    subtitle: '格子里显示教室',
                    value: state.showLocation,
                    onChanged: (v) => state.updateAppearance(showLocation: v),
                  ),
                  const ThemePageDivider(indent: 16),
                  _SwitchRow(
                    icon: Icons.weekend_outlined,
                    title: '显示周末',
                    subtitle: '固定显示周六、周日两列',
                    value: state.showWeekend,
                    onChanged: (v) => state.toggleWeekend(v),
                  ),
                  const ThemePageDivider(indent: 16),
                  _SwitchRow(
                    icon: Icons.auto_awesome_outlined,
                    title: '智能周末',
                    subtitle: '本周末有课程、考试或日程时自动展开',
                    value: state.smartWeekend,
                    onChanged: (v) => state.updateAppearance(smartWeekend: v),
                  ),
                ],
              ),

              const ThemePageSectionLabel('课表视图'),
              ThemePageCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'comfortable',
                        icon: Icon(Icons.view_week_outlined),
                        label: Text('舒适周'),
                      ),
                      ButtonSegment(
                        value: 'compactWeek',
                        icon: Icon(Icons.grid_view_outlined),
                        label: Text('紧凑周'),
                      ),
                      ButtonSegment(
                        value: 'day',
                        icon: Icon(Icons.today_outlined),
                        label: Text('单日'),
                      ),
                    ],
                    selected: {state.timetableViewMode},
                    onSelectionChanged: (selection) {
                      final mode = selection.first;
                      state.updateAppearance(timetableViewMode: mode);
                    },
                  ),
                  if (state.timetableViewMode == 'day') ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var day = 1; day <= 7; day++)
                          SheetChip(
                            label: '周${'一二三四五六日'[day - 1]}',
                            selected: state.selectedTimetableDay == day,
                            onTap: () => state.selectTimetableDay(day),
                            width: 52,
                          ),
                      ],
                    ),
                  ],
                ],
              ),

              // ── 课程卡片 ─────────────────────────────
              const ThemePageSectionLabel('课程卡片'),
              ThemePageCard(
                children: [
                  _SwitchRow(
                    icon: Icons.vertical_align_center_rounded,
                    title: '课程卡片内容居中',
                    subtitle: '关闭后课程名和地点贴着顶部显示',
                    value: state.centerCardContent,
                    onChanged: (v) =>
                        state.updateAppearance(centerCardContent: v),
                  ),
                  const ThemePageDivider(indent: 16),
                  _SwitchRow(
                    icon: Icons.wrap_text_rounded,
                    title: '上课地点单独占一行',
                    subtitle: '关闭后地点并入课程名，课程名很长时可能看不到地点',
                    value: state.locationOnOwnLine,
                    onChanged: (v) =>
                        state.updateAppearance(locationOnOwnLine: v),
                  ),
                  const ThemePageDivider(indent: 16),
                  _SliderRow(
                    icon: Icons.crop_square_rounded,
                    title: '外边框宽度',
                    value: state.cardBorderWidth,
                    min: 0,
                    max: 3,
                    divisions: 30,
                    display: state.cardBorderWidth.toStringAsFixed(1),
                    onChanged: (v) =>
                        state.updateAppearance(cardBorderWidth: v),
                  ),
                ],
              ),

              // ── 网格 ────────────────────────────────
              const ThemePageSectionLabel('网格与间距'),
              ThemePageCard(
                children: [
                  _SliderRow(
                    icon: Icons.space_bar_rounded,
                    title: '列间距',
                    value: state.columnGap,
                    min: 0,
                    max: 8,
                    divisions: 16,
                    display: state.columnGap.toStringAsFixed(1),
                    onChanged: (v) => state.updateAppearance(columnGap: v),
                  ),
                  const ThemePageDivider(indent: 16),
                  _SwitchRow(
                    icon: Icons.access_time_rounded,
                    title: '时间列显示具体时间',
                    subtitle: '关闭后只显示节次号',
                    value: state.showTimeInGutter,
                    onChanged: (v) =>
                        state.updateAppearance(showTimeInGutter: v),
                  ),
                  const ThemePageDivider(indent: 16),
                  _SwitchRow(
                    icon: Icons.event_outlined,
                    title: '周次行显示具体日期',
                    subtitle: '关闭后只显示星期几',
                    value: state.showDateInWeekRow,
                    onChanged: (v) =>
                        state.updateAppearance(showDateInWeekRow: v),
                  ),
                ],
              ),

              // ── 展示内容 ────────────────────────────
              const ThemePageSectionLabel('展示内容'),
              ThemePageCard(
                children: [
                  _SwitchRow(
                    icon: Icons.assignment_outlined,
                    title: '课表内展示考试',
                    subtitle: '把考试放在对应周次的格子里',
                    value: state.showExamInTimetable,
                    onChanged: (v) =>
                        state.updateAppearance(showExamInTimetable: v),
                  ),
                  const ThemePageDivider(indent: 16),
                  _SwitchRow(
                    icon: Icons.filter_alt_outlined,
                    title: '只显示自定义课程',
                    subtitle: '暂时隐藏外部导入的课程，便于核对手动添加的安排',
                    value: state.showCustomCoursesOnly,
                    onChanged: (v) =>
                        state.updateAppearance(showCustomCoursesOnly: v),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }
}
