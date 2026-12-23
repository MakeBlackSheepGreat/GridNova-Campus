/// 西南科技大学临时内置兼容插件向 Agent 声明的只读动作。
library;

import '../../../ui/state/app_state.dart';
import '../../agent/agent_actions.dart';
import '../../agent/campus_agent_actions.dart';
import 'campus_time_swust.dart';
import 'swust_campus_info.dart';
import 'swust_records_page.dart';
import 'credit_model.dart';
import 'grade_analytics.dart';
import 'swust_general_requirements.dart';

const List<AgentActionSpec> swustLegacyAgentActions = [
  AgentActionSpec(
    name: 'swust.grade_summary',
    title: '查询校本成绩概况',
    description: '基于本机已保存成绩计算总体学分、加权平均绩点、加权平均分、学期趋势与成绩分布；只读，不联网。',
    ownerPluginId: 'swustLegacy',
    mutatesState: false,
    inputSchema: {
      'type': 'object',
      'additionalProperties': false,
      'properties': {},
    },
  ),
  AgentActionSpec(
    name: 'swust.credit_summary',
    title: '查询校本学分进度',
    description: '基于本机已保存培养计划计算计划总学分、已修/在修/未修、通识要求达成情况；只读，不联网。',
    ownerPluginId: 'swustLegacy',
    mutatesState: false,
    inputSchema: {
      'type': 'object',
      'additionalProperties': false,
      'properties': {},
    },
  ),
  AgentActionSpec(
    name: 'swust.exam_schedule',
    title: '查询校本考试安排',
    description: '读取本机已保存的考试安排并按日期/开始时间排序；只读，不联网。',
    ownerPluginId: 'swustLegacy',
    mutatesState: false,
    inputSchema: {
      'type': 'object',
      'additionalProperties': false,
      'properties': {},
    },
  ),
  AgentActionSpec(
    name: 'swust.campus_services',
    title: '查询校本校园服务信息',
    description: '返回已核实的西南科技大学常用入口、联系电话、校车时刻与校园设施信息；只读，不联网。',
    ownerPluginId: 'swustLegacy',
    mutatesState: false,
    inputSchema: {
      'type': 'object',
      'additionalProperties': false,
      'properties': {},
    },
  ),
  AgentActionSpec(
    name: 'swust.calendar_lookup',
    title: '查询校本校历与放假',
    description: '查询内置的西南科技大学学期开学日/周数，或某一天是否处于法定节假日；只读，不联网。',
    ownerPluginId: 'swustLegacy',
    mutatesState: false,
    inputSchema: {
      'type': 'object',
      'additionalProperties': false,
      'properties': {
        'semesterId': {'type': 'string', 'maxLength': 32},
        'date': {'type': 'string', 'maxLength': 32},
      },
    },
  ),
];

