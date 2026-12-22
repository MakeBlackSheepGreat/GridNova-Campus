/// 课表样式设置弹窗。
///
/// 从课表页右上角的调节按钮打开。所有改动即时生效并写入保险库，
/// 不需要点「保存」，关掉弹窗就是保存。
///
/// 放在这里而不是设置页，是因为这些参数全部与课表直接相关：
/// 调字号、调间距、开关地点，眼睛都盯着背后的课表，改完立刻看到结果。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import 'glass.dart';
import '../theme.dart';

part 'timetable_style_controls.dart';

/// 打开课表样式弹窗。
///
/// [onManageEvents] 是「日程管理」的跳转。日程管理放在这个面板里
/// 而不是课表右上角：右上角已经有新建和调节两个按钮，再塞一个会把
/// 学期名挤掉，而且「管理日程」跟「调课表长什么样」同属课表这一屏的
/// 附属操作，收进面板更合适。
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
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            border: Border.all(color: AppTheme.outline, width: 0.5),
          ),
          child: ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(0, 10, 0, 32),
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Text('课表样式', style: AppTheme.title.copyWith(fontSize: 18)),
                    const Spacer(),
                    Text(
                      '改动即时生效',
                      style: AppTheme.caption.copyWith(
                        fontSize: 10.5,
                        color: AppTheme.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              const _GroupLabel('配色'),
              _PaletteRow(
                current: state.coursePalette,
                onSelect: (p) => state.setCoursePalette(p),
              ),

              _TextModeRow(
                current: state.cardTextModeValue,
                onSelect: (m) => state.setCardTextMode(m),
              ),

              _BackgroundImageRow(state: state),
              if (state.backgroundImagePath != null) ...[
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

              // 预览：用当前设置渲染一小块课表，
              // 调字号/间距/配色时不用退出去看效果。
              const _GroupLabel('预览'),
              const _StylePreview(),
              const SizedBox(height: 4),

              const _GroupLabel('布局'),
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
              _SliderRow(
                icon: Icons.place_outlined,
                title: '地点字号',
                value: state.locationFontSize,
                min: 7,
                max: 13,
                divisions: 12,
                display: state.locationFontSize.toStringAsFixed(1),
                onChanged: (v) => state.updateAppearance(locationFontSize: v),
              ),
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

              const SizedBox(height: 8),
              const SizedBox(height: 8),
              const _GroupLabel('显示内容'),
              _SwitchRow(
                icon: Icons.location_on_outlined,
                title: '显示上课地点',
                subtitle: '格子里显示教室',
                value: state.showLocation,
                onChanged: (v) => state.updateAppearance(showLocation: v),
              ),
              _SwitchRow(
                icon: Icons.weekend_outlined,
                title: '显示周末',
                subtitle: '固定显示周六、周日两列',
                value: state.showWeekend,
                onChanged: (v) => state.toggleWeekend(v),
              ),
              _SwitchRow(
                icon: Icons.auto_awesome_outlined,
                title: '智能周末',
                subtitle: '本周末有课程、考试或日程时自动展开',
                value: state.smartWeekend,
                onChanged: (v) => state.updateAppearance(smartWeekend: v),
              ),
              const SizedBox(height: 10),
              const _GroupLabel('课表视图'),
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
                const SizedBox(height: 8),
                Wrap(
                  spacing: 4,
                  children: [
                    for (var day = 1; day <= 7; day++)
                      ChoiceChip(
                        label: Text('周${'一二三四五六日'[day - 1]}'),
                        selected: state.selectedTimetableDay == day,
                        onSelected: (_) => state.selectTimetableDay(day),
                      ),
                  ],
                ),
              ],

              // ── 课程卡片 ─────────────────────────────
              const _GroupLabel('课程卡片'),
              _SwitchRow(
                icon: Icons.vertical_align_center_rounded,
                title: '课程卡片内容居中',
                subtitle: '关闭后课程名和地点贴着顶部显示',
                value: state.centerCardContent,
                onChanged: (v) => state.updateAppearance(centerCardContent: v),
              ),
              _SwitchRow(
                icon: Icons.wrap_text_rounded,
                title: '上课地点单独占一行',
                subtitle: '关闭后地点并入课程名，课程名很长时可能看不到地点',
                value: state.locationOnOwnLine,
                onChanged: (v) => state.updateAppearance(locationOnOwnLine: v),
              ),
              _SliderRow(
                icon: Icons.crop_square_rounded,
                title: '外边框宽度',
                value: state.cardBorderWidth,
                min: 0,
                max: 3,
                divisions: 30,
                display: state.cardBorderWidth.toStringAsFixed(1),
                onChanged: (v) => state.updateAppearance(cardBorderWidth: v),
              ),

              // ── 网格 ────────────────────────────────
              const _GroupLabel('网格与间距'),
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
              _SwitchRow(
                icon: Icons.access_time_rounded,
                title: '时间列显示具体时间',
                subtitle: '关闭后只显示节次号',
                value: state.showTimeInGutter,
                onChanged: (v) => state.updateAppearance(showTimeInGutter: v),
              ),
              _SwitchRow(
                icon: Icons.event_outlined,
                title: '周次行显示具体日期',
                subtitle: '关闭后只显示星期几',
                value: state.showDateInWeekRow,
                onChanged: (v) => state.updateAppearance(showDateInWeekRow: v),
              ),

              // ── 展示内容 ────────────────────────────
              const _GroupLabel('展示内容'),
              _SwitchRow(
                icon: Icons.assignment_outlined,
                title: '课表内展示考试',
                subtitle: '把考试放在对应周次的格子里',
                value: state.showExamInTimetable,
                onChanged: (v) =>
                    state.updateAppearance(showExamInTimetable: v),
              ),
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
        );
      },
    );
  }
}
