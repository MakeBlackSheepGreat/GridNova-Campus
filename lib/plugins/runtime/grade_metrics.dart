/// 通用成绩统计算子：按 v5.1.1 口径从只读成绩记录计算统计、分布与学期趋势。
///
/// 纯函数、无 IO，供声明式 flow 的 `grade_stats` / `grade_analysis` 调用，
/// 也便于用测试向量直接对拍。
library;

double _doubleOf(Object? raw) {
  if (raw is num) return raw.toDouble();
  if (raw is String) return double.tryParse(raw.trim()) ?? 0;
  return 0;
}

double? _nullableDouble(Object? raw) {
  if (raw is num) return raw.toDouble();
  if (raw is String) return double.tryParse(raw.trim());
  return null;
}

/// 有效绩点：有教务原始绩点时优先采用；否则按五分制公式换算。
double effectiveGradePointOf(Map<String, Object?> grade) {
  final point = _nullableDouble(grade['gradePoint']);
  if (point != null) return point;
  final score = _nullableDouble(grade['score']);
  if (score == null) return 0;
  if (score < 60) return 0;
  return (score / 10 - 5).clamp(0.0, 5.0).toDouble();
}

/// 是否通过：有分数看分数；文字成绩按及格/不及格与优秀/良好等关键词判定。
bool passedOf(Map<String, Object?> grade) {
  final flag = grade['passed'];
  if (flag is bool) return flag;
  final score = _nullableDouble(grade['score']);
  if (score != null) return score >= 60;
  final text = (grade['scoreText'] ?? '').toString();
  if (text.contains('不及格') || text.contains('未通过') || text.contains('不合格')) {
    return false;
  }
  if (text.contains('及格') || text.contains('通过') || text.contains('合格')) {
    return true;
  }
  const excellent = ['优秀', '良好', '中等', 'A', 'B', 'C'];
  return excellent.any(text.contains);
}

/// 统计输出字段：
/// gpa / gpaText / weightedAverage / weightedAverageText / requiredGpa /
/// requiredGpaText / totalCredit / totalCreditText / earnedCredit /
/// earnedCreditText / failedCount / courseCount。
Map<String, Object> computeGradeStats(List<Map<String, Object?>> grades) {
  var totalCredit = 0.0;
  var earnedCredit = 0.0;
  var weightedPoints = 0.0;
  var gradedCredit = 0.0;
  var hundredScaleSum = 0.0;
  var hundredScaleCredit = 0.0;
  var failedCount = 0;

  var requiredPoints = 0.0;
  var requiredCredit = 0.0;
  var simulationCredits = 0.0;
  var simulationPoints = 0.0;

  for (final grade in grades) {
    final credit = _doubleOf(grade['credit']);
    totalCredit += credit;
    final passed = passedOf(grade);
    if (passed) earnedCredit += credit;
    if (!passed) failedCount++;
    final point = effectiveGradePointOf(grade);
    if (point > 0) {
      weightedPoints += point * credit;
      gradedCredit += credit;
    }
    final score = _nullableDouble(grade['score']);
    if (score != null && credit > 0) {
      hundredScaleSum += score * credit;
      hundredScaleCredit += credit;
    }
    final gradePoint = _nullableDouble(grade['gradePoint']);
    if (credit > 0 && (score != null || gradePoint != null)) {
      simulationCredits += credit;
      simulationPoints += point * credit;
    }
    final typeText = '${grade['courseType'] ?? ''}${grade['nature'] ?? ''}';
    if (!typeText.contains('必修')) continue;
    if (credit <= 0 || point <= 0) continue;
    requiredPoints += point * credit;
    requiredCredit += credit;
  }

  final gpa = gradedCredit > 0 ? weightedPoints / gradedCredit : 0.0;
  final weightedAverage = hundredScaleCredit > 0
      ? hundredScaleSum / hundredScaleCredit
      : 0.0;
  final requiredGpa = requiredCredit > 0
      ? requiredPoints / requiredCredit
      : 0.0;
  return {
    'gpa': gpa,
    'gpaText': gpa.toStringAsFixed(2),
    'weightedAverage': weightedAverage,
    'weightedAverageText': weightedAverage.toStringAsFixed(1),
    'requiredGpa': requiredGpa,
    'requiredGpaText': requiredGpa.toStringAsFixed(2),
    'requiredCredit': requiredCredit,
    'totalCredit': totalCredit,
    'totalCreditText': totalCredit.toStringAsFixed(1),
    'earnedCredit': earnedCredit,
    'earnedCreditText': earnedCredit.toStringAsFixed(1),
    'failedCount': failedCount,
    'courseCount': grades.length,
    'simCredits': simulationCredits,
    'simCreditsText': simulationCredits.toStringAsFixed(1),
    'simGpa': simulationCredits > 0
        ? simulationPoints / simulationCredits
        : 0.0,
  };
}

