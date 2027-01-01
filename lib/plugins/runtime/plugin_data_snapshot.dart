/// 外部插件 v2 的只读课表数据快照：只有声明 data.read 权限的已启用插件可读取。
library;

import '../../data/legacy_vault_view.dart';
import '../../data/models.dart';
import '../../school/school_profile.dart';
import '../../ui/state/app_state.dart';
import 'grade_metrics.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import 'row_metrics.dart';

/// [pluginId] 用于把快照绑定到该插件自己贡献的学校档案；缺省时只在安装里
/// 恰好只有一份档案的情况下回落到它（多档案不猜测）。
///
/// [schoolProfileOverride] 是调用方交进来的「该插件自己的档案」，通常直接取自
/// 已安装清单的 `school.profile` 贡献。注册表是异步重建的：装完或启用后到
/// `refreshSchoolProfiles` 落地之间存在窗口，插件页在这段时间里渲染只能拿到
/// 空校历，表现成「装完必须重启才生效」。清单档案本身只属于这个插件，用它兜底
/// 不是猜测别学校，所以优先级排在「注册表单档案」回落之前。
Map<String, Object?> buildPluginDataSnapshot(
  AppState state, {
  String? pluginId,
  SchoolProfile? schoolProfileOverride,
}) {
  final legacy = LegacyVaultView.fromDocument(state.repository?.document);
  final grades = state.gradesFor(null);
  final exams = state.examsFor(null);
  final courses = state.courses;
  final sessions = state.sessions;
  final events = state.calendarEvents;
  final planCourses = state.planCourses;
  final semesters = state.semesters;
  final examDateById = {for (final exam in exams) exam.id: exam.examDate};
  final examIds = {for (final exam in exams) exam.id};
  final planRequirements = state.planRequirements;
  final activePlanRequirements = [
    for (final requirement in planRequirements)
      if ((requirement.requiredCredit ?? 0) > 0) requirement,
  ];
  final stats = state.cumulativeStats;
  // 培养方案行优先取【当前仓库】的 planCourses：声明式导入只产出 planCourses，
  // 从不写旧保险库的 pdfPlan；旧实现只读 legacy，导致新装/重装用户培养方案页
  // 永远空态（审计发现的真实缺口）。旧保险库仅在当前数据为空时兜底。
  final planCourseRows = planCourses.isNotEmpty
      ? planCourseRowsFromRepository(planCourses)
      : planCourseRowsFrom(legacy);
  final planDegreeCourses = planCourseRows.isNotEmpty
      ? planDegreeRowsFromRepository(planCourses)
      : planDegreeCoursesFrom(legacy);
  final plan = legacy.plan;
  final gradeRows = [for (final g in grades) _grade(g)];
  final schoolProfile = _resolveSchoolProfile(
    pluginId,
    override: schoolProfileOverride,
  );
  final schoolCalendar = schoolCalendarRows(schoolProfile);
  final schoolHolidays = schoolHolidayRows(schoolProfile);
  // 必修绩点与分布都复用算子层同一套公式：必修绩点走 grade_stats 口径
  // （courseType + nature 含「必修」、学分 > 0、有效绩点 > 0），分布越界
  // 分数归入非数值，避免快照里出现第二份易漂移的实现。
  final gradeStats = computeGradeStats(gradeRows);
  final distribution = gradeDistributionCounts(gradeRows);
  final requiredGpa = gradeStats['requiredGpa']! as double;
  // 试算输入按 v5.1.1 `simulateGpa` 的有效成绩集合给：`simCredits` 是
  // `credit > 0 且 score/gradePoint 至少一项` 的学分合计（含挂科），
  // `simGpa` 是同集合上的 Σ(有效绩点×学分)/学分。`gpa` 排除了有效绩点 0
  // 的记录、`totalCredit` 又包含全部记录，两者都取不到这组 C 与 P。
  final simGpa = gradeStats['simGpa']! as double;
  final creditRate = state.planTotalCredit <= 0
      ? 0.0
      : (state.earnedCredit / state.planTotalCredit).clamp(0.0, 1.0).toDouble();
  return {
    'gradeCount': grades.length,
    'examCount': exams.length,
    'courseCount': courses.length,
    'sessionCount': sessions.length,
    'calendarEventCount': events.length,
    'planCourseCount': planCourses.length,
    'completedPlanCourseCount': planCourses.where((c) => c.completed).length,
    'gpa': stats.gpa,
    'weightedAverage': stats.weightedAverage,
    'totalCredit': stats.totalCredit,
    'earnedCredit': stats.earnedCredit,
    'failedCount': stats.failedCount,
    'requiredGpa': requiredGpa,
    'requiredGpaText': gradeStats['requiredGpaText'],
    'simGpa': simGpa,
    'simCredits': gradeStats['simCredits'],
    'simCreditsText': gradeStats['simCreditsText'],
    'numericGradeCount': distribution.numericCount,
    'analysisSummary':
        '共 ${grades.length} 门课程 · ${distribution.numericCount} 门有数值成绩',
    'bucket90Text': '90–100 · ${distribution.bucket90} 门',
    'bucket80Text': '80–89 · ${distribution.bucket80} 门',
    'bucket70Text': '70–79 · ${distribution.bucket70} 门',
    'bucket60Text': '60–69 · ${distribution.bucket60} 门',
    'bucketFailText': '<60 · ${distribution.bucketFail} 门',
    'bucketNonNumericText': '非数值成绩 · ${distribution.nonNumeric} 门',
    'planTotalCredit': state.planTotalCredit,
    'planEarnedCredit': state.earnedCredit,
    'remainingCredit': state.remainingCredit,
    'creditRate': creditRate,
    'creditRatioPercent': (creditRate * 100).round(),
    'creditProgressText':
        '${state.earnedCredit.toStringAsFixed(1)} / ${state.planTotalCredit.toStringAsFixed(1)}',
    'hasPlan': state.hasPlan,
    'semesterCount': semesters.length,
    'activeSemesterId': state.semester?.id ?? '',
    'semesters': [for (final s in semesters) _semester(s)],
    'planRequirementCount': planRequirements.length,
    'planRequirements': [
      for (final requirement in planRequirements) _planRequirement(requirement),
    ],
    'planRequirementActiveCount': activePlanRequirements.length,
    'planRequirementsActive': [
      for (final requirement in activePlanRequirements)
        _planRequirement(requirement),
    ],
    'grades': gradeRows,
    'exams': [for (final e in exams) _exam(e)],
    'courses': [for (final c in courses) _course(c)],
    'sessions': [for (final s in sessions) _session(s)],
    'calendarEvents': [
      for (final e in events)
        _calendarEvent(
          e,
          examDateById[e.relatedExamId],
          examMissing:
              (e.relatedExamId ?? '').isNotEmpty &&
              !examIds.contains(e.relatedExamId),
        ),
    ],
    'planCourses': [for (final c in planCourses) _planCourse(c)],
    'planDegreeCourseCount': planDegreeCourses.length,
    'planDegreeCourses': planDegreeCourses,
    'planCourseRowCount': planCourseRows.length,
    'planCourseRows': planCourseRows,
    'planMajorText': plan?.major ?? '',
    'planCollegeText': plan?.college ?? '',
    'planVersionText': plan?.version ?? '',
    'planIssueText': plan?.issue ?? '',
    'planFetchedAtText': _planFetchedAtText(plan?.fetchedAt),
    'planTotalCredits': plan?.totalCredits,
    'planTotalCreditsText': formatNumberText(plan?.totalCredits, nullText: '—'),
    // 学校档案的校历/假期投影：此前插件只能用硬编码常量（builtinTerms 与
    // holidayMarks86）表达这两类数据，档案里已经有结构化声明却读不到。
    // 两个字段都是列表，可直接作为 semester_overview.builtin 与
    // holiday_overview.holidays 的变量名使用（与插件原来的 set 步骤同形）。
    'schoolCalendar': schoolCalendar,
    'schoolHolidays': schoolHolidays,
    // 0.1.98 的 refreshCalendar 仍保留一条 `emit holidays`：这条 emit 的输入在
    // 0.1.97 由 `hset` 步骤预置，换成快照变量后没有人再产出它，整条流程在 emit
    // 处抛 FLOW_VARIABLE_MISSING，页面只剩空集合（学期日期、月历「休」角标全空）。
    // 行结构与 0.1.97 的 hset 值同形（name/start/end 之上多出 tone/days），该变量
    // 只随 emit 写回页面数据、不参与任何渲染。
    'holidays': schoolHolidays,
    // 旧版保险库字段的只读兼容投影：只含脱敏元数据与中性课程字段，
    // 不含 Cookie、原始手机号、学号与姓名；插件可据此展示或自行采用。
    if (!legacy.isEmpty) 'legacy': legacy.toJson(),
  };
}

