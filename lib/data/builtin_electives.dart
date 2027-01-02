import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;

/// 校本选课数据里的一个教学班。
class BuiltinClassSection {
  const BuiltinClassSection({
    required this.classCode,
    required this.teachers,
    required this.titles,
    required this.time,
    required this.place,
    required this.college,
    required this.nature,
    required this.capacity,
  });

  final String classCode;
  final String teachers;
  final String titles;
  final String time;
  final String place;
  final String college;
  final String nature;
  final String capacity;

  factory BuiltinClassSection.fromJson(Map<String, Object?> json) =>
      BuiltinClassSection(
        classCode: (json['classCode'] as String? ?? '').trim(),
        teachers: (json['teachers'] as String? ?? '').trim(),
        titles: (json['titles'] as String? ?? '').trim(),
        time: (json['time'] as String? ?? '').trim(),
        place: (json['place'] as String? ?? '').trim(),
        college: (json['college'] as String? ?? '').trim(),
        nature: (json['nature'] as String? ?? '').trim(),
        capacity: (json['capacity'] as String? ?? '').trim(),
      );
}

/// 一门课（素质选修 / 体育项目）+ 它在本轮次的教学班。
class BuiltinElectiveCourse {
  const BuiltinElectiveCourse({
    required this.code,
    required this.name,
    required this.credit,
    required this.attribute,
    required this.isAesthetic,
    required this.classes,
  });

  final String code;
  final String name;
  final double? credit;

  /// 教务给的课程属性原文，例如 `美育课程`。
  final String attribute;

  /// 是否美育课（属性或课程名里带「美育」）。
  final bool isAesthetic;

  final List<BuiltinClassSection> classes;

  factory BuiltinElectiveCourse.fromJson(Map<String, Object?> json) {
    final rawClasses = (json['classes'] as List?) ?? const [];
    return BuiltinElectiveCourse(
      code: (json['code'] as String? ?? '').trim(),
      name: (json['name'] as String? ?? '').trim(),
      credit: (json['credit'] as num?)?.toDouble(),
      attribute: (json['attribute'] as String? ?? '').trim(),
      isAesthetic: json['isAesthetic'] as bool? ?? false,
      classes: [
        for (final raw in rawClasses)
          if (raw is Map)
            BuiltinClassSection.fromJson(raw.cast<String, Object?>()),
      ],
    );
  }
}

/// 一份内置选课数据集：来源元信息 + 素质选修课 + 体育项目。
class BuiltinElectiveDataset {
  const BuiltinElectiveDataset({
    required this.term,
    required this.round,
    required this.capturedAt,
    required this.note,
    required this.electiveCourses,
    required this.peCourses,
  });

  final String term;
  final String round;
  final String capturedAt;
  final String note;
  final List<BuiltinElectiveCourse> electiveCourses;
  final List<BuiltinElectiveCourse> peCourses;

  List<BuiltinElectiveCourse> get aestheticCourses => electiveCourses
      .where((course) => course.isAesthetic)
      .toList(growable: false);

  /// 全部教学班条数（素质选修 + 体育项目）。
  int get classSectionCount =>
      electiveCourses.fold<int>(0, (sum, c) => sum + c.classes.length) +
      peCourses.fold<int>(0, (sum, c) => sum + c.classes.length);

  factory BuiltinElectiveDataset.fromJson(Map<String, Object?> json) {
    final source = (json['source'] as Map?)?.cast<String, Object?>() ?? {};
    List<BuiltinElectiveCourse> parse(String key) {
      final raw = (json[key] as List?) ?? const [];
      return [
        for (final item in raw)
          if (item is Map)
            BuiltinElectiveCourse.fromJson(item.cast<String, Object?>()),
      ];
    }

    return BuiltinElectiveDataset(
      term: source['term'] as String? ?? '',
      round: source['round'] as String? ?? '',
      capturedAt: source['capturedAt'] as String? ?? '',
      note: source['note'] as String? ?? '',
      electiveCourses: parse('electiveCourses'),
      peCourses: parse('peCourses'),
    );
  }
}

/// 内置素质选修课 / 体育项目数据的加载入口。
///
/// 这些数据来自选课系统：`美育课程` 属性、各教学班的教师/时间/地点
/// **只在选课期可见**，教务的成绩与培养方案入口都没有，选课期一过就取不到，
/// 所以抓下来随包内置（抓取说明见 `docs/acceptance/electives-2026-2027-2.md`）。
class BuiltinElectives {
  const BuiltinElectives._();

  static const String assetPath =
      'assets/builtin/electives/2026-2027-2.json';

  static Future<BuiltinElectiveDataset?> load({AssetBundle? bundle}) async {
    try {
      final raw = await (bundle ?? rootBundle).loadString(assetPath);
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return BuiltinElectiveDataset.fromJson(decoded.cast<String, Object?>());
    } on Object {
      return null;
    }
  }
}