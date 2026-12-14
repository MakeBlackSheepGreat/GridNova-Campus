/// 统一数据模型。
///
/// 设计原则：
///   1. 所有教务系统抓取结果先归一化为这里的模型，UI 只认识这些模型；
///   2. 每条业务记录都带 [Provenance]（来源 + 抓取时间 + 学期），便于冲突归并；
///   3. 序列化手写，避免代码生成依赖，保证四端（含鸿蒙）构建链一致。
library;

import 'dart:convert';

// ─────────────────────────────────────────────────────────────
// 教务系统类型
// ─────────────────────────────────────────────────────────────

/// 已适配的教务系统种类。
enum SourceKind {
  /// 正方新版教务（jwglxt）——西南科技大学「新教务系统 / 本研一体化管理平台」。
  jwglxt('新教务系统', '正方 jwglxt · 本研一体化管理平台', 'https://jwxt.swust.edu.cn'),

  /// 矩阵教务（ColdFusion）——西南科技大学「老教务系统（查询）」。
  matrix(
    '老教务系统',
    '矩阵教务 · ColdFusion',
    'https://matrix.dean.swust.edu.cn/acadmicManager/',
  ),

  /// 正方实践教学综合管理系统（AEXP，中新天达）——「实验教务系统」。
  aexp('实验教务系统', '正方 AEXP · 实践教学综合管理', 'https://sjjx.dean.swust.edu.cn/swust/');

  const SourceKind(this.label, this.description, this.defaultBaseUrl);

  final String label;
  final String description;
  final String defaultBaseUrl;

  /// 该系统是否承载课表数据。
  bool get providesTimetable => this != SourceKind.aexp;

  static SourceKind fromName(String name) => SourceKind.values.firstWhere(
    (e) => e.name == name,
    orElse: () => SourceKind.jwglxt,
  );
}

/// 同步状态。
enum SyncStatus {
  never('未同步'),
  success('同步成功'),
  partial('部分成功'),
  failed('同步失败'),
  authRequired('需要重新登录');

  const SyncStatus(this.label);
  final String label;

  static SyncStatus fromName(String name) => SyncStatus.values.firstWhere(
    (e) => e.name == name,
    orElse: () => SyncStatus.never,
  );
}

// ─────────────────────────────────────────────────────────────
// 溯源信息
// ─────────────────────────────────────────────────────────────

/// 记录来源，用于多系统合并时判断新鲜度。
class Provenance {
  const Provenance({
    required this.sourceId,
    required this.fetchedAt,
    this.raw = const {},
  });

  /// [SourceAccount.id]
  final String sourceId;

  /// 抓取时刻（本地时间）。
  final DateTime fetchedAt;

  /// 解析过程中的原始片段，便于排查解析偏差（不含任何凭据）。
  final Map<String, dynamic> raw;

  Map<String, dynamic> toJson() => {
    'sourceId': sourceId,
    'fetchedAt': fetchedAt.toIso8601String(),
    if (raw.isNotEmpty) 'raw': raw,
  };

  factory Provenance.fromJson(Map<String, dynamic> json) => Provenance(
    sourceId: json['sourceId'] as String? ?? '',
    fetchedAt:
        DateTime.tryParse(json['fetchedAt'] as String? ?? '') ?? DateTime.now(),
    raw: (json['raw'] as Map?)?.cast<String, dynamic>() ?? const {},
  );
}

// ─────────────────────────────────────────────────────────────
// 数据源账号
// ─────────────────────────────────────────────────────────────

/// 一个数据源（某个教务系统）。
///
/// 注意这里**没有账号密码**：学校四套教务系统都只认统一身份认证，
/// 凭据统一保存在 [CampusAccount] 里，一次登录即可进入全部系统。
/// 数据源只描述「要抓哪个系统、从哪里抓」。
class SourceAccount {
  const SourceAccount({
    required this.id,
    required this.kind,
    required this.label,
    required this.baseUrl,
    this.enabled = true,
    this.status = SyncStatus.never,
    this.lastSyncAt,
    this.lastError,
  });

  final String id;
  final SourceKind kind;

  /// 用户可见名称（默认取 [SourceKind.label]）。
  final String label;

  /// 系统根地址，允许用户改成镜像/新域名。
  final String baseUrl;

  final bool enabled;
  final SyncStatus status;
  final DateTime? lastSyncAt;
  final String? lastError;

