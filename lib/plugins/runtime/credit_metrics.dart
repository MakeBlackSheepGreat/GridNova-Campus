/// 通用学分模型：按 v5.1.1 `CreditSummary` / `StudyStatus` 口径从培养方案课程计算。
///
/// 纯函数、无 IO，供 flow v2 的 `credit_summary` / `match_requirements` /
/// `degree_progress` 调用，也便于测试向量对拍。
library;

import 'degree_metrics.dart';

double _number(Object? raw) {
  if (raw is num) return raw.toDouble();
  if (raw is String) return double.tryParse(raw.trim()) ?? 0;
  return 0;
}

bool _completed(Map<String, Object?> course) =>
    course['completed'] == true || (course['status'] ?? '').toString() == '4';

bool _ongoing(Map<String, Object?> course) =>
    !_completed(course) && (course['status'] ?? '').toString() == '1';

double _credit(Map<String, Object?> course) {
  final credit = _number(course['credit']);
  if (credit > 0) return credit;
  final planCredit = _number(course['planCredit']);
  return planCredit > 0 ? planCredit : credit;
}

/// 输出字段（数值 + 文本两种形式）：
/// earned / ongoing / pending / requiredTotal / requiredEarned /
/// electiveEarned / electiveTotal / planEarned / remaining / ratio /
/// missingCredits / courseCount，以及对应 *Text（学分 1 位小数、
/// ratioText 为百分比）。
///
/// 无培养方案要求（requiredTotal <= 0）时 [ratio] 与 [missingCredits] 均为
/// `null`，对应 text 为空串，由视图侧决定「—」占位（基准
/// `degree_courses.dart:217-229`）。
///
/// 学分卡分段条另有四个比例（`segReqEarned`/`segReqPending`/
/// `segEleEarned`/`segElePending`）与两个未修学分（`requiredPending`/
/// `electivePending`）。这六个量**不是第二套聚合**，而是上面同一遍聚合的
/// 副产品（同一份 planOnly、同一个 [_credit] 权重、同一个 [_completed] 完成
/// 判定、同一条必修判定），所以下面三条不变量是恒等式：
///
/// * 四段和 == 1，即 (mandatoryTotal + electiveTotal) / requiredTotal；
/// * 前两段和 == mandatoryTotal / requiredTotal，即图例「必修合计/需修合计」；
/// * segReqEarned + segEleEarned == planEarned / requiredTotal == [ratio]，
///   即大字「计划内已修 / 需修」的百分比。
///
/// 只有 requiredTotal <= 0 时四段全为 0（与 [ratio] 为 null 同源），不出现 NaN。
Map<String, Object?> computeCreditSummary(List<Map<String, Object?>> courses) {
  // 跨来源去重：库里可能同时存在两套培养方案（例如旧的 PDF 导入 + 新的教务同步，
  // 或者两个插件各写一份）。同课程号（无课程号时同课程名）只算一次，
  // 否则「需修学分 / 必修学分」会把两份方案相加（真机：430 而非 236.5）。
  // 注意：存储层仍按来源保留各自快照（多插件契约），只在汇总时归并。
  final seenKeys = <String>{};
  final unique = <Map<String, Object?>>[];
  for (final course in courses) {
    final code = (course['courseCode'] ?? '').toString().trim();
    final name = (course['courseName'] ?? '').toString().trim();
    final key = code.isNotEmpty ? 'c:$code' : (name.isEmpty ? '' : 'n:$name');
    if (key.isEmpty || seenKeys.add(key)) unique.add(course);
  }
  courses = unique;
  final planOnly = courses.where((c) => c['inPlan'] != false).toList();
  double sum(Iterable<Map<String, Object?>> list) =>
      list.fold(0.0, (total, course) => total + _credit(course));
  final completed = courses.where(_completed).toList();
  final ongoing = courses.where(_ongoing).toList();
  final pending = planOnly
      .where((course) => !_completed(course) && !_ongoing(course))
      .toList();
  bool isRequired(Map<String, Object?> course) =>
      (course['courseType'] ?? '').toString().contains('必修');
  final planCompleted = completed
      .where((course) => course['inPlan'] != false)
      .toList();

  final earned = sum(completed);
  final ongoingCredit = sum(ongoing.where((c) => c['inPlan'] != false));
  final pendingCredit = sum(pending);
  final requiredTotal = sum(planOnly);
  final mandatoryTotal = sum(planOnly.where(isRequired));
  final requiredEarned = sum(planCompleted.where(isRequired));
  final electiveEarned = sum(planCompleted.where((c) => !isRequired(c)));
  final electiveTotal = sum(planOnly.where((c) => !isRequired(c)));
  final planEarned = requiredEarned + electiveEarned;
  final remaining = (requiredTotal - planEarned)
      .clamp(0.0, double.infinity)
      .toDouble();
  // 基准 `degree_courses.dart:217-229`：无要求时 ratio 为 null 而不是 0，
  // 缺学分同理；有要求时两者各自 clamp。missingCredits 与 remaining 同值，
  // 作为「方案缺口」独立暴露。
  final ratio = requiredTotal > 0
      ? (planEarned / requiredTotal).clamp(0.0, 1.0).toDouble()
      : null;
  final missingCredits = requiredTotal > 0 ? remaining : null;
  String text(double value) => value.toStringAsFixed(1);
  // 分段条四段：与图例/大字共用上面这一遍聚合。分类、权重、完成判定三处口径
  // 各只有一处定义（isRequired / _credit / _completed），分段条不再自己重算，
  // 因此「分段条与图例不一致」在结构上不可能发生。
  final requiredPending = (mandatoryTotal - requiredEarned)
      .clamp(0.0, double.infinity)
      .toDouble();
  final electivePending = (electiveTotal - electiveEarned)
      .clamp(0.0, double.infinity)
      .toDouble();
  // 占「需修总学分」的比例；无要求时统一为 0（与 ratio 的 null 语义分开：
  // 分段条是「块宽」，空方案下必须给 0 才能渲染成中性空轨道）。
  double share(double value) => requiredTotal > 0
      ? (value / requiredTotal).clamp(0.0, 1.0).toDouble()
      : 0.0;
  return {
    'earned': earned,
    'earnedText': text(earned),
    'ongoing': ongoingCredit,
    // 基准 `credit_page.dart:620-626`：在修为 0 时显式输出「0」，
    // 其余情况 1 位小数。
    'ongoingText': ongoingCredit > 0 ? text(ongoingCredit) : '0',
    'pending': pendingCredit,
    'pendingText': text(pendingCredit),
    'requiredTotal': requiredTotal,
    'requiredTotalText': text(requiredTotal),
    'mandatoryTotal': mandatoryTotal,
    'mandatoryTotalText': text(mandatoryTotal),
    'requiredEarned': requiredEarned,
    'requiredEarnedText': text(requiredEarned),
    'electiveEarned': electiveEarned,
    'electiveEarnedText': text(electiveEarned),
    'electiveTotal': electiveTotal,
    'electiveTotalText': text(electiveTotal),
    'planEarned': planEarned,
    'planEarnedText': text(planEarned),
    'remaining': remaining,
    'remainingText': text(remaining),
    'ratio': ratio,
    'ratioText': ratio == null ? '' : '${(ratio * 100).toStringAsFixed(1)}%',
    'missingCredits': missingCredits,
    'missingCreditsText': missingCredits == null ? '' : text(missingCredits),
    'requiredPending': requiredPending,
    'requiredPendingText': text(requiredPending),
    'electivePending': electivePending,
    'electivePendingText': text(electivePending),
    'segReqEarned': share(requiredEarned),
    'segReqPending': share(requiredPending),
    'segEleEarned': share(electiveEarned),
    'segElePending': share(electivePending),
    'courseCount': courses.length,
  };
}

