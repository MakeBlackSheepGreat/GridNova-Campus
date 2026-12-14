/// 教务系统适配器协议。
///
/// 每个教务系统实现一个 [AcademicAdapter]。上层（同步引擎、UI）只依赖这个协议，
/// 新增系统时不需要改动任何调用方。
library;

import 'dart:typed_data';

import '../data/models.dart';
import '../net/session.dart';
import '../school/degree_courses.dart';

/// 控制实际发起的请求，避免局部刷新触发全量抓取。
enum SyncScope {
  full,
  weekly,
  grades,
  exams;

  bool includes(SourceKind kind) => switch (this) {
    full => true,
    weekly => kind == SourceKind.jwglxt || kind == SourceKind.aexp,
    grades || exams => kind == SourceKind.jwglxt,
  };
}

/// 适配器能提供的数据种类。
enum FetchCapability {
  timetable('课表'),
  grades('成绩'),
  exams('考试安排'),
  profile('学籍'),
  calendar('校历');

  const FetchCapability(this.label);
  final String label;
}

/// 验证码挑战：把图片交给 UI，等用户输入。
class CaptchaChallenge {
  const CaptchaChallenge({
    required this.imageBytes,
    required this.id,
    this.hint = '请输入图片中的字符',
  });

  final Uint8List imageBytes;
  final String id;
  final String hint;
}

/// 验证码回调。返回 null 表示用户取消。
typedef CaptchaPrompt = Future<String?> Function(CaptchaChallenge challenge);

/// 抓取上下文。
class FetchContext {
  FetchContext({
    required this.account,
    required this.session,
    this.onCaptcha,
    this.onProgress,
  });

  final SourceAccount account;
  final AcademicSession session;
  final CaptchaPrompt? onCaptcha;

  /// 进度回调（0..1 + 描述）。
  final void Function(double progress, String message)? onProgress;

  void report(double p, String msg) => onProgress?.call(p, msg);
}

/// 登录结果。
class LoginResult {
  const LoginResult({
    required this.ok,
    this.message,
    this.needsCaptcha = false,
  });

  final bool ok;
  final String? message;
  final bool needsCaptcha;

  static const LoginResult success = LoginResult(ok: true);

  static LoginResult failure(String message, {bool needsCaptcha = false}) =>
      LoginResult(ok: false, message: message, needsCaptcha: needsCaptcha);
}

/// 系统探测结果。
class DetectResult {
  const DetectResult({
    required this.matched,
    required this.kind,
    this.version,
    this.evidence = const [],
  });

  final bool matched;
  final SourceKind kind;
  final String? version;

  /// 命中的特征词，便于排查。
  final List<String> evidence;

  static DetectResult none(SourceKind kind) =>
      DetectResult(matched: false, kind: kind, evidence: const []);
}

/// 一次抓取的全部产出。
class FetchBundle {
  FetchBundle({
    List<Semester>? semesters,
    List<Course>? courses,
    List<CourseSession>? sessions,
    List<GradeRecord>? grades,
    List<ExamRecord>? exams,
    List<PlanCourse>? planCourses,
    List<PlanRequirement>? planRequirements,
    this.profile,
    this.pdfPlan,
    this.pdfPlanIssue,
    this.confirmedEmpty = false,
    List<String>? warnings,
  }) : semesters = List.of(semesters ?? const []),
       courses = List.of(courses ?? const []),
       sessions = List.of(sessions ?? const []),
       grades = List.of(grades ?? const []),
       exams = List.of(exams ?? const []),
       planCourses = List.of(planCourses ?? const []),
       planRequirements = List.of(planRequirements ?? const []),
       warnings = List.of(warnings ?? const []);

  final List<Semester> semesters;
  final List<Course> courses;
  final List<CourseSession> sessions;
  final List<GradeRecord> grades;
  final List<ExamRecord> exams;

  /// 培养方案里的全部课程（含未修的）。
  final List<PlanCourse> planCourses;

  /// 学分要求节点（学年 / 必修 / 选修 等分组）。
  final List<PlanRequirement> planRequirements;
  StudentProfile? profile;
  DegreeCoursePlan? pdfPlan;
  String? pdfPlanIssue;