  SourceAccount copyWith({
    String? label,
    String? baseUrl,
    bool? enabled,
    SyncStatus? status,
    DateTime? lastSyncAt,
    String? lastError,
    bool clearError = false,
  }) {
    return SourceAccount(
      id: id,
      kind: kind,
      label: label ?? this.label,
      baseUrl: baseUrl ?? this.baseUrl,
      enabled: enabled ?? this.enabled,
      status: status ?? this.status,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'label': label,
    'baseUrl': baseUrl,
    'enabled': enabled,
    'status': status.name,
    'lastSyncAt': lastSyncAt?.toIso8601String(),
    'lastError': lastError,
  };

  factory SourceAccount.fromJson(Map<String, dynamic> json) => SourceAccount(
    id: json['id'] as String,
    kind: SourceKind.fromName(json['kind'] as String? ?? 'jwglxt'),
    label: json['label'] as String? ?? '教务系统',
    baseUrl: json['baseUrl'] as String? ?? '',
    enabled: json['enabled'] as bool? ?? true,
    status: SyncStatus.fromName(json['status'] as String? ?? 'never'),
    lastSyncAt: DateTime.tryParse(json['lastSyncAt'] as String? ?? ''),
    lastError: json['lastError'] as String?,
  );
}

/// 校园统一身份。
///
/// 学校所有业务系统（新老教务、实验教务、一站式大厅）共用一套统一身份认证，
/// 所以整份保险库里只需要保存**一个手机号 + 一份会话 Cookie**。
///
/// [cookies] 是登录成功后 CAS 与各业务系统下发的全部 Cookie。
/// 有了它，在有效期内访问任何校内系统都不需要再次登录。
class CampusAccount {
  const CampusAccount({
    this.phone = '',
    this.studentNo,
    this.displayName,
    this.lastAuthAt,
    this.cookies = const [],
    this.smsAvailable = true,
    this.rememberedServices = const {},
  });

  /// 用于接收动态码的手机号。
  final String phone;

  /// 学号（登录后可从业务系统回填）。
  final String? studentNo;

  /// 姓名（登录后回填）。
  final String? displayName;

  /// 上次成功认证的时间。
  final DateTime? lastAuthAt;

  /// 加密保存在保险库内的会话 Cookie 列表。
  final List<Map<String, dynamic>> cookies;

  /// 服务端是否对该手机号开放短信登录。
  final bool smsAvailable;

  /// 已经成功换过票据的业务系统标识。
  final Set<String> rememberedServices;

  bool get hasPhone => phone.trim().isNotEmpty;

  /// 是否曾经成功登录过（Cookie 是否为空）。
  bool get hasSession => cookies.isNotEmpty;

  CampusAccount copyWith({
    String? phone,
    String? studentNo,
    String? displayName,
    DateTime? lastAuthAt,
    List<Map<String, dynamic>>? cookies,
    bool? smsAvailable,
    Set<String>? rememberedServices,
    bool clearSession = false,
  }) => CampusAccount(
    phone: phone ?? this.phone,
    studentNo: studentNo ?? this.studentNo,
    displayName: displayName ?? this.displayName,
    lastAuthAt: lastAuthAt ?? this.lastAuthAt,
    cookies: clearSession ? const [] : (cookies ?? this.cookies),
    smsAvailable: smsAvailable ?? this.smsAvailable,
    rememberedServices: rememberedServices ?? this.rememberedServices,
  );

  Map<String, dynamic> toJson() => {
    'phone': phone,
    'studentNo': studentNo,
    'displayName': displayName,
    'lastAuthAt': lastAuthAt?.toIso8601String(),
    'cookies': cookies,
    'smsAvailable': smsAvailable,
    'rememberedServices': rememberedServices.toList(),
  };

  factory CampusAccount.fromJson(Map<String, dynamic> json) => CampusAccount(
    phone: json['phone'] as String? ?? '',
    studentNo: json['studentNo'] as String?,
    displayName: json['displayName'] as String?,
    lastAuthAt: DateTime.tryParse(json['lastAuthAt'] as String? ?? ''),
    cookies:
        (json['cookies'] as List?)
            ?.map((e) => (e as Map).cast<String, dynamic>())
            .toList() ??
        const [],
    smsAvailable: json['smsAvailable'] as bool? ?? true,
    rememberedServices:
        (json['rememberedServices'] as List?)
            ?.map((e) => e.toString())
            .toSet() ??
        const {},
  );
}
// ─────────────────────────────────────────────────────────────
// 学期
// ─────────────────────────────────────────────────────────────

/// 学期。 [startDate] 是第 1 周的周一，周次换算的唯一基准。
class Semester {
  const Semester({
    required this.id,
    required this.name,
    required this.startDate,
    this.totalWeeks = 20,
  });

  /// 形如 "2026-2027-1"。
  final String id;

  /// 形如 "2026-2027学年第一学期"。
  final String name;

  /// 第 1 周周一（本地 0 点）。
  final DateTime startDate;

  /// 学期总周数。
  final int totalWeeks;

  /// 给定日期所属周次（1 基）。早于开学返回 0。
  int weekOf(DateTime date) {
    final base = DateTime.utc(startDate.year, startDate.month, startDate.day);
    final d = DateTime.utc(date.year, date.month, date.day);
    final diff = d.difference(base).inDays;
    if (diff < 0) return 0;
    return (diff + base.weekday - 1) ~/ 7 + 1;
  }

  /// 第 [week] 周的周一。
  DateTime mondayOf(int week) => DateTime(
    startDate.year,
    startDate.month,
    startDate.day - startDate.weekday + 1 + (week - 1) * 7,
  );

  /// 第 [week] 周第 [weekday] 天（weekday: 1=周一 .. 7=周日）的日期。
  DateTime dateOf(int week, int weekday) => DateTime(
    startDate.year,
    startDate.month,
    startDate.day - startDate.weekday + weekday + (week - 1) * 7,
  );