Map<String, Object?> explainGradeCalculationOf(Map<String, Object?> grade) {
  final credit = _doubleOf(grade['credit']);
  final courseName = (grade['courseName'] ?? '').toString();
  if (credit <= 0) {
    return {
      'courseName': courseName,
      'credit': credit,
      'included': false,
      'weight': null,
      'explanation': '学分为零或缺失，不计入学分加权统计',
    };
  }
  final score = _nullableDouble(grade['score']);
  final gradePoint = _nullableDouble(grade['gradePoint']);
  if (score == null && gradePoint == null) {
    return {
      'courseName': courseName,
      'credit': credit,
      'included': false,
      'weight': null,
      'explanation': '成绩为文字状态，且没有教务绩点，不计入数值绩点',
    };
  }
  final String source;
  if (gradePoint != null) {
    source = '采用教务系统提供的原始绩点';
  } else if (score! < 60) {
    source = '成绩低于 60，按学校五分制公式计为 0';
  } else {
    source = '按学校五分制公式“成绩 / 10 - 5”换算';
  }
  return {
    'courseName': courseName,
    'credit': credit,
    'included': true,
    'weight': effectiveGradePointOf(grade) * credit,
    'explanation': '$source；按 $credit 学分加权',
  };
}

/// 成绩分布分桶结果。
///
/// 字段与 v5.1.1 `gradeDistribution` 的分桶一一对应；[nonNumeric] 汇总
/// 缺失分数以及越界分数（<0 或 >100），它们不落到任何分数区间里。
class GradeDistributionCounts {
  const GradeDistributionCounts({
    required this.bucket90,
    required this.bucket80,
    required this.bucket70,
    required this.bucket60,
    required this.bucketFail,
    required this.nonNumeric,
  });

  final int bucket90;
  final int bucket80;
  final int bucket70;
  final int bucket60;
  final int bucketFail;
  final int nonNumeric;

  /// 落在某个百分制区间里的记录数。
  int get numericCount =>
      bucket90 + bucket80 + bucket70 + bucket60 + bucketFail;

  Map<String, int> toMap() => {
    'bucket90': bucket90,
    'bucket80': bucket80,
    'bucket70': bucket70,
    'bucket60': bucket60,
    'bucketFail': bucketFail,
    'nonNumeric': nonNumeric,
  };
}

/// 按 v5.1.1 `gradeDistribution` 口径统计分数分布。
///
/// 100 分归入 90–100；60 分归入 60–69；越界分数与缺失分数计入非数值。
GradeDistributionCounts gradeDistributionCounts(
  Iterable<Map<String, Object?>> grades,
) {
  const ranges = [
    ('bucket90', 90.0, 100.0),
    ('bucket80', 80.0, 90.0),
    ('bucket70', 70.0, 80.0),
    ('bucket60', 60.0, 70.0),
    ('bucketFail', 0.0, 60.0),
  ];
  final counts = {for (final range in ranges) range.$1: 0};
  var nonNumeric = 0;
  for (final grade in grades) {
    final score = _nullableDouble(grade['score']);
    if (score == null || score < 0 || score > 100) {
      nonNumeric++;
      continue;
    }
    for (var index = 0; index < ranges.length; index++) {
      final range = ranges[index];
      if (score >= range.$2 && score < range.$3 ||
          index == 0 && score == range.$3) {
        counts[range.$1] = counts[range.$1]! + 1;
        break;
      }
    }
  }
  return GradeDistributionCounts(
    bucket90: counts['bucket90']!,
    bucket80: counts['bucket80']!,
    bucket70: counts['bucket70']!,
    bucket60: counts['bucket60']!,
    bucketFail: counts['bucketFail']!,
    nonNumeric: nonNumeric,
  );
}

