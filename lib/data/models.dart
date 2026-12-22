/// 统一数据模型。
///
/// 设计原则：
///   1. 所有教务系统抓取结果先归一化为这里的模型，UI 只认识这些模型；
///   2. 每条业务记录都带 [Provenance]（来源 + 抓取时间 + 学期），便于冲突归并；
///   3. 序列化手写，避免代码生成依赖，保证四端（含鸿蒙）构建链一致。
library;

import 'dart:convert';

part 'models_academic.dart';
part 'models_planning_calendar.dart';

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

/// 旧版数据源配置的兼容记录；默认核心不再把 `kind` 解释为任何学校系统。
/// 保留原始字符串、标签、地址与同步时间，升级/导出时原样写回。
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

  /// 旧版记录里的原始来源类型字符串，只作数据保留，不触发任何抓取。
  final String kind;

  /// 旧版展示名称。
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
    'kind': kind,
    'label': label,
    'baseUrl': baseUrl,
    'enabled': enabled,
    'status': status.name,
    'lastSyncAt': lastSyncAt?.toIso8601String(),
    'lastError': lastError,
  };

  factory SourceAccount.fromJson(Map<String, dynamic> json) => SourceAccount(
    id: json['id'] as String,
    kind: json['kind'] as String? ?? '',
    label: json['label'] as String? ?? '数据源',
    baseUrl: json['baseUrl'] as String? ?? '',
    enabled: json['enabled'] as bool? ?? true,
    status: SyncStatus.fromName(json['status'] as String? ?? 'never'),
    lastSyncAt: DateTime.tryParse(json['lastSyncAt'] as String? ?? ''),
    lastError: json['lastError'] as String?,
  );
}

/// 旧版账号/会话字段的兼容数据模型。
///
/// 默认核心不再创建、刷新或使用这些会话；只为旧保险库保留原字段，
/// 并在加密迁移时清除凭据。新版本保存时仍原样写回非敏感元数据。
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