  Semester copyWith({String? name, DateTime? startDate, int? totalWeeks}) =>
      Semester(
        id: id,
        name: name ?? this.name,
        startDate: startDate ?? this.startDate,
        totalWeeks: totalWeeks ?? this.totalWeeks,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'startDate': startDate.toIso8601String(),
    'totalWeeks': totalWeeks,
  };

  factory Semester.fromJson(Map<String, dynamic> json) => Semester(
    id: json['id'] as String,
    name: json['name'] as String,
    startDate:
        DateTime.tryParse(json['startDate'] as String? ?? '') ?? DateTime.now(),
    totalWeeks: json['totalWeeks'] as int? ?? 20,
  );
}

// ─────────────────────────────────────────────────────────────
// 课程与上课时段
// ─────────────────────────────────────────────────────────────

/// 一门课程（抽象层，不含时间）。
class Course {
  const Course({
    required this.id,
    required this.semesterId,
    required this.name,
    this.code,
    this.teacher,
    this.credit,
    this.hours,
    this.courseType,
    this.campus,
    this.remark,
    this.provenance,
  });

  final String id;
  final String semesterId;
  final String name;

  /// 课程代码。
  final String? code;
  final String? teacher;

  /// 学分。
  final double? credit;

  /// 学时。
  final int? hours;

  /// 课程性质：必修 / 选修 / 通识 等。
  final String? courseType;

  /// 校区。
  final String? campus;

  /// 备注。
  final String? remark;

  final Provenance? provenance;

  /// 稳定的配色种子（同名课程同色）。
  int get colorSeed =>
      name.codeUnits.fold<int>(0, (acc, c) => (acc * 31 + c) & 0x7fffffff);

  Course copyWith({
    String? name,
    String? code,
    String? teacher,
    double? credit,
    int? hours,
    String? courseType,
    String? campus,
    String? remark,
    Provenance? provenance,
  }) => Course(
    id: id,
    semesterId: semesterId,
    name: name ?? this.name,
    code: code ?? this.code,
    teacher: teacher ?? this.teacher,
    credit: credit ?? this.credit,
    hours: hours ?? this.hours,
    courseType: courseType ?? this.courseType,
    campus: campus ?? this.campus,
    remark: remark ?? this.remark,
    provenance: provenance ?? this.provenance,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'semesterId': semesterId,
    'name': name,
    'code': code,
    'teacher': teacher,
    'credit': credit,
    'hours': hours,
    'courseType': courseType,
    'campus': campus,
    'remark': remark,
    if (provenance != null) 'provenance': provenance!.toJson(),
  };

  factory Course.fromJson(Map<String, dynamic> json) => Course(
    id: json['id'] as String,
    semesterId: json['semesterId'] as String? ?? '',
    name: json['name'] as String? ?? '',
    code: json['code'] as String?,
    teacher: json['teacher'] as String?,
    credit: (json['credit'] as num?)?.toDouble(),
    hours: (json['hours'] as num?)?.toInt(),
    courseType: json['courseType'] as String?,
    campus: json['campus'] as String?,
    remark: json['remark'] as String?,
    provenance: json['provenance'] == null
        ? null
        : Provenance.fromJson(
            (json['provenance'] as Map).cast<String, dynamic>(),
          ),
  );
}

/// 课表上的一个格子：某门课在某天的某几节、某些周上课。
class CourseSession {
  const CourseSession({
    required this.id,
    required this.courseId,
    required this.semesterId,
    required this.weekday,
    required this.startSlot,
    required this.endSlot,
    required this.weeks,
    this.location,
    this.teacher,
    this.topic,
    this.provenance,
    this.adjustedFrom,
  });

  final String id;
  final String courseId;
  final String semesterId;

  /// 1 = 周一 .. 7 = 周日。
  final int weekday;

  /// 起始节次（1 基）。
  final int startSlot;

  /// 结束节次（1 基，含）。
  final int endSlot;

  /// 上课周次集合（1 基）。
  final Set<int> weeks;

  final String? location;
  final String? teacher;

  /// 本次课的具体内容。
  ///
  /// 实验课尤其需要：同一个「大学物理实验A1」每周做不同实验
  /// （三棱镜折射率、惠斯通电桥……），只看课程名分不出这次做什么。
  final String? topic;

  final Provenance? provenance;

  /// 这条记录是「调课」产生的：它顶替了哪一段原课。
  ///
  /// 格式 `slotKey#周次`，`+` 结尾表示「该周及之后」。例如
  /// `c1|3|3|4#6` 表示「第 6 周，原本周三 3-4 节那节课被挪到这里」。
  ///
  /// 为什么要存这个而不是直接改原记录：同步会按数据源整体重建
  /// sessions（repository.applyBundle 里 removeWhere sourceId），
  /// 本地对原记录的改动一律会被抓取结果覆盖回去。所以调课记录
  /// 单独存一份、打上本地来源，渲染时再用它把原记录那一周顶掉。
  final String? adjustedFrom;

