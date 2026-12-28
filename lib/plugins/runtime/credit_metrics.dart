/// 通用学分模型：按 v5.1.1 `CreditSummary` / `StudyStatus` 口径从培养方案课程计算。
///
/// 纯函数、无 IO，供 flow v2 的 `credit_summary` 调用，也便于测试向量对拍。
library;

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
/// courseCount，以及对应 *Text（学分 1 位小数、ratioText 为百分比）。
Map<String, Object> computeCreditSummary(List<Map<String, Object?>> courses) {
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
  final ratio = requiredTotal > 0
      ? (planEarned / requiredTotal).clamp(0.0, 1.0).toDouble()
      : 0.0;
  String text(double value) => value.toStringAsFixed(1);
  return {
    'earned': earned,
    'earnedText': text(earned),
    'ongoing': ongoingCredit,
    'ongoingText': text(ongoingCredit),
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
    'ratioText': '${(ratio * 100).toStringAsFixed(1)}%',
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
    final matched = <String>[];
    var earned = 0.0;
    for (final course in completed) {
      final haystack =
          '${course['courseName'] ?? ''} ${course['category'] ?? ''}';
      if (matchers.any(haystack.contains)) {
        matched.add((course['courseName'] ?? '').toString());
        earned += _credit(course);
      }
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
      'satisfied': credit > 0 && earned >= credit,
      'matchedText': matched.join('、'),
      'matchedCount': matched.length,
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