  /// 已识别正常响应并确认无记录，允许保留缓存并记录本次成功。
  bool confirmedEmpty;

  /// 非致命问题（某个板块解析失败等），展示在数据源详情里。
  final List<String> warnings;

  bool get isEmpty =>
      courses.isEmpty &&
      sessions.isEmpty &&
      grades.isEmpty &&
      exams.isEmpty &&
      pdfPlan == null &&
      planCourses.isEmpty &&
      planRequirements.isEmpty &&
      (profile?.isEmpty ?? true);

  int get totalRecords =>
      courses.length +
      sessions.length +
      grades.length +
      exams.length +
      (pdfPlan?.allCourses.length ?? 0) +
      planCourses.length +
      planRequirements.length +
      ((profile?.isEmpty ?? true) ? 0 : 1);

  void addWarning(String message) {
    if (!warnings.contains(message)) warnings.add(message);
  }

  void merge(FetchBundle other) {
    semesters.addAll(other.semesters);
    courses.addAll(other.courses);
    sessions.addAll(other.sessions);
    grades.addAll(other.grades);
    exams.addAll(other.exams);
    pdfPlan ??= other.pdfPlan;
    pdfPlanIssue ??= other.pdfPlanIssue;
    planCourses.addAll(other.planCourses);
    planRequirements.addAll(other.planRequirements);
    final incoming = other.profile;
    if (incoming != null) profile = profile?.merge(incoming) ?? incoming;
    warnings.addAll(other.warnings);
  }
}

// ─────────────────────────────────────────────────────────────
// 异常
// ─────────────────────────────────────────────────────────────

/// 抓取过程中的可归类错误。
class FetchException implements Exception {
  FetchException(
    this.message, {
    this.kind = FetchErrorKind.unknown,
    this.cause,
  });

  final String message;
  final FetchErrorKind kind;
  final Object? cause;

  @override
  String toString() => message;
}

enum FetchErrorKind {
  network('校园网不可达'),
  auth('账号或密码不正确'),
  captcha('验证码错误'),
  forbidden('无权限或需要重新登录'),
  layout('页面结构变化，解析失败'),
  server('服务端错误'),
  unknown('未知错误');

  const FetchErrorKind(this.label);
  final String label;
}

// ─────────────────────────────────────────────────────────────
// 适配器
// ─────────────────────────────────────────────────────────────

/// 教务系统适配器。
abstract class AcademicAdapter {
  /// 本适配器对应的系统种类。
  SourceKind get kind;

  /// 能提供的数据。
  Set<FetchCapability> get capabilities;

  /// 本系统在统一身份认证里的 service 地址。
  ///
  /// 学校所有系统都挂在同一个 CAS 上，登录用的就是这个地址；
  /// 会话建立后，访问业务系统本身不再需要额外的凭据。
  String get casService;

  /// 探测目标地址是否为该系统。
  Future<DetectResult> detect(AcademicSession session, Uri baseUrl);

  /// 判断当前会话是否仍然有效（Cookie 是否过期）。
  Future<bool> isSessionAlive(AcademicSession session, Uri baseUrl);

  /// 已认证后按范围抓取，未指定学期时使用当前学期。
  Future<FetchBundle> fetchAll(
    FetchContext ctx, {
    Semester? semester,
    SyncScope scope = SyncScope.full,
  });

  /// 当前学期标识，用于首次配置时预填。
  Future<String?> currentTermLabel(AcademicSession session, Uri baseUrl);
}

/// 适配器工厂注册表。
class AdapterRegistry {
  AdapterRegistry._();

  static final AdapterRegistry instance = AdapterRegistry._();

  final Map<SourceKind, AcademicAdapter Function()> _factories = {};

  void register(SourceKind kind, AcademicAdapter Function() factory) {
    _factories[kind] = factory;
  }

  AcademicAdapter create(SourceKind kind) {
    final f = _factories[kind];
    if (f == null) {
      throw FetchException('未注册的教务系统类型：${kind.name}');
    }
    return f();
  }

  bool supports(SourceKind kind) => _factories.containsKey(kind);

  List<SourceKind> get supported => _factories.keys.toList();
}
