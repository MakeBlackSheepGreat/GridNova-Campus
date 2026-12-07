/// 官方学位课名单。
///
/// ## 为什么需要它
///
/// 教务系统的培养方案接口（`xsxyqk_cxJxzxjhxfyqKcxx.html`）只返回：
///
/// ```
/// KCMC 课程名 · KCH 代码 · XF 学分 · JHXF 计划学分
/// KCXZMC 课程性质（必修/限选/任选）· KCLBMC 课程类别
/// XDZT 修读状态 · CJ 成绩 · SFJHKC 是否计划课程
/// ```
///
/// **没有「学位课」字段。** 官方名单只存在于各学院发布的培养方案文档里。
///
/// 以前的做法是按「必修」推断，结果几乎所有必修课都被标成学位课——
/// 比真实名单多得多。标错比不标更糟：学生会按错的名单去算学位绩点。
///
/// 现在改成：**有官方数据才标，没有就不标。**
///
/// ## 数据从哪来
///
/// `tools/swust_plans/`：学院索引 + 抓取脚本 + PDF 解析脚本，
/// 产物落到 `assets/plans/swust/`。详见那里的 README。
library;

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../data/models.dart';

/// 一条学位课记录。
class DegreeCourse {
  const DegreeCourse({
    this.code,
    required this.name,
    this.credit,
  });

  /// 课程代码。教务系统有时不给，可能为 null。
  final String? code;

  /// 课程名称。匹配主要靠它。
  final String name;

  final double? credit;

  factory DegreeCourse.fromJson(Map<String, dynamic> j) => DegreeCourse(
        code: (j['code'] as String?)?.trim(),
        name: (j['name'] as String? ?? '').trim(),
        credit: (j['credit'] as num?)?.toDouble(),
      );
}

/// 某个专业的一份培养方案。
class DegreeCoursePlan {
  const DegreeCoursePlan({
    required this.major,
    this.college,
    this.version,
    required this.courses,
  });

  final String major;
  final String? college;

  /// 培养方案版本，如 `2024`。不同年级的学位课不同，所以必须带。
  final String? version;

  final List<DegreeCourse> courses;

  factory DegreeCoursePlan.fromJson(Map<String, dynamic> j) => DegreeCoursePlan(
        major: (j['major'] as String? ?? '').trim(),
        college: (j['college'] as String?)?.trim(),
        version: (j['version'] as String?)?.trim(),
        courses: [
          for (final c in (j['degreeCourses'] as List? ?? const []))
            if (c is Map<String, dynamic>) DegreeCourse.fromJson(c),
        ],
      );
}

/// 已内置的学位课名单。
///
/// 全局单例：名单是静态数据，跟用户数据无关，不需要进 AppState。
/// 启动时 [load] 一次即可，之后同步查询。
class DegreeCourseCatalog {
  DegreeCourseCatalog._(this._plans);

  /// 资产清单。新增方案文件要在这里登记——Flutter 不支持目录枚举，
  /// 只能显式列出。
  ///
  /// 现在为空：培养方案 PDF 还没抓下来（本机到 *.swust.edu.cn 的 SSL
  /// 全部失败），所以官方名单尚未内置。抓取与解析流程见
  /// tools/swust_plans/README.md；拿到 JSON 后把路径填到这里即可。
  static const List<String> _assetFiles = [
    // 'assets/plans/swust/计算机科学与技术.json',
    // 'assets/plans/swust/软件工程.json',
  ];

  static DegreeCourseCatalog _instance = DegreeCourseCatalog._(const []);

  static DegreeCourseCatalog get instance => _instance;

  final List<DegreeCoursePlan> _plans;

  bool get isEmpty => _plans.isEmpty;

  List<DegreeCoursePlan> get plans => List.unmodifiable(_plans);

  /// 从 assets 读全部方案。读失败不抛，退化成空目录。
  static Future<DegreeCourseCatalog> load() async {
    final plans = <DegreeCoursePlan>[];
    for (final path in _assetFiles) {
      try {
        final text = await rootBundle.loadString(path);
        final json = jsonDecode(text) as Map<String, dynamic>;
        plans.add(DegreeCoursePlan.fromJson(json));
      } catch (_) {
        // 单个文件坏了不影响其他专业。
      }
    }
    _instance = DegreeCourseCatalog._(plans);
    return _instance;
  }

  /// 直接构造（测试用）。
  static DegreeCourseCatalog fromPlans(List<DegreeCoursePlan> plans) =>
      DegreeCourseCatalog._(plans);

  /// 这门课是不是学位课。
  ///
  /// 匹配顺序：课程代码 → 课程名。
  ///
  /// 教务系统经常不给课程代码（`courseCode` 为 null），所以名字是主力。
  /// 名字比对前统一去掉空白和全角空格——培养方案 PDF 里常有换行和
  /// 「高等数学 A[1]」这种带空格的写法，教务系统里是「高等数学A[1]」。
  bool isDegreeCourse(GradeRecord grade) {
    if (_plans.isEmpty) return false;

    final code = grade.courseCode?.trim();
    final name = _norm(grade.courseName);
    if (name.isEmpty) return false;

    for (final plan in _plans) {
      for (final c in plan.courses) {
        if (code != null && code.isNotEmpty && c.code != null) {
          if (c.code == code) return true;
        }
        if (_norm(c.name) == name) return true;
      }
    }
    return false;
  }

  /// 去掉所有空白（含全角空格）后比较。
  static String _norm(String s) =>
      s.replaceAll(RegExp(r'[\s\u3000]+'), '').trim();
}
