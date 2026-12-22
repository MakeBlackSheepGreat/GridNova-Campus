/// 课表大插件：拥有课表导航页面的贡献。
library;

import 'package:flutter/material.dart';

import '../../ui/timetable_page.dart';
import '../plugin_kernel.dart';
import '../ui_contracts.dart';

const String timetablePluginId = 'timetable';
const String timetableTabId = 'timetable';

void installTimetablePlugin(PluginInstaller i) {
  i.contribute(
    Slots.navTab,
    NavTabContribution(
      id: timetableTabId,
      label: '课表',
      icon: Icons.calendar_view_week_outlined,
      activeIcon: Icons.calendar_view_week_rounded,
      order: 10,
      showAppBar: false,
      useTopSafeArea: true,
      builder: (_) => const TimetablePage(),
    ),
  );
}
