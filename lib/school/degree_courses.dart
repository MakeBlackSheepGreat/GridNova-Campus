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
    this.semester,
    this.hours,
    this.isDegree,
  });

  /// 课程代码。教务系统有时不给，可能为 null。
  final String? code;

  /// 课程名称。匹配主要靠它。
  final String name;

  final double? credit;

  /// 开课学期。培养方案里有，教务系统成绩单里没有。
  final int? semester;

  /// 总学时。
  final int? hours;

  /// 是不是学位课。
  ///
  /// 这个标记只在培养方案 PDF 的课程表里有——教务系统的接口不返回它。
  /// 数据源是下册合订本（第 9 列「学位课 Degree Course」），用
  /// Xiaomi-OCR-0 的 OTSL 输出提取，因为 rapidocr 的碎片行读不出列位置。
  ///
  /// null 表示**不知道**（那份方案没有这一列），false 表示确认不是。
  /// 两者不能混——不知道的时候不该去猜。
  final bool? isDegree;

  factory DegreeCourse.fromJson(Map<String, dynamic> j) => DegreeCourse(
    code: (j['code'] as String?)?.trim(),
    name: (j['name'] as String? ?? '').trim(),
    credit: (j['credit'] as num?)?.toDouble(),
    semester: (j['semester'] as num?)?.toInt(),
    hours: (j['hours'] as num?)?.toInt(),
    isDegree: j['isDegree'] as bool?,
  );
}

/// 某个专业的一份培养方案。
///
/// 两类课程分开存：
///
/// - [allCourses] 整份课程表，用来算学分进度、排「还差哪些课」
/// - [courses] 只有**官方认定的学位课**，用来标成绩单
///
/// 早先只有 [courses]（学位课），因为培养方案 PDF 拿不到。现在拿得到整份
/// 课程表了，但 PDF 里「学位课」那一列解析器还没提取，所以 [courses] 暂时
/// 是空的——**宁可空着也不按必修去猜**，标错的学位课比不标更糟。
class DegreeCoursePlan {
  const DegreeCoursePlan({
    required this.major,
    this.college,
    this.version,
    this.courses = const [],
    this.allCourses = const [],
    this.totalCredits,
  });

  final String major;
  final String? college;

  /// 培养方案版本，如 `2024`。不同年级的学位课不同，所以必须带。
  final String? version;

  /// 官方学位课。当前为空，见类注释。
  final List<DegreeCourse> courses;

  /// 整份课程表。
  final List<DegreeCourse> allCourses;

  /// 方案要求的总学分。
  final double? totalCredits;

  /// 从课程表里筛出学位课。
  ///
  /// 优先用 [allCourses] 上的 isDegree 标记；老格式（只存学位课名单）
  /// 没有这个标记，就退回 [courses] 字段。
  List<DegreeCourse> get degreeCourses {
    final marked = allCourses.where((c) => c.isDegree == true).toList();
    return marked.isNotEmpty ? marked : courses;
  }

  /// 按学期分组的课程表。
  Map<int, List<DegreeCourse>> get bySemester {
    final m = <int, List<DegreeCourse>>{};
    for (final c in allCourses) {
      final s = c.semester;
      if (s == null) continue;
      (m[s] ??= []).add(c);
    }
    return m;
  }

  factory DegreeCoursePlan.fromJson(Map<String, dynamic> j) {
    List<DegreeCourse> read(String key) => [
      for (final c in (j[key] as List? ?? const []))
        if (c is Map<String, dynamic>) DegreeCourse.fromJson(c),
    ];
    return DegreeCoursePlan(
      major: (j['major'] as String? ?? '').trim(),
      college: (j['college'] as String?)?.trim(),
      version: (j['version'] as String?)?.trim(),
      courses: read('degreeCourses'),
      allCourses: read('courses'),
      totalCredits: (j['totalCredits'] as num?)?.toDouble(),
    );
  }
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
    'assets/plans/swust/中国语言文学类-2024.json',
    'assets/plans/swust/人工智能-v0.json',
    'assets/plans/swust/会计学-2024.json',
    'assets/plans/swust/信息与控制工程学院202-2026.json',
    'assets/plans/swust/信息安全-2019.json',
    'assets/plans/swust/信息安全-2024.json',
    'assets/plans/swust/信息安全-v0.json',
    'assets/plans/swust/信息管理与信息系统-2024.json',
    'assets/plans/swust/储能科学与工程-2024.json',
    'assets/plans/swust/储能科学与工程-2026.json',
    'assets/plans/swust/储能科学与工程-v0.json',
    'assets/plans/swust/功能材料-2024.json',
    'assets/plans/swust/医学影像技术-2024.json',
    'assets/plans/swust/医学影像技术-2026.json',
    'assets/plans/swust/国际经济与贸易-2024.json',
    'assets/plans/swust/土木大类培养-2019.json',
    'assets/plans/swust/土木工程-2024.json',
    'assets/plans/swust/外国语言文学类-2024.json',
    'assets/plans/swust/工商管理-2024.json',
    'assets/plans/swust/工程力学-2019.json',
    'assets/plans/swust/广播电视学-2024.json',
    'assets/plans/swust/应用化学-2019.json',
    'assets/plans/swust/应用化学-2024.json',
    'assets/plans/swust/应用化学-2026.json',
    'assets/plans/swust/应用心理学-2024.json',
    'assets/plans/swust/应用心理学-2026.json',
    'assets/plans/swust/建筑大类本科-2019.json',
    'assets/plans/swust/思想政治教育-2024.json',
    'assets/plans/swust/数学与应用数学-v0.json',
    'assets/plans/swust/数据科学与大数据技术-2025.json',
    'assets/plans/swust/日语-2024.json',
    'assets/plans/swust/机械设计制造及其自动化-v0.json',
    'assets/plans/swust/材料成型及控制工程-2019.json',
    'assets/plans/swust/材料物理-2024.json',
    'assets/plans/swust/材料科学与工程-2024.json',
    'assets/plans/swust/材料科学与工程-2026.json',
    'assets/plans/swust/核工程与核技术-v0.json',
    'assets/plans/swust/法学-2024.json',
    'assets/plans/swust/物流管理-2024.json',
    'assets/plans/swust/物联网工程-v0.json',
    'assets/plans/swust/生物医学工程-2024.json',
    'assets/plans/swust/生物医学工程-2026.json',
    'assets/plans/swust/电子信息工程-v0.json',
    'assets/plans/swust/电子商务-2024.json',
    'assets/plans/swust/电气工程及其自动化-v0.json',
    'assets/plans/swust/管理科学与工程大-2021.json',
    'assets/plans/swust/经济学-2024.json',
    'assets/plans/swust/能源化学工程-2019.json',
    'assets/plans/swust/能源化学工程-2024.json',
    'assets/plans/swust/西班牙语-2024.json',
    'assets/plans/swust/计算机科学与技术-2024.json',
    'assets/plans/swust/计算机科学与技术-v0.json',
    'assets/plans/swust/计算机类-2024.json',
    'assets/plans/swust/设计学类-2024.json',
    'assets/plans/swust/软件工程-2019.json',
    'assets/plans/swust/软件工程-2024.json',
    'assets/plans/swust/通信工程-v0.json',
    'assets/plans/swust/音乐表演-2024.json',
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

