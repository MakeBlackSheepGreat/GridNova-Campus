/// 全部本科专业与方案覆盖情况。
///
/// 用户最常问的是「为什么我这个专业看不到方案」——所以把 77 个专业
/// 全列出来，有的标出课程数和版本，没的直接写「暂无」，比让用户对着
/// 空页面猜要好。
library;

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// 一个专业的覆盖状态。
class MajorCoverage {
  const MajorCoverage({
    required this.name,
    required this.covered,
    this.versions = const [],
    this.courses = 0,
  });

  final String name;
  final bool covered;
  final List<String> versions;
  final int courses;

  factory MajorCoverage.fromJson(Map<String, dynamic> j) => MajorCoverage(
    name: (j['name'] as String? ?? '').trim(),
    covered: j['covered'] as bool? ?? false,
    versions: [
      for (final v in (j['versions'] as List? ?? const []))
        if (v is String && v.isNotEmpty) v,
    ],
    courses: (j['courses'] as num?)?.toInt() ?? 0,
  );
}

/// 一个学院下的专业。
class CollegeCoverage {
  const CollegeCoverage({required this.name, required this.majors});

  final String name;
  final List<MajorCoverage> majors;

  int get coveredCount => majors.where((m) => m.covered).length;

  factory CollegeCoverage.fromJson(Map<String, dynamic> j) => CollegeCoverage(
    name: (j['name'] as String? ?? '').trim(),
    majors: [
      for (final m in (j['majors'] as List? ?? const []))
        if (m is Map<String, dynamic>) MajorCoverage.fromJson(m),
    ],
  );
}

/// 覆盖清单。
class CoverageCatalog {
  CoverageCatalog._(this.colleges);

  static CoverageCatalog _instance = CoverageCatalog._(const []);

  static CoverageCatalog get instance => _instance;

  final List<CollegeCoverage> colleges;

  bool get isEmpty => colleges.isEmpty;

  int get totalMajors => colleges.fold(0, (s, c) => s + c.majors.length);

  int get coveredMajors => colleges.fold(0, (s, c) => s + c.coveredCount);

  static Future<CoverageCatalog> load() async {
    try {
      final text = await rootBundle.loadString(
        'assets/plans/swust_majors.json',
      );
      final json = jsonDecode(text) as Map<String, dynamic>;
      final list = <CollegeCoverage>[
        for (final c in (json['colleges'] as List? ?? const []))
          if (c is Map<String, dynamic>) CollegeCoverage.fromJson(c),
      ];
      _instance = CoverageCatalog._(list);
    } catch (_) {
      _instance = CoverageCatalog._(const []);
    }
    return _instance;
  }

  /// 测试用。
  static void replaceForTest(List<CollegeCoverage> list) {
    _instance = CoverageCatalog._(list);
  }
}