  /// 稳定的时段键：不含 weeks。
  ///
  /// [signature] 带 weeks，同步重建后 weeks 可能变，签不上；
  /// 调课要跨同步认人，只能用这个不含周次的键。
  String get slotKey => '$courseId|$weekday|$startSlot|$endSlot';

  /// 覆盖的节数。
  int get span => endSlot - startSlot + 1;

  /// 是否在 [week] 周上课。
  /// 这一周是否要上课。
  ///
  /// 空集合表示「每周都有」——自定义课程不选周次时就是这个语义。
  /// 之前直接 `weeks.contains(week)`，空集合会返回 false，
  /// 结果自定义课程一周都显示不出来。
  bool inWeek(int week) => weeks.isEmpty || weeks.contains(week);

  /// 与另一个格子是否时间冲突。
  bool conflictsWith(CourseSession other) {
    if (weekday != other.weekday) return false;
    if (endSlot < other.startSlot || other.endSlot < startSlot) return false;
    return weeks.any(other.weeks.contains);
  }

  /// 去重签名：同一门课的同一时间格子。
  String get signature =>
      '$courseId|$weekday|$startSlot|$endSlot|${(weeks.toList()..sort()).join(",")}';

  CourseSession copyWith({
    int? weekday,
    int? startSlot,
    int? endSlot,
    Set<int>? weeks,
    String? location,
    String? teacher,
    String? topic,
    Provenance? provenance,
    String? adjustedFrom,
  }) => CourseSession(
    id: id,
    courseId: courseId,
    semesterId: semesterId,
    weekday: weekday ?? this.weekday,
    startSlot: startSlot ?? this.startSlot,
    endSlot: endSlot ?? this.endSlot,
    weeks: weeks ?? this.weeks,
    location: location ?? this.location,
    teacher: teacher ?? this.teacher,
    topic: topic ?? this.topic,
    provenance: provenance ?? this.provenance,
    adjustedFrom: adjustedFrom ?? this.adjustedFrom,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'courseId': courseId,
    'semesterId': semesterId,
    'weekday': weekday,
    'startSlot': startSlot,
    'endSlot': endSlot,
    'weeks': WeekCodec.encode(weeks),
    'location': location,
    'teacher': teacher,
    'topic': topic,
    if (provenance != null) 'provenance': provenance!.toJson(),
    if (adjustedFrom != null) 'adjustedFrom': adjustedFrom,
  };

  factory CourseSession.fromJson(Map<String, dynamic> json) => CourseSession(
    id: json['id'] as String,
    courseId: json['courseId'] as String? ?? '',
    semesterId: json['semesterId'] as String? ?? '',
    weekday: json['weekday'] as int? ?? 1,
    startSlot: json['startSlot'] as int? ?? 1,
    endSlot: json['endSlot'] as int? ?? 1,
    weeks: WeekCodec.decode(json['weeks'] as String? ?? ''),
    location: json['location'] as String?,
    teacher: json['teacher'] as String?,
    topic: json['topic'] as String?,
    provenance: json['provenance'] == null
        ? null
        : Provenance.fromJson(
            (json['provenance'] as Map).cast<String, dynamic>(),
          ),
    adjustedFrom: json['adjustedFrom'] as String?,
  );
}

/// 周次集合的紧凑编码：`{1,2,3,5,7}` ⇄ `"1-3,5,7"`。
///
/// 选它而不是位图，是因为写进保险库后可以直接肉眼核对，出问题时能立刻定位。
class WeekCodec {
  const WeekCodec._();

  static String encode(Set<int> weeks) {
    if (weeks.isEmpty) return '';
    final sorted = weeks.where((w) => w > 0).toList()..sort();
    if (sorted.isEmpty) return '';
    final parts = <String>[];
    var start = sorted.first;
    var prev = sorted.first;
    for (var i = 1; i < sorted.length; i++) {
      final w = sorted[i];
      if (w == prev + 1) {
        prev = w;
        continue;
      }
      parts.add(start == prev ? '$start' : '$start-$prev');
      start = w;
      prev = w;
    }
    parts.add(start == prev ? '$start' : '$start-$prev');
    return parts.join(',');
  }

  static Set<int> decode(String text) {
    final result = <int>{};
    for (final chunk in text.split(',')) {
      final t = chunk.trim();
      if (t.isEmpty) continue;
      final dash = t.indexOf('-');
      if (dash < 0) {
        final v = int.tryParse(t);
        if (v != null) result.add(v);
        continue;
      }
      final a = int.tryParse(t.substring(0, dash).trim());
      final b = int.tryParse(t.substring(dash + 1).trim());
      if (a == null || b == null) continue;
      for (var w = a; w <= b && w <= 60; w++) {
        result.add(w);
      }
    }
    return result;
  }