Map<String, AgentActionExecutor> swustLegacyAgentActionExecutors(
  AppState state,
) => {
  'swust.grade_summary': (args) async {
    final grades = state.grades;
    final included = grades
        .where(
          (g) =>
              (g.credit ?? 0) > 0 && (g.score != null || g.gradePoint != null),
        )
        .toList();
    final credits = included.fold<double>(0, (s, g) => s + g.credit!);
    final points = included.fold<double>(
      0,
      (s, g) => s + g.effectiveGradePoint * g.credit!,
    );
    final scoreCredit = included
        .where((g) => g.score != null)
        .fold<double>(0, (s, g) => s + g.credit!);
    final weightedSum = included
        .where((g) => g.score != null)
        .fold<double>(0, (s, g) => s + g.score! * g.credit!);
    return {
      'ok': true,
      'recordCount': grades.length,
      'includedCount': included.length,
      'credits': credits,
      'gpa': credits == 0 ? 0.0 : points / credits,
      'weightedAverage': scoreCredit == 0 ? 0.0 : weightedSum / scoreCredit,
      'trend': [
        for (final item in semesterGradeTrend(grades))
          {
            'semesterId': item.semesterId,
            'count': item.count,
            'credit': item.credit,
            'gpa': item.gpa,
            'weightedAverage': item.weightedAverage,
          },
      ],
      'distribution': [
        for (final b in gradeDistribution(grades))
          {'label': b.label, 'count': b.count},
      ],
    };
  },
  'swust.credit_summary': (args) async {
    final courses = state.planCourses;
    final summary = CreditSummary.from(courses);
    return {
      'ok': true,
      'planCourseCount': courses.length,
      'earned': summary.earned,
      'ongoing': summary.ongoing,
      'pending': summary.pending,
      'requiredTotal': summary.requiredTotal,
      'planEarned': summary.planEarned,
      'requiredEarned': summary.requiredEarned,
      'electiveEarned': summary.electiveEarned,
      'electiveTotal': summary.electiveTotal,
      'remaining': summary.remaining,
      'ratio': summary.ratio,
      'general': [
        for (final g in evaluateGeneralRequirements(
          swustGeneralRequirements,
          courses,
        ))
          {
            'name': g.name,
            'required': g.required,
            'earned': g.earned,
            'satisfied': g.satisfied,
            'matchedCourses': g.matchedCourses,
          },
      ],
    };
  },
  'swust.exam_schedule': (args) async => {
    'ok': true,
    'exams': [
      for (final e in sortExamsForDisplay(state.exams))
        {
          'id': e.id,
          'semesterId': e.semesterId,
          'courseName': e.courseName,
          'examDate': e.examDate == null
              ? null
              : '${e.examDate!.year.toString().padLeft(4, '0')}-${e.examDate!.month.toString().padLeft(2, '0')}-${e.examDate!.day.toString().padLeft(2, '0')}',
          'startTime': e.startTime,
          'endTime': e.endTime,
          'location': e.location,
          'seatNo': e.seatNo,
          'examType': e.examType,
          'examBatch': e.examBatch,
        },
    ],
  },
  'swust.campus_services': (args) async => {
    'ok': true,
    'links': [
      for (final l in swustCampusLinks)
        {
          'title': l.title,
          'subtitle': l.subtitle,
          'url': l.url,
          'needsCampusNetwork': l.needsCampusNetwork,
        },
    ],
    'contacts': [
      for (final c in swustContacts)
        {
          'name': c.name,
          'phone': c.phone,
          'note': c.note,
          'emergency': c.emergency,
        },
    ],
    'shuttles': [
      for (final s in swustShuttles)
        {'from': s.from, 'to': s.to, 'times': s.times, 'note': s.note},
    ],
    'facilities': [
      for (final f in swustFacilities)
        {'name': f.name, 'detail': f.detail, 'note': f.note},
    ],
  },
  'swust.calendar_lookup': (args) async {
    final result = <String, Object?>{'ok': true};
    final semesterId = args['semesterId'] as String?;
    if (semesterId != null) {
      final term = builtinTermOf(semesterId);
      result['term'] = term == null
          ? null
          : {
              'semesterId': semesterId,
              'start':
                  '${term.year.toString().padLeft(4, '0')}-${term.month.toString().padLeft(2, '0')}-${term.day.toString().padLeft(2, '0')}',
              'weeks': term.weeks,
            };
    }
    final rawDate = args['date'] as String?;
    if (rawDate != null) {
      final date = DateTime.tryParse(rawDate);
      if (date == null) {
        return {'ok': false, 'error': 'date 不是有效日期'};
      }
      final holiday = holidayOf(date);
      result['date'] = rawDate;
      result['holiday'] = holiday == null
          ? null
          : {
              'name': holiday.name,
              'start':
                  '${holiday.start.year.toString().padLeft(4, '0')}-${holiday.start.month.toString().padLeft(2, '0')}-${holiday.start.day.toString().padLeft(2, '0')}',
              'end':
                  '${holiday.end.year.toString().padLeft(4, '0')}-${holiday.end.month.toString().padLeft(2, '0')}-${holiday.end.day.toString().padLeft(2, '0')}',
            };
    }
    if (semesterId == null && rawDate == null) {
      return {'ok': false, 'error': '请提供 date 或 semesterId'};
    }
    return result;
  },
};