const int _maxPlanDegreeCourses = 2000;

String _planFetchedAtText(DateTime? value) {
  if (value == null) return '已缓存';
  final local = value.toLocal();
  String two(int part) => part.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

Map<String, Object?> _planRequirement(PlanRequirement requirement) => {
  'id': requirement.id,
  'name': requirement.name,
  'requiredCredit': requirement.requiredCredit,
  'earnedCredit': requirement.earnedCredit,
  'passed': requirement.passed,
  'status': requirement.passed
      ? 'satisfied'
      : requirement.earnedCredit == null
      ? 'unverified'
      : 'progress',
  'earnedCreditText': requirement.earnedCredit?.toStringAsFixed(1) ?? '',
  'requiredCreditText': requirement.requiredCredit?.toStringAsFixed(1) ?? '',
};

const int _maxPlanCourseRows = 2000;

List<Map<String, Object?>> planCourseRowsFrom(LegacyVaultView legacy) {
  final courses = legacy.plan?.courses;
  if (courses == null || courses.isEmpty) {
    return const <Map<String, Object?>>[];
  }
  final rows = <Map<String, Object?>>[];
  for (final course in courses) {
    final name = course.name.trim();
    if (name.isEmpty) continue;
    rows.add({
      'courseCode': (course.code ?? '').trim(),
      'courseName': name,
      'credit': course.credit,
      'semester': course.semester,
      'hours': course.hours,
      'isDegree': course.isDegree == true,
    });
    if (rows.length >= _maxPlanCourseRows) break;
  }
  return rows;
}

/// 学位课判定：教务三表不直接给 isDegree，按课程性质/类别里的「学位」关键字归类。
bool _isDegreePlanCourse(PlanCourse course) {
  final type = course.courseType ?? '';
  final category = course.category ?? '';
  return type.contains('学位') || category.contains('学位');
}

@visibleForTesting
List<Map<String, Object?>> planCourseRowsFromRepository(
  List<PlanCourse> courses,
) {
  final rows = <Map<String, Object?>>[];
  for (final course in courses) {
    final name = course.courseName.trim();
    if (name.isEmpty) continue;
    rows.add({
      'courseCode': (course.courseCode ?? '').trim(),
      'courseName': name,
      'credit': course.credit ?? course.planCredit ?? 0,
      'semester': course.semesterName ?? course.suggestedSemester ?? '',
      'hours': '',
      'isDegree': _isDegreePlanCourse(course),
    });
    if (rows.length >= _maxPlanCourseRows) break;
  }
  return rows;
}

@visibleForTesting
List<Map<String, Object?>> planDegreeRowsFromRepository(
  List<PlanCourse> courses,
) {
  final seen = <String>{};
  final rows = <Map<String, Object?>>[];
  for (final course in courses) {
    if (!_isDegreePlanCourse(course)) continue;
    final name = course.courseName.trim();
    if (name.isEmpty) continue;
    final code = (course.courseCode ?? '').trim();
    if (!seen.add('$code\u0000$name')) continue;
    rows.add({'courseCode': code, 'courseName': name});
    if (rows.length >= _maxPlanDegreeCourses) break;
  }
  return rows;
}

List<Map<String, Object?>> planDegreeCoursesFrom(LegacyVaultView legacy) {
  final courses = legacy.plan?.courses;
  if (courses == null || courses.isEmpty) {
    return const <Map<String, Object?>>[];
  }
  final seen = <String>{};
  final rows = <Map<String, Object?>>[];
  for (final course in courses) {
    if (course.isDegree != true) continue;
    final name = course.name.trim();
    if (name.isEmpty) continue;
    final code = (course.code ?? '').trim();
    if (!seen.add('$code\u0000$name')) continue;
    rows.add({'courseCode': code, 'courseName': name});
    if (rows.length >= _maxPlanDegreeCourses) break;
  }
  return rows;
}

Map<String, Object?> _grade(GradeRecord g) => {
  'id': g.id,
  'courseName': g.courseName,
  'courseCode': g.courseCode,
  'semesterId': g.semesterId,
  'score': g.score,
  'scoreText': g.scoreText,
  'scoreDisplay': g.scoreText ?? g.score?.toString() ?? '--',
  'hasNumericScoreText': g.scoreText != null && g.score != null,
  'scoreTone': !g.passed
      ? 'danger'
      : g.score == null
      ? 'onSurface'
      : g.score! >= 85
      ? 'success'
      : g.score! >= 70
      ? 'accent'
      : 'warning',
  'metaLine': [
    if ((g.courseType ?? '').isNotEmpty) g.courseType!,
    if (g.credit != null) '${g.credit} 学分',
    if (g.gradePoint != null) '绩点 ${g.gradePoint}',
  ].join(' · '),
  'credit': g.credit,
  'gradePoint': g.gradePoint,
  'courseType': g.courseType,
  'nature': g.nature,
  'passed': g.passed,
};

Map<String, Object?> _semester(Semester s) => {
  'id': s.id,
  'name': s.name,
  'startDate': s.startDate.toIso8601String(),
  'totalWeeks': s.totalWeeks,
};

Map<String, Object?> _exam(ExamRecord e) => {
  'id': e.id,
  'courseName': e.courseName,
  'semesterId': e.semesterId,
  'examDate': e.examDate?.toIso8601String(),
  'startTime': e.startTime,
  'endTime': e.endTime,
  'location': e.location,
  'seatNo': e.seatNo,
  'examBatch': e.examBatch,
  'examType': e.examType,
};

Map<String, Object?> _course(Course c) => {
  'id': c.id,
  'name': c.name,
  'teacher': c.teacher,
  'credit': c.credit,
  'courseType': c.courseType,
  'semesterId': c.semesterId,
};

Map<String, Object?> _session(CourseSession s) => {
  'id': s.id,
  'courseId': s.courseId,
  'semesterId': s.semesterId,
  'weekday': s.weekday,
  'startSlot': s.startSlot,
  'endSlot': s.endSlot,
  'weeks': s.weeks,
  'location': s.location,
  'teacher': s.teacher,
};
Map<String, Object?> _calendarEvent(
  CalendarEvent e,
  DateTime? examDate, {
  bool examMissing = false,
}) {
  final related = e.relatedExamAt;
  final examDateChanged =
      examDate != null &&
      related != null &&
      (related.year != examDate.year ||
          related.month != examDate.month ||
          related.day != examDate.day);
  return {
    'id': e.id,
    'title': e.title,
    'startAt': e.startAt.toIso8601String(),
    'endAt': e.endAt.toIso8601String(),
    'startDate':
        '${e.startAt.year.toString().padLeft(4, '0')}-'
        '${e.startAt.month.toString().padLeft(2, '0')}-'
        '${e.startAt.day.toString().padLeft(2, '0')}',
    'startTime':
        '${e.startAt.hour.toString().padLeft(2, '0')}:'
        '${e.startAt.minute.toString().padLeft(2, '0')}',
    'location': e.location ?? '',
    'note': e.note ?? '',
    'completed': e.completed,
    'relatedExamId': e.relatedExamId ?? '',
    'relatedExamAt': e.relatedExamAt?.toIso8601String() ?? '',
    'examDateChanged': examDateChanged,
    'examMissing': examMissing,
    'startShort':
        '${e.startAt.month}/${e.startAt.day} '
        '${e.startAt.hour.toString().padLeft(2, '0')}:'
        '${e.startAt.minute.toString().padLeft(2, '0')}',
    'doneText': e.completed ? '已完成' : '待完成',
  };
}

Map<String, Object?> _planCourse(PlanCourse c) {
  final courseType = c.courseType ?? '';
  final natureGroup = courseType.contains('必修')
      ? '必修'
      : courseType.contains('限选')
      ? '限选'
      : courseType.contains('任选')
      ? '任选'
      : courseType.isEmpty
      ? '其他'
      : courseType;
  final studyStatus = c.completed
      ? '已修'
      : c.status == '1'
      ? '在修'
      : '未修';
  final suggested = c.suggestedSemester?.trim() ?? '';
  final semester = c.semesterName?.trim() ?? '';
  final semesterGroup = suggested.isNotEmpty
      ? suggested
      : semester.isNotEmpty
      ? semester
      : '未安排';
  final meta = [
    if (suggested.isNotEmpty) '建议 $suggested',
    if ((c.category ?? '').isNotEmpty) c.category!,
  ].join(' · ');
  return {
    'courseName': c.courseName,
    'credit': c.credit ?? 0.0,
    'planCredit': c.planCredit ?? c.credit ?? 0.0,
    'courseType': courseType,
    'category': c.category ?? '',
    'statusText': c.completed ? '已修完' : '未修完',
    'status': c.status ?? '',
    'score': c.score,
    'scoreText': c.scoreText ?? '',
    'semesterName': c.semesterName ?? '',
    'suggestedSemester': c.suggestedSemester ?? '',
    'inPlan': c.inPlan,
    'completed': c.completed,
    'natureGroup': natureGroup,
    'studyStatus': studyStatus,
    'semesterGroup': semesterGroup,
    'statusTag': c.completed ? '' : studyStatus,
    'courseTypeTone': courseType.contains('必修') ? 'accent' : 'success',
    'creditText': (c.credit ?? 0.0).toStringAsFixed(1),
    'planMetaLine': meta,
  };
}

/// 校历行：与 `semester_overview` 的 `builtin` 入参同形（id/startDate/
/// totalWeeks），并以 `endDate` 预置学期末日期（`startDate + totalWeeks*7-1`，
/// 与算子同一公式），供插件直接渲染「第 1–20 周」这类文案。`name` 留空：
/// 学期名统一由算子按 id 补全，宿主不引入第二份命名规则。
List<Map<String, Object?>> schoolCalendarRows(SchoolProfile? profile) {
  final calendar = profile?.calendar;
  if (calendar == null || calendar.isEmpty) {
    return const <Map<String, Object?>>[];
  }
  final entries = calendar.entries.toList()
    ..sort((a, b) {
      final left = DateTime(a.value.year, a.value.month, a.value.day);
      final right = DateTime(b.value.year, b.value.month, b.value.day);
      return left.compareTo(right);
    });
  final rows = <Map<String, Object?>>[];
  for (final entry in entries) {
    final term = entry.value;
    final start = DateTime(term.year, term.month, term.day);
    final startDate = _snapshotIsoDate(start);
    rows.add({
      'id': entry.key,
      'name': '',
      'startDate': startDate,
      'endDate': _snapshotIsoDate(
        start.add(Duration(days: term.weeks * 7 - 1)),
      ),
      'totalWeeks': term.weeks,
      'startMonth': startDate.substring(0, 7),
    });
  }
  return rows;
}

/// 假期行：`name` + 起止日期 + 语义 `tone`，可直接作为
/// `holiday_overview.holidays` 的变量。tone 与算子 `marks` 口径一致（放假日
/// 一律 danger），插件不必再自己判色；`days` 是天数（含首尾）。
List<Map<String, Object?>> schoolHolidayRows(SchoolProfile? profile) {
  final holidays = profile?.holidays;
  if (holidays == null || holidays.isEmpty) {
    return const <Map<String, Object?>>[];
  }
  final rows = [
    for (final holiday in holidays)
      <String, Object?>{
        'name': holiday.name,
        'start': _snapshotIsoDate(holiday.start),
        'end': _snapshotIsoDate(holiday.end),
        'tone': 'danger',
        'days': holiday.end.difference(holiday.start).inDays + 1,
      },
  ]..sort((a, b) => (a['start']! as String).compareTo(b['start']! as String));
  return rows;
}

SchoolProfile? _resolveSchoolProfile(
  String? pluginId, {
  SchoolProfile? override,
}) {
  final registry = SchoolProfileRegistry.instance;
  if (pluginId != null) {
    final scoped = registry.forPlugin(pluginId);
    if (scoped != null) return scoped;
  }
  // 注册表还没刷新到这一版安装（刚装完、刚启用、回滚后）时，用调用方交进来的
  // 清单档案兜底：它只属于正在渲染的这个插件，比「唯一档案」回落更准确。
  if (override != null) return override;
  // 单档案安装是最常见形态；多档案时不做猜测，宁可给空列表也不给错学校的校历。
  final all = registry.all;
  return all.length == 1 ? all.first : null;
}

String _snapshotIsoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