/// 分析输出字段：bucket90 / bucket80 / bucket70 / bucket60 / bucketFail /
/// nonNumeric / trend / trendCount。trend 每项含 semesterId、count、
/// credit、creditText、gpa、gpaText、weightedAverage、weightedAverageText。
Map<String, Object?> computeGradeAnalysis(List<Map<String, Object?>> grades) {
  final counts = gradeDistributionCounts(grades);

  final grouped = <String, List<Map<String, Object?>>>{};
  for (final grade in grades) {
    final semesterId = (grade['semesterId'] ?? '').toString();
    grouped.putIfAbsent(semesterId, () => []).add(grade);
  }
  final semesterIds = grouped.keys.toList()..sort();
  final trend = <Map<String, Object>>[];
  for (final semesterId in semesterIds) {
    final included = grouped[semesterId]!.where((grade) {
      final credit = _doubleOf(grade['credit']);
      return credit > 0 &&
          (_nullableDouble(grade['score']) != null ||
              _nullableDouble(grade['gradePoint']) != null);
    }).toList();
    final credit = included.fold<double>(
      0,
      (sum, grade) => sum + _doubleOf(grade['credit']),
    );
    if (credit == 0) continue;
    final points = included.fold<double>(
      0,
      (sum, grade) =>
          sum + effectiveGradePointOf(grade) * _doubleOf(grade['credit']),
    );
    var weightedSum = 0.0;
    var weightedCredit = 0.0;
    for (final grade in included) {
      final score = _nullableDouble(grade['score']);
      if (score == null) continue;
      final itemCredit = _doubleOf(grade['credit']);
      weightedSum += score * itemCredit;
      weightedCredit += itemCredit;
    }
    final gpa = points / credit;
    final average = weightedCredit == 0 ? 0.0 : weightedSum / weightedCredit;
    trend.add({
      'semesterId': semesterId,
      'count': included.length,
      'credit': credit,
      'creditText': credit.toStringAsFixed(1),
      'gpa': gpa,
      'gpaText': gpa.toStringAsFixed(2),
      'weightedAverage': average,
      'weightedAverageText': average.toStringAsFixed(1),
    });
  }

  Map<String, Object?>? recentComparison;
  if (trend.length >= 2) {
    final from = trend[trend.length - 2];
    final to = trend.last;
    recentComparison = {
      'fromSemesterId': from['semesterId'],
      'toSemesterId': to['semesterId'],
      'fromGpa': from['gpa'],
      'toGpa': to['gpa'],
      'fromGpaText': from['gpaText'],
      'toGpaText': to['gpaText'],
      'fromWeightedAverage': from['weightedAverage'],
      'toWeightedAverage': to['weightedAverage'],
      'fromWeightedAverageText': from['weightedAverageText'],
      'toWeightedAverageText': to['weightedAverageText'],
      'gpaLine':
          '${from['semesterId']}  ${from['gpaText']} → '
          '${to['semesterId']}  ${to['gpaText']}',
      'weightedLine':
          '加权均分 ${from['weightedAverageText']} → '
          '${to['weightedAverageText']}',
    };
  }
  final explanations = <Map<String, Object?>>[
    for (final grade in grades.take(5)) explainGradeCalculationOf(grade),
  ];

  return {
    ...counts.toMap(),
    'trend': trend,
    'trendCount': trend.length,
    'recentComparison': recentComparison,
    'hasRecentComparison': recentComparison != null,
    'recentGpaLine': recentComparison?['gpaLine'] ?? '',
    'recentWeightedLine': recentComparison?['weightedLine'] ?? '',
    'explanations': explanations,
  };
}