/// 把学分显示为紧凑文本：整数省略小数位（1、2、7），否则 1 位小数。
String formatCreditText(double value) {
  return value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
}

/// 通用要求项匹配：只统计已完成课程（completed 或 status '4'），
/// 在「课程名 + 类别」中做关键词包含匹配；返回每项已修/要求/命中课程与合计。
Map<String, Object> computeRequirementMatches(
  List<Map<String, Object?>> courses,
  List<Map<String, Object?>> requirements,
) {
  final completed = courses.where(_completed).toList();
  final items = <Map<String, Object>>[];
  var requiredTotal = 0.0;
  var earnedCapped = 0.0;
  for (final requirement in requirements) {
    final name = (requirement['name'] ?? '').toString();
    final credit = _number(requirement['credit']);
    final note = (requirement['note'] ?? '').toString();
    final rawMatchers = requirement['matchers'];
    final matchers = <String>[
      if (rawMatchers is List)
        for (final matcher in rawMatchers)
          if (matcher.toString().isNotEmpty) matcher.toString(),
    ];
    // 证据行按 v5.1.1 `_evidence`（`credit_page.dart:496-501`）口径：
    // 同名课程只列一次，且与本项要求同名的课程不重复显示。
    final matched = <String>[];
    final seenNames = <String>{};
    var hitCount = 0;
    var earned = 0.0;
    for (final course in completed) {
      final courseName = (course['courseName'] ?? '').toString();
      final haystack = '$courseName ${course['category'] ?? ''}';
      if (!matchers.any(haystack.contains)) continue;
      hitCount += 1;
      earned += _credit(course);
      if (courseName == name) continue;
      if (!seenNames.add(courseName)) continue;
      matched.add(courseName);
    }
    final capped = earned > credit ? credit : earned;
    requiredTotal += credit;
    earnedCapped += capped;
    items.add({
      'name': name,
      'credit': credit,
      'creditText': formatCreditText(credit),
      'note': note,
      'earned': earned,
      'earnedText': formatCreditText(earned),
      // 基准 `credit_model.dart:80`：`satisfied => earned >= required`，
      // required 为 0 时视为已满足。
      'satisfied': earned >= credit,
      'matchedText': matched.join('、'),
      'matchedCount': matched.length,
      'hitCount': hitCount,
    });
  }
  final remaining = requiredTotal - earnedCapped;
  return {
    'items': items,
    'earnedTotal': earnedCapped,
    'earnedTotalText': formatCreditText(earnedCapped),
    'requiredTotal': requiredTotal,
    'requiredTotalText': formatCreditText(requiredTotal),
    'remainingText': formatCreditText(remaining > 0 ? remaining : 0.0),
  };
}

