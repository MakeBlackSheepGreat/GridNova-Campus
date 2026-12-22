/// 学习组织插件：通用提醒设置入口，并声明日历事件的受控 Agent 动作。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../ui/notification_page.dart';
import '../../ui/state/app_state.dart';
import '../../ui/widgets/settings_kit.dart';
import '../agent/agent_actions.dart';
import '../plugin_kernel.dart';
import '../ui_contracts.dart';

const String studyReminderPluginId = 'studyOrganizer.reminder';

const List<AgentActionSpec> studyOrganizerAgentActions = [
  AgentActionSpec(
    name: 'calendar.list_events',
    title: '查询日程',
    description: '列出本地日历事件；可按 ISO-8601 起止时间过滤，返回 id、标题、起止、地点与提醒分钟数。',
    ownerPluginId: studyReminderPluginId,
    mutatesState: false,
    inputSchema: {
      'type': 'object',
      'additionalProperties': false,
      'properties': {
        'from': {'type': 'string', 'maxLength': 40},
        'to': {'type': 'string', 'maxLength': 40},
      },
    },
  ),
  AgentActionSpec(
    name: 'calendar.add_event',
    title: '添加日程',
    description: '在本地日历新建一条日程；时间使用带时区的 ISO-8601，endAt 必须晚于 startAt。',
    ownerPluginId: studyReminderPluginId,
    mutatesState: true,
    inputSchema: {
      'type': 'object',
      'additionalProperties': false,
      'required': ['title', 'startAt', 'endAt'],
      'properties': {
        'title': {'type': 'string', 'minLength': 1, 'maxLength': 100},
        'startAt': {'type': 'string', 'minLength': 10, 'maxLength': 40},
        'endAt': {'type': 'string', 'minLength': 10, 'maxLength': 40},
        'location': {'type': 'string', 'maxLength': 80},
        'remindBeforeMinutes': {
          'type': 'integer',
          'minimum': 0,
          'maximum': 10080,
        },
      },
    },
  ),
  AgentActionSpec(
    name: 'calendar.add_events_batch',
    title: '批量添加日程',
    description: '一次确认后批量添加多个本地日程（最多 20 条）；作为单条历史记录，可一次撤销。',
    ownerPluginId: studyReminderPluginId,
    mutatesState: true,
    inputSchema: {
      'type': 'object',
      'additionalProperties': false,
      'required': ['events'],
      'properties': {
        'events': {
          'type': 'array',
          'minItems': 1,
          'maxItems': 20,
          'items': {
            'type': 'object',
            'additionalProperties': false,
            'required': ['title', 'startAt', 'endAt'],
            'properties': {
              'title': {'type': 'string', 'minLength': 1, 'maxLength': 100},
              'startAt': {'type': 'string', 'minLength': 10, 'maxLength': 40},
              'endAt': {'type': 'string', 'minLength': 10, 'maxLength': 40},
              'location': {'type': 'string', 'maxLength': 80},
              'remindBeforeMinutes': {
                'type': 'integer',
                'minimum': 0,
                'maximum': 10080,
              },
            },
          },
        },
      },
    },
  ),
  AgentActionSpec(
    name: 'studyOrganizer.add_review_plan',
    title: '安排考试复习',
    description: '把某场近期考试的空档建议转为批量复习日程；必须经用户确认，作为一条历史可一次撤销。',
    ownerPluginId: studyReminderPluginId,
    mutatesState: true,
    inputSchema: {
      'type': 'object',
      'additionalProperties': false,
      'required': ['examId'],
      'properties': {
        'examId': {'type': 'string', 'minLength': 1, 'maxLength': 120},
        'maxSessions': {'type': 'integer', 'minimum': 1, 'maximum': 5},
        'sessionMinutes': {'type': 'integer', 'minimum': 30, 'maximum': 180},
      },
    },
  ),
  AgentActionSpec(
    name: 'studyOrganizer.suggest_review_plan',
    title: '生成考试复习建议',
    description: '根据未来考试日期与当前空档，给出可安排的复习时间段建议；只读，不创建日程。',
    ownerPluginId: studyReminderPluginId,
    mutatesState: false,
    inputSchema: {
      'type': 'object',
      'additionalProperties': false,
      'properties': {
        'days': {'type': 'integer', 'minimum': 1, 'maximum': 30},
        'sessionMinutes': {'type': 'integer', 'minimum': 30, 'maximum': 180},
      },
    },
  ),
  AgentActionSpec(
    name: 'studyOrganizer.list_upcoming_exams',
    title: '查询近期考试',
    description: '查询指定天数内即将开始或正在进行的考试安排；只读。',
    ownerPluginId: studyReminderPluginId,
    mutatesState: false,
    inputSchema: {
      'type': 'object',
      'additionalProperties': false,
      'properties': {
        'days': {'type': 'integer', 'minimum': 1, 'maximum': 90},
      },
    },
  ),
];

void installStudyOrganizerPlugin(PluginInstaller i) {
  switch (i.pluginId) {
    case studyReminderPluginId:
      i.contribute(
        Slots.settingsEntry,
        SettingsEntryContribution(
          id: studyReminderPluginId,
          section: 'studyOrganizer',
          order: 20,
          builder: (context) {
            final state = context.read<AppState>();
            return SettingsTile(
              icon: Icons.notifications_none_rounded,
              title: '提醒',
              subtitle: state.notificationsEnabled
                  ? '上课提醒 · 提前 ${state.notifyBeforeMinutes} 分钟'
                  : '未开启',
              onTap: () => showNotificationPage(context),
            );
          },
        ),
      );
      for (final action in studyOrganizerAgentActions) {
        i.contribute(Slots.aiTool, action);
      }
  }
}