  /// 替换全局单例（widget 测试用）。
  static void replaceForTest(List<DegreeCoursePlan> plans) {
    _instance = DegreeCourseCatalog._(plans);
  }

  /// 还原成空目录。
  static void resetForTest() {
    _instance = DegreeCourseCatalog._(const []);
  }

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
      for (final c in plan.degreeCourses) {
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

  /// 找出与专业名匹配的方案。
  ///
  /// 教务系统的专业名和培养方案的写法常有出入（「计算机科学与技术」对
  /// 「计算机类」），所以双向包含都算命中，取名字最长的那个。
  DegreeCoursePlan? planFor(String? major) {
    if (major == null) return null;
    final target = _norm(major);
    if (target.isEmpty) return null;
    DegreeCoursePlan? best;
    for (final p in _plans) {
      final name = _norm(p.major);
      if (name.isEmpty) continue;
      if (name == target) return p;
      if (target.contains(name) || name.contains(target)) {
        if (best == null || name.length > _norm(best.major).length) best = p;
      }
    }
    return best;
  }
}

/// 一份培养方案对照成绩单算出来的进度。
class CreditProgress {
  const CreditProgress({
    required this.plan,
    required this.requiredCredits,
    required this.earnedCredits,
    required this.completed,
    required this.remaining,
    required this.unknown,
  });

  final DegreeCoursePlan plan;

  /// 方案要求的总学分。PDF 里没读到就是 null。
  final double? requiredCredits;

  /// 按方案课程表算出的已修学分。
  final double earnedCredits;

  /// 成绩单里能对上方案的课。
  final List<DegreeCourse> completed;

  /// 方案里有、成绩单里没有的课。
  final List<DegreeCourse> remaining;

  /// 成绩单里有、方案里对不上的课（重修、跨专业选修、方案版本不符）。
  final List<String> unknown;

  double? get ratio {
    final r = requiredCredits;
    if (r == null || r <= 0) return null;
    return (earnedCredits / r).clamp(0.0, 1.0);
  }

  /// 还差多少学分。
  double? get missingCredits {
    final r = requiredCredits;
    if (r == null) return null;
    final v = r - earnedCredits;
    return v > 0 ? v : 0;
  }
}

/// 把方案课程表和成绩单对一遍。
///
/// 匹配先把课程代码对齐，代码对不上再比课程名（去掉空白和全角空格）。
/// 教务系统经常不给课程代码，所以名字是主力。
CreditProgress computeProgress(
  DegreeCoursePlan plan,
  Iterable<GradeRecord> grades,
) {
  final byCode = <String, DegreeCourse>{};
  final byName = <String, DegreeCourse>{};
  for (final c in plan.allCourses) {
    final code = c.code?.trim();
    if (code != null && code.isNotEmpty) byCode[code] = c;
    byName[DegreeCourseCatalog._norm(c.name)] = c;
  }

  final doneCodes = <String>{};
  final doneNames = <String>{};
  final unknown = <String>[];

  for (final g in grades) {
    final code = g.courseCode?.trim();
    final name = DegreeCourseCatalog._norm(g.courseName);
    final hit = (code != null && byCode.containsKey(code))
        ? byCode[code]
        : byName[name];
    if (hit == null) {
      if (g.courseName.trim().isNotEmpty) unknown.add(g.courseName);
      continue;
    }
    final hc = hit.code?.trim();
    if (hc != null && hc.isNotEmpty) doneCodes.add(hc);
    doneNames.add(DegreeCourseCatalog._norm(hit.name));
  }

  final completed = <DegreeCourse>[];
  final remaining = <DegreeCourse>[];
  var earned = 0.0;
  for (final c in plan.allCourses) {
    final code = c.code?.trim();
    final done =
        (code != null && doneCodes.contains(code)) ||
        doneNames.contains(DegreeCourseCatalog._norm(c.name));
    if (done) {
      completed.add(c);
      earned += c.credit ?? 0;
    } else {
      remaining.add(c);
    }
  }

  return CreditProgress(
    plan: plan,
    requiredCredits: plan.totalCredits,
    earnedCredits: earned,
    completed: completed,
    remaining: remaining,
    unknown: unknown,
  );
}