String _field(Map<String, Object?> row, String field) =>
    (row[field] ?? '').toString().trim();

/// 培养方案 × 成绩单的三态对照（v5.1.1 `computeProgress`，
/// `git show v5.1.1:lib/school/degree_courses.dart:236-291`）。
///
/// 匹配口径：
///   * 方案侧按课程号建索引，再按归一化课程名（去半角/全角空格，见
///     [normalizeDegreeKey]）建索引；
///   * 成绩侧有课程号时**优先**按课程号命中，命中不到再按课程名命中；
///   * 两边都对不上的成绩记入 `unknown`（重修、跨专业选修、方案版本不符），
///     绝不静默丢弃——这是基准 `CreditProgress.unknown` 的语义。
///
/// 学分口径与基准逐字对齐：只累加方案行上显式的 `credit`（不回退
/// `planCredit`），`requiredCredits` 取 [totalCredits]。无要求（<= 0）时
/// `ratio` 与 `missingCredits` 均为 `null`（基准
/// `degree_courses.dart:217-229`）。
Map<String, Object?> computeDegreeProgress(
  List<Map<String, Object?>> planCourses,
  List<Map<String, Object?>> grades, {
  Object? totalCredits,
  String nameField = 'courseName',
  String codeField = 'courseCode',
}) {
  final byCode = <String, Map<String, Object?>>{};
  final byName = <String, Map<String, Object?>>{};
  for (final course in planCourses) {
    final code = _field(course, codeField);
    final name = normalizeDegreeKey(_field(course, nameField));
    if (code.isNotEmpty) byCode[code] = course;
    if (name.isNotEmpty) byName[name] = course;
  }

  final doneCodes = <String>{};
  final doneNames = <String>{};
  final unknown = <String>[];
  for (final grade in grades) {
    final rawName = _field(grade, nameField);
    final code = _field(grade, codeField);
    final name = normalizeDegreeKey(rawName);
    final hit = code.isNotEmpty && byCode.containsKey(code)
        ? byCode[code]
        : (name.isEmpty ? null : byName[name]);
    if (hit == null) {
      if (rawName.isNotEmpty) unknown.add(rawName);
      continue;
    }
    final hitCode = _field(hit, codeField);
    if (hitCode.isNotEmpty) doneCodes.add(hitCode);
    final hitName = normalizeDegreeKey(_field(hit, nameField));
    if (hitName.isNotEmpty) doneNames.add(hitName);
  }

  final completed = <Map<String, Object?>>[];
  final remainingCourses = <Map<String, Object?>>[];
  var earned = 0.0;
  for (final course in planCourses) {
    final code = _field(course, codeField);
    final name = normalizeDegreeKey(_field(course, nameField));
    final done =
        (code.isNotEmpty && doneCodes.contains(code)) ||
        (name.isNotEmpty && doneNames.contains(name));
    if (done) {
      completed.add(course);
      earned += _number(course['credit']);
    } else {
      remainingCourses.add(course);
    }
  }

  final requiredCredits = totalCredits == null
      ? planCourses.fold(
          0.0,
          (total, course) => total + _number(course['credit']),
        )
      : _number(totalCredits);
  final ratio = requiredCredits > 0
      ? (earned / requiredCredits).clamp(0.0, 1.0).toDouble()
      : null;
  final gap = requiredCredits > 0 ? requiredCredits - earned : null;
  final missingCredits = gap == null ? null : (gap > 0 ? gap : 0.0);
  return {
    'hasPlan': planCourses.isNotEmpty,
    'planCount': planCourses.length,
    'requiredCredits': requiredCredits,
    'requiredCreditsText': formatCreditText(requiredCredits),
    'earnedCredits': earned,
    'earnedCreditsText': formatCreditText(earned),
    'completed': completed,
    'completedCount': completed.length,
    'remaining': remainingCourses,
    'remainingCount': remainingCourses.length,
    'unknown': unknown,
    'unknownCount': unknown.length,
    'ratio': ratio,
    'ratioText': ratio == null ? '' : '${(ratio * 100).toStringAsFixed(1)}%',
    'missingCredits': missingCredits,
    'missingCreditsText': missingCredits == null
        ? ''
        : formatCreditText(missingCredits),
  };
}

