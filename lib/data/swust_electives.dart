import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;

/// 校本素质选修课（含美育标识）的内置历史数据。
///
/// 这些数据来自选课系统的「素质选修课」页签：`美育课程` 这个属性**只在选课期**
/// 的课程列表里出现，教务的成绩 / 培养方案 / 学业情况三个入口都没有，
/// 选课期一过就再也取不到，所以抓下来随包内置（抓取说明见
/// `docs/acceptance/swust-electives-2026-2027-2.md`）。
class SwustElectiveCourse {
  const SwustElectiveCourse({
    required this.code,
    required this.name,
    required this.credit,
    required this.attribute,
    required this.isAesthetic,
  });

  final String code;
  final String name;
  final double? credit;

  /// 教务给的课程属性原文，例如 `美育课程`。
  final String attribute;

  /// 是否美育课（属性或课程名里带「美育」）。
  final bool isAesthetic;

  factory SwustElectiveCourse.fromJson(Map<String, Object?> json) =>
      SwustElectiveCourse(
        code: (json['code'] as String? ?? '').trim(),
        name: (json['name'] as String? ?? '').trim(),
        credit: (json['credit'] as num?)?.toDouble(),
        attribute: (json['attribute'] as String? ?? '').trim(),
        isAesthetic: json['isAesthetic'] as bool? ?? false,
      );

  Map<String, Object?> toJson() => {
    'code': code,
    'name': name,
    'credit': credit,
    'attribute': attribute,
    'isAesthetic': isAesthetic,
  };
}

/// 一份内置数据集的元信息 + 课程。
class SwustElectiveDataset {
  const SwustElectiveDataset({
    required this.term,
    required this.round,
    required this.capturedAt,
    required this.note,
    required this.courses,
  });

  final String term;
  final String round;
  final String capturedAt;
  final String note;
  final List<SwustElectiveCourse> courses;

  List<SwustElectiveCourse> get aestheticCourses =>
      courses.where((course) => course.isAesthetic).toList(growable: false);

  factory SwustElectiveDataset.fromJson(Map<String, Object?> json) {
    final source = (json['source'] as Map?)?.cast<String, Object?>() ?? {};
    final rawCourses = (json['courses'] as List?) ?? const [];
    return SwustElectiveDataset(
      term: source['term'] as String? ?? '',
      round: source['round'] as String? ?? '',
      capturedAt: source['capturedAt'] as String? ?? '',
      note: source['note'] as String? ?? '',
      courses: [
        for (final raw in rawCourses)
          if (raw is Map) SwustElectiveCourse.fromJson(raw.cast<String, Object?>()),
      ],
    );
  }
}

/// 内置素质选修课数据集的加载入口。
class SwustElectives {
  const SwustElectives._();

  /// 当前随包内置的数据文件（按学期命名，新增学期时并列加文件即可）。
  static const String assetPath =
      'assets/swust/electives/swust-electives-2026-2027-2.json';

  /// 读并解析内置数据集；读不到时返回 null，调用方按「没有内置数据」处理。
  static Future<SwustElectiveDataset?> load({AssetBundle? bundle}) async {
    try {
      final raw = await (bundle ?? rootBundle).loadString(assetPath);
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return SwustElectiveDataset.fromJson(decoded.cast<String, Object?>());
    } on Object {
      return null;
    }
  }
}