  /// 解析教务系统常见的周次描述：
  ///   "1-16周", "1-16", "3,5,7-9", "1-16(单)", "1-16单周", "2-16双周", "第1-8周"
  static Set<int> parse(String raw) {
    var text = raw.trim();
    if (text.isEmpty) return {};
    text = text
        .replaceAll('第', '')
        .replaceAll('周', '')
        .replaceAll('（', '(')
        .replaceAll('）', ')')
        .replaceAll('，', ',')
        .replaceAll('、', ',')
        .replaceAll(' ', '');

    final isOdd =
        RegExp(r'[（(]?\s*单\s*[)）]?\s*$').hasMatch(text) || raw.contains('单周');
    final isEven =
        RegExp(r'[（(]?\s*双\s*[)）]?\s*$').hasMatch(text) || raw.contains('双周');
    text = text.replaceAll(RegExp(r'[（(]?\s*(单|双)\s*[)）]?'), '');

    final base = decode(text);
    if (isOdd) return base.where((w) => w.isOdd).toSet();
    if (isEven) return base.where((w) => w.isEven).toSet();
    return base;
  }
}

class AdjustmentHistoryEntry {
  const AdjustmentHistoryEntry({
    required this.id,
    required this.semesterId,
    required this.sourceSlotKey,
    required this.startWeek,
    required this.previousAdjustments,
    required this.changedAt,
  });

  final String id;
  final String semesterId;
  final String sourceSlotKey;
  final int startWeek;
  final List<CourseSession> previousAdjustments;
  final DateTime changedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'semesterId': semesterId,
    'sourceSlotKey': sourceSlotKey,
    'startWeek': startWeek,
    'previousAdjustments': previousAdjustments
        .map((item) => item.toJson())
        .toList(),
    'changedAt': changedAt.toIso8601String(),
  };

