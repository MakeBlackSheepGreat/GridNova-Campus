/// 课表大插件：拥有课表导航页面的贡献，并声明可被内置 Agent 调用的受控动作。
library;

import 'package:flutter/material.dart';

import '../../ui/timetable_page.dart';
import '../agent/agent_actions.dart';
import '../plugin_kernel.dart';
import '../ui_contracts.dart';

const String timetablePluginId = 'timetable';
const String timetableTabId = 'timetable';

const Map<String, Object?> _positiveWeek = {
  'type': 'integer',
  'minimum': 1,
  'maximum': 60,
};
const Map<String, Object?> _weekdayRule = {
  'type': 'integer',
  'minimum': 1,
  'maximum': 7,
};
const Map<String, Object?> _slotRule = {
  'type': 'integer',
  'minimum': 1,
  'maximum': 20,
};
const Map<String, Object?> _sessionIdRule = {
  'type': 'string',
  'minLength': 1,
  'maxLength': 128,
};
const Map<String, Object?> _locationRule = {'type': 'string', 'maxLength': 80};

const List<AgentActionSpec> timetableAgentActions = [
  AgentActionSpec(
    name: 'timetable.list_sessions',
    title: '查询课表',
    description: '列出指定周（默认当前周）可见的课程时段，返回 sessionId、课程名、星期、节次、周次与地点。',
    ownerPluginId: timetablePluginId,
    mutatesState: false,
    inputSchema: {
      'type': 'object',
      'additionalProperties': false,
      'properties': {
        'week': {..._positiveWeek},
        'weekday': {..._weekdayRule},
      },
    },
  ),
  AgentActionSpec(
    name: 'timetable.adjust_session',
    title: '调课',
    description: '把指定课程的一次或某周起的上课时段调整到新的星期/节次/地点；只写本地调课记录，不改原始导入数据。',
    ownerPluginId: timetablePluginId,
    mutatesState: true,
    inputSchema: {
      'type': 'object',
      'additionalProperties': false,
      'required': ['sessionId', 'week', 'weekday', 'startSlot', 'endSlot'],
      'properties': {
        'sessionId': {..._sessionIdRule},
        'week': {..._positiveWeek},
        'weekday': {..._weekdayRule},
        'startSlot': {..._slotRule},
        'endSlot': {..._slotRule},
        'onlyThisWeek': {'type': 'boolean'},
        'repeatThroughWeek': {..._positiveWeek},
        'location': {..._locationRule},
      },
    },
  ),
  AgentActionSpec(
    name: 'timetable.update_course_time',
    title: '修改课程时间',
    description: '从指定周开始修改课程的上课星期、节次或地点（可限定到某周）；用于固定时间调整，不等同于单次临时调课。',
    ownerPluginId: timetablePluginId,
    mutatesState: true,
    inputSchema: {
      'type': 'object',
      'additionalProperties': false,
      'required': ['sessionId', 'week', 'weekday', 'startSlot', 'endSlot'],
      'properties': {
        'sessionId': {..._sessionIdRule},
        'week': {..._positiveWeek},
        'weekday': {..._weekdayRule},
        'startSlot': {..._slotRule},
        'endSlot': {..._slotRule},
        'repeatThroughWeek': {..._positiveWeek},
        'location': {..._locationRule},
      },
    },
  ),
  AgentActionSpec(
    name: 'timetable.find_free_slots',
    title: '查询空闲时段',
    description: '按指定日期计算课程、考试和本地日程之外的空闲时间；只读，不修改排程。',
    ownerPluginId: timetablePluginId,
    mutatesState: false,
    inputSchema: {
      'type': 'object',
      'additionalProperties': false,
      'required': ['date'],
      'properties': {
        'date': {'type': 'string', 'minLength': 10, 'maxLength': 10},
        'minMinutes': {'type': 'integer', 'minimum': 15, 'maximum': 480},
        'fromHour': {'type': 'integer', 'minimum': 0, 'maximum': 23},
        'toHour': {'type': 'integer', 'minimum': 1, 'maximum': 24},
      },
    },
  ),
  AgentActionSpec(
    name: 'timetable.list_conflicts',
    title: '查询课表冲突',
    description: '列出当前学期存在时间重叠的课程时段与共同周次；只读。',
    ownerPluginId: timetablePluginId,
    mutatesState: false,
    inputSchema: {
      'type': 'object',
      'additionalProperties': false,
      'properties': {},
    },
  ),
];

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
  for (final action in timetableAgentActions) {
    i.contribute(Slots.aiTool, action);
  }
}