/// 按学期聚合（v5.1.1 `SemesterGroup` / `groupBySemester`，
/// `git show v5.1.1:lib/ui/credit_model.dart:114-154`）。
///
/// 分组键取 [field]（默认 `semesterName`），空值归 [unassignedLabel]
/// （默认「未安排学期」）并永远排在最后，其余按学期名倒序。
///
/// 学分口径照抄基准：`credit` 回退 `credit ?? planCredit ?? 0`，
/// 而 `completedCredit` **只累加显式 `credit`**（基准
/// `credit_model.dart:127-129` 没有 planCredit 回退）。
List<Map<String, Object?>> groupCoursesBySemester(
  List<Map<String, Object?>> courses, {
  String field = 'semesterName',
  String unassignedLabel = '未安排学期',
}) {
  final buckets = <String, List<Map<String, Object?>>>{};
  for (final course in courses) {
    final key = _field(course, field);
    buckets
        .putIfAbsent(key.isEmpty ? unassignedLabel : key, () => [])
        .add(course);
  }
  final groups = <Map<String, Object?>>[];
  for (final entry in buckets.entries) {
    final list = entry.value;
    final credit = list.fold(0.0, (total, course) => total + _credit(course));
    final completedCredit = list
        .where(_completed)
        .fold(0.0, (total, course) => total + _number(course['credit']));
    groups.add({
      'semester': entry.key,
      'credit': credit,
      'creditText': formatCreditText(credit),
      'count': list.length,
      'completedCredit': completedCredit,
      'completedCreditText': formatCreditText(completedCredit),
      'allCompleted': list.every(_completed),
      'courses': list,
    });
  }
  groups.sort((a, b) {
    final aUnassigned = a['semester'] == unassignedLabel;
    final bUnassigned = b['semester'] == unassignedLabel;
    if (aUnassigned != bUnassigned) return aUnassigned ? 1 : -1;
    if (aUnassigned) return 0;
    return (b['semester']! as String).compareTo(a['semester']! as String);
  });
  return groups;
}