  factory AdjustmentHistoryEntry.fromJson(Map<String, dynamic> json) =>
      AdjustmentHistoryEntry(
        id: json['id'] as String? ?? '',
        semesterId: json['semesterId'] as String? ?? '',
        sourceSlotKey: json['sourceSlotKey'] as String? ?? '',
        startWeek: (json['startWeek'] as num?)?.toInt() ?? 1,
        previousAdjustments: (json['previousAdjustments'] as List? ?? const [])
            .map(
              (item) =>
                  CourseSession.fromJson((item as Map).cast<String, dynamic>()),
            )
            .toList(),
        changedAt:
            DateTime.tryParse(json['changedAt'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
}

// ─────────────────────────────────────────────────────────────
// 成绩
// ─────────────────────────────────────────────────────────────

/// 一条成绩记录。
class GradeRecord {
  const GradeRecord({
    required this.id,
    required this.semesterId,
    required this.courseName,
    this.courseCode,
    this.credit,
    this.score,
    this.scoreText,
    this.gradePoint,
    this.courseType,
    this.nature,
    this.examType,
    this.remark,
    this.provenance,
  });

  final String id;
  final String semesterId;
  final String courseName;
  final String? courseCode;

  /// 学分。
  final double? credit;

  /// 百分制分数。非数字成绩（优秀/合格/通过）为 null。
  final double? score;

  /// 原始成绩文本，例如 "优秀"、"85"、"通过"。
  final String? scoreText;

  /// 绩点。
  final double? gradePoint;

  /// 课程性质：必修/选修。
  final String? courseType;

  /// 修读性质：正常修读/重修/补考。
  final String? nature;

  /// 考试性质：考试/考查。
  final String? examType;

  final String? remark;
  final Provenance? provenance;

  // 「学位课」判断已移出本类。
  //
  // 原来这里有个 `isDegreeCourse` getter，按「必修 + 备注不含公共」推断。
  // 但 `remark` 实际上几乎总是空，条件退化成「是必修就算学位课」——
  // 标出来的「学位」标签比真实名单多得多。
  //
  // 教务系统本身没有学位课字段，官方名单只存在于各学院培养方案里。
  // 所以判断改成由 DegreeCourseCatalog 查询教务 PDF 记录（见
  // lib/school/degree_courses.dart），没有数据就不标。

  /// 是否通过。
  bool get passed {
    if (score != null) return score! >= 60;
    final t = scoreText ?? '';
    if (t.contains('不及格') || t.contains('未通过') || t.contains('不合格')) {
      return false;
    }
    if (t.contains('及格') || t.contains('通过') || t.contains('合格')) return true;
    const excellent = ['优秀', '良好', '中等', 'A', 'B', 'C'];
    return excellent.any(t.contains);
  }

  /// 有效绩点。
  ///
  /// 有教务给的原生 `gradePoint` 就直接用（那是权威值）；没有才按
  /// 学校官方公式换算：
  ///
  /// ```
  /// 课程绩点 = (课程成绩 - 60) / 10 + 1    课程成绩 ≥ 60
  ///           0                          课程成绩 < 60
  /// ```
  ///
  /// 下面写的 `分数/10 - 5` 和它代数等价：
  ///   (s - 60)/10 + 1 = (s - 50)/10 = s/10 - 5
  /// 保留这个更短的写法，是为了和 `clamp(0, 5)`（五分制上限）挨在一起
  /// 读起来直观。
  ///
  /// 等价性不是推理出来的结论，是钉死的：`test/gpa_formula_test.dart`
  /// 用官方公式手算 0~100 每 0.5 分一个点逐点比对，改换算逻辑会立刻红。
  double get effectiveGradePoint {
    if (gradePoint != null) return gradePoint!;
    final s = score;
    if (s == null) return 0;
    if (s < 60) return 0;
    // 五分制。100 分 → 5.0，60 分 → 1.0。
    return ((s / 10) - 5).clamp(0, 5).toDouble();
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'semesterId': semesterId,
    'courseName': courseName,
    'courseCode': courseCode,
    'credit': credit,
    'score': score,
    'scoreText': scoreText,
    'gradePoint': gradePoint,
    'courseType': courseType,
    'nature': nature,
    'examType': examType,
    'remark': remark,
    if (provenance != null) 'provenance': provenance!.toJson(),
  };

  factory GradeRecord.fromJson(Map<String, dynamic> json) => GradeRecord(
    id: json['id'] as String,
    semesterId: json['semesterId'] as String? ?? '',
    courseName: json['courseName'] as String? ?? '',
    courseCode: json['courseCode'] as String?,
    credit: (json['credit'] as num?)?.toDouble(),
    score: (json['score'] as num?)?.toDouble(),
    scoreText: json['scoreText'] as String?,
    gradePoint: (json['gradePoint'] as num?)?.toDouble(),
    courseType: json['courseType'] as String?,
    nature: json['nature'] as String?,
    examType: json['examType'] as String?,
    remark: json['remark'] as String?,
    provenance: json['provenance'] == null
        ? null
        : Provenance.fromJson(
            (json['provenance'] as Map).cast<String, dynamic>(),
          ),
  );
}

// ─────────────────────────────────────────────────────────────
// 考试
// ─────────────────────────────────────────────────────────────

enum ExamPhase { ongoing, upcoming, pending, finished }

/// 一场考试安排。
class ExamRecord {
  const ExamRecord({
    required this.id,
    required this.semesterId,
    required this.courseName,
    this.examDate,
    this.startTime,
    this.endTime,
    this.location,
    this.seatNo,
    this.examType,
    this.examBatch,
    this.remark,
    this.provenance,
    this.isCustom = false,
  });

  final String id;
  final String semesterId;
  final String courseName;

  /// 是否用户手动添加（教务系统里没有的小考试）。
  ///
  /// 自定义考试不会被同步覆盖——`Repository.merge` 清理旧考试时
  /// 会跳过这类记录。
  final bool isCustom;

  /// 考试日期（本地 0 点）。
  final DateTime? examDate;

  /// HH:mm。
  final String? startTime;
  final String? endTime;

  final String? location;
  final String? seatNo;

  /// 考试/考查。
  final String? examType;

  /// 场次，例如 "第一场"。
  final String? examBatch;

  final String? remark;
  final Provenance? provenance;

  DateTime? _time(String? value) {
    final d = examDate;
    final match = RegExp(
      r'^(\d{1,2}):(\d{2})(?::\d{2})?$',
    ).firstMatch(value?.trim() ?? '');
    if (d == null || match == null) return null;
    final h = int.parse(match[1]!), m = int.parse(match[2]!);
    if (h > 23 || m > 59) {
      return null;
    }
    return DateTime(d.year, d.month, d.day, h, m);
  }

  DateTime? get startsAt => _time(startTime);
  DateTime? get endsAt => _time(endTime);

  ExamPhase phaseAt(DateTime now) {
    final date = examDate;
    if (date == null) return ExamPhase.pending;
    if (date.isBefore(DateTime(now.year, now.month, now.day))) {
      return ExamPhase.finished;
    }
    final start = startsAt;
    if (start == null) return ExamPhase.pending;
    if (now.isBefore(start)) return ExamPhase.upcoming;
    final end = endsAt;
    // 缺少有效结束时刻时，只能确定已经开始。
    if (end == null || !end.isAfter(start)) return ExamPhase.pending;
    return now.isBefore(end) ? ExamPhase.ongoing : ExamPhase.finished;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'semesterId': semesterId,
    'courseName': courseName,
    'examDate': examDate?.toIso8601String(),
    'startTime': startTime,
    'endTime': endTime,
    'location': location,
    'seatNo': seatNo,
    'examType': examType,
    'examBatch': examBatch,
    'remark': remark,
    'isCustom': isCustom,
    if (provenance != null) 'provenance': provenance!.toJson(),
  };

  factory ExamRecord.fromJson(Map<String, dynamic> json) => ExamRecord(
    id: json['id'] as String,
    semesterId: json['semesterId'] as String? ?? '',
    courseName: json['courseName'] as String? ?? '',
    examDate: DateTime.tryParse(json['examDate'] as String? ?? ''),
    startTime: json['startTime'] as String?,
    endTime: json['endTime'] as String?,
    location: json['location'] as String?,
    seatNo: json['seatNo'] as String?,
    examType: json['examType'] as String?,
    examBatch: json['examBatch'] as String?,
    remark: json['remark'] as String?,
    provenance: json['provenance'] == null
        ? null
        : Provenance.fromJson(
            (json['provenance'] as Map).cast<String, dynamic>(),
          ),
    isCustom: json['isCustom'] as bool? ?? false,
  );
}

// ─────────────────────────────────────────────────────────────
// 学籍
// ─────────────────────────────────────────────────────────────

/// 学生基本信息。
class StudentProfile {
  const StudentProfile({
    this.studentNo,
    this.name,
    this.college,
    this.major,
    this.className,
    this.grade,
    this.education,
    this.enrollmentDate,
    this.updatedAt,
    this.sourceId,
  });

  final String? studentNo;
  final String? name;
  final String? college;
  final String? major;
  final String? className;
  final String? grade;
  final String? education;
  final DateTime? enrollmentDate;
  final DateTime? updatedAt;
  final String? sourceId;

  bool get isEmpty =>
      (studentNo == null || studentNo!.isEmpty) &&
      (name == null || name!.isEmpty);

  StudentProfile merge(StudentProfile other) => StudentProfile(
    studentNo: other.studentNo?.isNotEmpty == true
        ? other.studentNo
        : studentNo,
    name: other.name?.isNotEmpty == true ? other.name : name,
    college: other.college?.isNotEmpty == true ? other.college : college,
    major: other.major?.isNotEmpty == true ? other.major : major,
    className: other.className?.isNotEmpty == true
        ? other.className
        : className,
    grade: other.grade?.isNotEmpty == true ? other.grade : grade,
    education: other.education?.isNotEmpty == true
        ? other.education
        : education,
    enrollmentDate: other.enrollmentDate ?? enrollmentDate,
    updatedAt: other.updatedAt ?? updatedAt,
    sourceId: other.sourceId ?? sourceId,
  );

  Map<String, dynamic> toJson() => {
    'studentNo': studentNo,
    'name': name,
    'college': college,
    'major': major,
    'className': className,
    'grade': grade,
    'education': education,
    'enrollmentDate': enrollmentDate?.toIso8601String(),
    'updatedAt': updatedAt?.toIso8601String(),
    'sourceId': sourceId,
  };

  factory StudentProfile.fromJson(Map<String, dynamic> json) => StudentProfile(
    studentNo: json['studentNo'] as String?,
    name: json['name'] as String?,
    college: json['college'] as String?,
    major: json['major'] as String?,
    className: json['className'] as String?,
    grade: json['grade'] as String?,
    education: json['education'] as String?,
    enrollmentDate: DateTime.tryParse(json['enrollmentDate'] as String? ?? ''),
    updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
    sourceId: json['sourceId'] as String?,
  );
}

// ─────────────────────────────────────────────────────────────
// 工具
// ─────────────────────────────────────────────────────────────

/// 稳定 ID：由若干字段拼出的确定性散列，保证同一实体多次抓取得到同一 id。
String stableId(List<String> parts) {
  var h = 0x811c9dc5;
  final input = parts.join('\u0001');
  for (final unit in utf8.encode(input)) {
    h ^= unit;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16).padLeft(8, '0');
}

/// 安全解析 double（教务系统常返回空串、"——"、"-"）。
double? parseDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  final t = value.toString().trim();
  if (t.isEmpty) return null;
  final m = RegExp(r'-?\d+(\.\d+)?').firstMatch(t);
  if (m == null) return null;
  return double.tryParse(m.group(0)!);
}

/// 安全解析 int。
int? parseInt(dynamic value) {
  final d = parseDouble(value);
  if (d == null) return null;
  return d.round();
}

/// 培养方案里的一门课程（可能已修，也可能未修）。
///
/// 数据来自教务系统的「学业情况」页（gnmkdm=N105515），
/// 接口 `/xsxy/xsxyqk_cxJxzxjhxfyqKcxx.html` 按「学分要求节点」返回。
///
/// 字段对应：
///   KCMC    课程名称
///   KCH     课程号
///   XF      学分
///   JHXF    计划学分（与 XF 相同，教务系统这两列是同一个值）
///   KCXZMC  课程性质（必修 / 选修 / 限选 / 任选）
///   KCLBMC  课程类别（通识必修 / 专业必修 / 实验课 …）
///   XDZT    修读状态：1=未修 3=未修 4=已修完（4 一定带成绩）
///   CJ      成绩
///   XNMC / XQMMC  修读学年 / 学期
///   SFJHKC  是否计划内课程
class PlanCourse {
  const PlanCourse({
    required this.courseName,
    this.courseCode,
    this.credit,
    this.planCredit,
    this.courseType,
    this.category,
    this.status,
    this.score,
    this.scoreText,
    this.semesterName,
    this.suggestedSemester,
    this.inPlan = true,
  });

  final String courseName;
  final String? courseCode;

  /// 学分。
  final double? credit;

  /// 计划学分（教务系统里与 credit 相同）。
  final double? planCredit;

  /// 课程性质：必修 / 选修 / 限选 / 任选。
  final String? courseType;

  /// 课程类别：通识必修 / 专业必修 / 实验课 …
  final String? category;

  /// 修读状态：1/3 = 未修，4 = 已修完。
  final String? status;

  final double? score;
  final String? scoreText;

  /// 实际修读学期，形如 "2025-2026-1"。未修课程为 null。
  final String? semesterName;

  /// **建议**修读学期，形如 "2026-2027-1"。
  ///
  /// 来自教务系统的 `JYXDXNMC` + `JYXDXQMC`。培养方案给每门课排了
  /// 建议修读时间，未修的课也能按这个分学期——之前只抓了实际修读
  /// 学期（XNMC/XQMMC），所以未修课程全挤在「未安排」里。
  final String? suggestedSemester;

  /// 是否属于培养方案内的计划课程。
  final bool inPlan;

  /// 是否已修完。
  bool get completed => status == '4';

  Map<String, dynamic> toJson() => {
    'courseName': courseName,
    if (courseCode != null) 'courseCode': courseCode,
    if (credit != null) 'credit': credit,
    if (planCredit != null) 'planCredit': planCredit,
    if (courseType != null) 'courseType': courseType,
    if (category != null) 'category': category,
    if (status != null) 'status': status,
    if (score != null) 'score': score,
    if (scoreText != null) 'scoreText': scoreText,
    if (semesterName != null) 'semesterName': semesterName,
    if (suggestedSemester != null) 'suggestedSemester': suggestedSemester,
    'inPlan': inPlan,
  };

  factory PlanCourse.fromJson(Map<String, dynamic> j) => PlanCourse(
    courseName: j['courseName'] as String? ?? '',
    courseCode: j['courseCode'] as String?,
    credit: (j['credit'] as num?)?.toDouble(),
    planCredit: (j['planCredit'] as num?)?.toDouble(),
    courseType: j['courseType'] as String?,
    category: j['category'] as String?,
    status: j['status'] as String?,
    score: (j['score'] as num?)?.toDouble(),
    scoreText: j['scoreText'] as String?,
    semesterName: j['semesterName'] as String?,
    suggestedSemester: j['suggestedSemester'] as String?,
    inPlan: j['inPlan'] as bool? ?? true,
  );
}

/// 一个学分要求节点（培养方案的分组）。
///
/// 教务系统把培养方案拆成树：根 → 学年 → 学分要求节点。
/// 每个节点下挂一批课程，带「要求学分」与「已修学分」。
class PlanRequirement {
  const PlanRequirement({
    required this.id,
    required this.name,
    this.requiredCredit,
    this.earnedCredit,
    this.passed = false,
  });

  final String id;
  final String name;

  /// 要求学分。
  final double? requiredCredit;

  /// 已修学分。
  final double? earnedCredit;

  /// 是否已满足要求。
  final bool passed;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (requiredCredit != null) 'requiredCredit': requiredCredit,
    if (earnedCredit != null) 'earnedCredit': earnedCredit,
    'passed': passed,
  };

  factory PlanRequirement.fromJson(Map<String, dynamic> j) => PlanRequirement(
    id: j['id'] as String? ?? '',
    name: j['name'] as String? ?? '',
    requiredCredit: (j['requiredCredit'] as num?)?.toDouble(),
    earnedCredit: (j['earnedCredit'] as num?)?.toDouble(),
    passed: j['passed'] as bool? ?? false,
  );
}

/// 用户自建的日历事件。
///
/// 和教务数据分开存：这是用户自己加的（AI 语音建的、手动建的），
/// 同步教务不会覆盖它。
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.title,
    required this.startAt,
    required this.endAt,
    this.location,
    this.remindBeforeMinutes,
    this.note,
    this.relatedExamId,
    this.relatedExamAt,
    this.completed = false,
  });

  final String id;
  final String title;
  final DateTime startAt;
  final DateTime endAt;

  /// 提前多少分钟提醒。null 表示不提醒。
  ///
  /// 0 是合法值（「到点提醒」），所以不能用 0 表示关闭。
  final int? remindBeforeMinutes;

  /// 地点，如「东八」「图书馆」。
  ///
  /// 和 [note] 分开：地点是结构化信息，日历页、课表事件块、.ics 导出
  /// 都要单独取用；混进备注里就只能当一段文本显示。
  final String? location;

  final String? note;
  final String? relatedExamId;

  /// 创建考试复习任务时的考试日期，用于发现教务改期。
  final DateTime? relatedExamAt;
  final bool completed;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'startAt': startAt.toIso8601String(),
    'endAt': endAt.toIso8601String(),
    if (location != null) 'location': location,
    if (remindBeforeMinutes != null) 'remindBeforeMinutes': remindBeforeMinutes,
    if (note != null) 'note': note,
    if (relatedExamId != null) 'relatedExamId': relatedExamId,
    if (relatedExamAt != null)
      'relatedExamAt': relatedExamAt!.toIso8601String(),
    if (completed) 'completed': completed,
  };

  factory CalendarEvent.fromJson(Map<String, dynamic> j) => CalendarEvent(
    id: j['id'] as String? ?? '',
    title: j['title'] as String? ?? '',
    startAt: DateTime.tryParse(j['startAt'] as String? ?? '') ?? DateTime.now(),
    endAt: DateTime.tryParse(j['endAt'] as String? ?? '') ?? DateTime.now(),
    location: j['location'] as String?,
    remindBeforeMinutes: (j['remindBeforeMinutes'] as num?)?.toInt(),
    note: j['note'] as String?,
    relatedExamId: j['relatedExamId'] as String?,
    relatedExamAt: DateTime.tryParse(j['relatedExamAt'] as String? ?? ''),
    completed: j['completed'] as bool? ?? false,
  );
}
