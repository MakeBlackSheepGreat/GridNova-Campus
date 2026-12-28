part of 'declarative_flow.dart';

sealed class _FlowStep {
  const _FlowStep(this.id);
  final String id;
}

class _PromptStep extends _FlowStep {
  const _PromptStep(super.id, this.fields);
  final List<PromptFieldSpec> fields;
}

class _RequestStep extends _FlowStep {
  const _RequestStep(
    super.id,
    this.method,
    this.url,
    this.body,
    this.responseType,
    this.saveAs, {
    this.headers = const {},
    this.formBody,
    this.saveStatusAs,
    this.saveHeadersAs,
    this.saveUrlAs,
    this.urlVar,
    this.redirectMethodPolicy = 'browser',
    this.maxBytes,
    this.followRedirects = true,
  });
  final String method;
  final String? url;

  /// 运行时从变量取完整 URL（用于「先发现链接再请求」的场景，避免
  /// 模板插值把整条 URL 当成参数值做百分号编码）。
  final String? urlVar;
  final Map<String, Object?>? body;
  final String responseType;
  final String saveAs;
  final Map<String, String> headers;
  final Map<String, String>? formBody;
  final String? saveStatusAs;
  final String? saveHeadersAs;
  final String? saveUrlAs;
  final String redirectMethodPolicy;

  /// 本步响应的字节上限；null 表示沿用传输层实例上限（默认 2 MiB）。
  ///
  /// PDF 全链路用它给「确定很大的那一步」单独放宽，同时让其它步骤继续守在
  /// 小上限里，不必把整个会话的上限一起抬高。
  final int? maxBytes;

  /// 是否跟随 3xx；声明 false 时传输层把 3xx 原样返回，登录跳转会在本步
  /// 直接以状态码失败，而不是把 SSO 登录页当正文读进来。
  final bool followRedirects;
}

/// [request] 的 maxBytes 协议上限：与传输层可接受的最大响应体一致（24 MiB）。
const int kFlowRequestMaxBytesLimit = 24 * 1024 * 1024;

class _GpaProjectionStep extends _FlowStep {
  const _GpaProjectionStep(
    super.id,
    this.currentGpa,
    this.currentCredits,
    this.targetGpa,
    this.projectedCredits,
    this.projectedScore,
    this.saveProjectedAs,
    this.saveRequiredAs,
    this.saveReachableAs,
  );
  final String currentGpa,
      currentCredits,
      targetGpa,
      projectedCredits,
      projectedScore,
      saveProjectedAs,
      saveRequiredAs,
      saveReachableAs;
}

class _GradeStatsStep extends _FlowStep {
  const _GradeStatsStep(super.id, this.input, this.saves);
  final String input;
  final Map<String, String> saves;
}

class _GradeAnalysisStep extends _FlowStep {
  const _GradeAnalysisStep(super.id, this.input, this.saves);
  final String input;
  final Map<String, String> saves;
}

class _CreditSummaryStep extends _FlowStep {
  const _CreditSummaryStep(super.id, this.input, this.saves);
  final String input;
  final Map<String, String> saves;
}

class _ExamOverviewStep extends _FlowStep {
  const _ExamOverviewStep(
    super.id,
    this.examsInput,
    this.semestersInput,
    this.nowInput,
    this.scopeInput,
    this.saveSemesterOptionsAs,
    this.saveSemesterScopeAs,
    this.saves,
  );
  final String examsInput;
  final String? semestersInput;
  final String? nowInput;
  final String? scopeInput;
  final String? saveSemesterOptionsAs;
  final String? saveSemesterScopeAs;
  final Map<String, String> saves;
}

class _FilterListStep extends _FlowStep {
  const _FilterListStep(
    super.id,
    this.input,
    this.field,
    this.equals,
    this.equalsVar,
    this.contains,
    this.containsVar,
    this.notEquals,
    this.notEqualsVar,
    this.notEmpty,
    this.matches,
    this.saveAs, {
    this.inVar,
    this.inFieldVar,
    this.inField,
    this.afterVar,
    this.beforeVar,
    this.inclusive = true,
    this.fields,
    this.optionalVars = false,
    this.trimVar = false,
  });
  final String input;
  final String field;
  final Object? equals;
  final String? equalsVar;
  final String? contains;
  final String? containsVar;
  final Object? notEquals;
  final String? notEqualsVar;
  final bool? notEmpty;
  final String? matches;
  final String saveAs;
  final String? inVar;
  final String? inFieldVar;
  final String? inField;
  final String? afterVar;
  final String? beforeVar;
  final bool inclusive;

  /// 多字段拼接后再做文本谓词；为空表示只用 [field]。
  final List<String>? fields;

  /// 引用变量缺失/为 null 时跳过该谓词（可选条件），默认按旧行为判不匹配。
  final bool optionalVars;

  /// `containsVar` 的针值是否先去首尾空白，默认保留原样。
  final bool trimVar;
}

/// `sort_list` 的一条排序键。
class _SortKey {
  const _SortKey({
    this.field,
    this.fieldVar,
    this.orderVar,
    this.descending = false,
    this.missingFirst = false,
    this.kind = 'auto',
  });
  final String? field;

  /// 运行期取字段名：变量缺失或为空时该排序键整体跳过（中性）。
  final String? fieldVar;

  /// 运行期取方向：`desc` 为降序，其余按升序。
  final String? orderVar;
  final bool descending;
  final bool missingFirst;
  final String kind;
}

class _SortListStep extends _FlowStep {
  const _SortListStep(super.id, this.input, this.keys, this.saveAs);
  final String input;
  final List<_SortKey> keys;
  final String saveAs;
}

class _FallbackValueStep extends _FlowStep {
  const _FallbackValueStep(
    super.id,
    this.input,
    this.allowedVar,
    this.fallback,
    this.saveAs,
  );
  final String input;
  final String? allowedVar;
  final Object? fallback;
  final String saveAs;
}

class _CountListStep extends _FlowStep {
  const _CountListStep(
    super.id,
    this.input, {
    this.saveAs,
    this.saveNonEmptyAs,
  });
  final String input;
  final String? saveAs;
  final String? saveNonEmptyAs;
}

class _PlanLookupStep extends _FlowStep {
  const _PlanLookupStep(
    super.id,
    this.majorInput,
    this.plansInput, {
    this.majorField = 'major',
    this.coursesField = 'degreeCourses',
    this.savePlanAs,
    this.savePlanIndexAs,
    this.savePlanMajorAs,
    this.saveHasPlanAs,
    this.saveCoursesAs,
  });
  final String majorInput;
  final String plansInput;
  final String majorField;
  final String coursesField;
  final String? savePlanAs;
  final String? savePlanIndexAs;
  final String? savePlanMajorAs;
  final String? saveHasPlanAs;
  final String? saveCoursesAs;
}

class _DegreeMatchStep extends _FlowStep {
  const _DegreeMatchStep(
    super.id,
    this.coursesInput,
    this.degreeCoursesInput, {
    this.nameField = 'courseName',
    this.codeField = 'courseCode',
    this.saveRowsAs,
    this.saveDegreeCountAs,
  });
  final String coursesInput;
  final String degreeCoursesInput;
  final String nameField;
  final String codeField;
  final String? saveRowsAs;
  final String? saveDegreeCountAs;
}

class _DegreeProgressStep extends _FlowStep {
  const _DegreeProgressStep(
    super.id,
    this.planInput,
    this.gradesInput, {
    this.totalCreditsInput,
    this.nameField = 'courseName',
    this.codeField = 'courseCode',
    required this.saves,
  });
  final String planInput;
  final String gradesInput;
  final String? totalCreditsInput;
  final String nameField;
  final String codeField;
  final Map<String, String> saves;
}

class _LimitListStep extends _FlowStep {
  const _LimitListStep(super.id, this.input, this.max, this.saveAs);
  final String input;
  final int max;
  final String saveAs;
}

class _GroupRowsStep extends _FlowStep {
  const _GroupRowsStep(
    super.id,
    this.input, {
    required this.keyFields,
    this.nameField,
    this.ignoreWhitespace = false,
    this.unifyHyphens = false,
    this.countAs = 'count',
    this.sumFields = const {},
    this.firstRowAs = 'row',
    this.detailField,
    this.detailAs,
    this.detailSeparator = '、',
    this.skipEmpty = true,
    required this.saveAs,
  });
  final String input;
  final List<String> keyFields;
  final String? nameField;
  final bool ignoreWhitespace;
  final bool unifyHyphens;
  final String countAs;
  final Map<String, String> sumFields;
  final String firstRowAs;
  final String? detailField;
  final String? detailAs;
  final String detailSeparator;
  final bool skipEmpty;
  final String saveAs;
}

class _FormatNumberStep extends _FlowStep {
  const _FormatNumberStep(
    super.id,
    this.input, {
    this.decimals = 2,
    this.trimZeros = true,
    this.nullText = '—',
    this.multiplier = 1,
    required this.saveAs,
  });
  final String input;
  final int decimals;
  final bool trimZeros;
  final String nullText;
  final double multiplier;
  final String saveAs;
}

class _CalendarAddStep extends _FlowStep {
  const _CalendarAddStep(
    super.id,
    this.title,
    this.startAt,
    this.endAt, {
    this.relatedExamId,
    this.relatedExamAt,
    this.saveOkAs,
  });
  final String title;
  final String startAt;
  final String endAt;
  final String? relatedExamId;
  final String? relatedExamAt;
  final String? saveOkAs;
}

class _CalendarUpdateStep extends _FlowStep {
  const _CalendarUpdateStep(
    super.id,
    this.input,
    this.startAt, {
    this.endAt,
    this.saveOkAs,
    this.saveErrorAs,
  });
  final String input;
  final String? startAt;
  final String? endAt;
  final String? saveOkAs;
  final String? saveErrorAs;
}

class _CalendarRemoveStep extends _FlowStep {
  const _CalendarRemoveStep(super.id, this.input, {this.saveOkAs});
  final String input;
  final String? saveOkAs;
}

class _MatchRequirementsStep extends _FlowStep {
  const _MatchRequirementsStep(
    super.id,
    this.input,
    this.requirements,
    this.saves,
  );
  final String input;
  final List<Map<String, Object?>> requirements;
  final Map<String, String> saves;
}

class _SemesterOverviewStep extends _FlowStep {
  const _SemesterOverviewStep(
    super.id,
    this.semesters,
    this.builtin,
    this.now,
    this.activeId,
    this.monthIn,
    this.saveListAs,
    this.saveMonthAs,
  );
  final String semesters;
  final String? builtin;
  final String? now;
  final String? activeId;
  final String? monthIn;
  final String saveListAs;
  final String? saveMonthAs;
}

class _HolidayOverviewStep extends _FlowStep {
  const _HolidayOverviewStep(
    super.id,
    this.holidays,
    this.month,
    this.now,
    this.saveMarksAs,
    this.saveUpcomingAs,
  );
  final String holidays;
  final String month;
  final String? now;
  final String? saveMarksAs;
  final String? saveUpcomingAs;
}

class _MapValueStep extends _FlowStep {
  const _MapValueStep(
    super.id,
    this.input,
    this.values,
    this.saveAs, {
    required this.hasDefault,
    this.defaultValue,
  });
  final String input;
  final Map<String, Object?> values;
  final String saveAs;
  final bool hasDefault;
  final Object? defaultValue;
}

class _SessionActivateStep extends _FlowStep {
  const _SessionActivateStep(
    super.id,
    this.input,
    this.saveAs, {
    this.verifyExisting = false,
  });
  final String? input;
  final String saveAs;
  final bool verifyExisting;
}

class _SessionLogoutStep extends _FlowStep {
  const _SessionLogoutStep(super.id);
}

class _StorageReadStep extends _FlowStep {
  const _StorageReadStep(super.id, this.key, this.saveAs, this.defaultValue);
  final String key;
  final String saveAs;
  final Object? defaultValue;
}

class _StorageWriteStep extends _FlowStep {
  const _StorageWriteStep(super.id, this.key, this.input);
  final String key;
  final String input;
}

class _StorageRemoveStep extends _FlowStep {
  const _StorageRemoveStep(super.id, this.key);
  final String key;
}

class _DefaultVarStep extends _FlowStep {
  const _DefaultVarStep(super.id, this.input, this.defaultValue, this.saveAs);
  final String input;
  final Object? defaultValue;
  final String saveAs;
}

class _ParseJsonStep extends _FlowStep {
  const _ParseJsonStep(super.id, this.input, this.saveAs);
  final String input;
  final String saveAs;
}

class _SetStep extends _FlowStep {
  const _SetStep(super.id, this.value, this.saveAs);
  final Object? value;
  final String saveAs;
}

class _RandomStringStep extends _FlowStep {
  const _RandomStringStep(super.id, this.length, this.saveAs);
  final int length;
  final String saveAs;
}

class _DateMathStep extends _FlowStep {
  const _DateMathStep(
    super.id,
    this.input,
    this.offsetDays,
    this.clampMinToday,
    this.format,
    this.saveAs,
  );
  final String? input;
  final int offsetDays;
  final bool clampMinToday;
  final String format;
  final String saveAs;
}

class _DateCalcStep extends _FlowStep {
  const _DateCalcStep(
    super.id,
    this.input,
    this.start,
    this.offsetMinutes,
    this.saves,
  );
  final String? input;
  final String? start;
  final int offsetMinutes;
  final Map<String, String> saves;
}

class _SemesterTermsStep extends _FlowStep {
  const _SemesterTermsStep(
    super.id, {
    this.semester,
    this.page,
    this.now,
    this.studentId,
    this.studentIdYearDigits = 4,
    this.minEnrollmentYear = 2015,
    this.historyYears = 3,
    this.indexCodes = kDefaultTermIndexCodes,
    this.saveXnmAs,
    this.saveXqmAs,
    this.saveSourceAs,
    this.saveTermsAs,
    this.saveSemesterIdAs,
  });

  final String? semester;
  final String? page;
  final String? now;
  final String? studentId;
  final int studentIdYearDigits;
  final int minEnrollmentYear;
  final int historyYears;
  final List<String> indexCodes;
  final String? saveXnmAs;
  final String? saveXqmAs;
  final String? saveSourceAs;
  final String? saveTermsAs;
  final String? saveSemesterIdAs;
}

class _CalendarCandidate {
  const _CalendarCandidate({
    required this.url,
    required this.method,
    required this.label,
    required this.redirectMethodPolicy,
    this.jsonBody,
    this.formBody,
    this.headers = const {},
  });

  final String url;
  final String method;
  final String label;
  final String redirectMethodPolicy;
  final Map<String, Object?>? jsonBody;
  final Map<String, String>? formBody;
  final Map<String, String> headers;
}

class _CalendarTermsStep extends _FlowStep {
  const _CalendarTermsStep(
    super.id, {
    required this.candidates,
    required this.rules,
    required this.saveTermsAs,
    required this.allowEmpty,
    this.saveSourceAs,
  });

  final List<_CalendarCandidate> candidates;
  final CalendarTermRules rules;
  final String saveTermsAs;
  final bool allowEmpty;
  final String? saveSourceAs;
}

class _MapFieldSpec {
  const _MapFieldSpec({
    this.path,
    this.valueTemplate,
    required this.type,
    this.regex,
    this.group = 0,
    this.hasDefault = false,
    this.defaultValue,
    this.map,
    this.offset,
  });
  final String? path;
  final String? valueTemplate;
  final String type;
  final String? regex;
  final int group;
  final bool hasDefault;
  final Object? defaultValue;
  final Map<String, Object?>? map;
  final int? offset;
}

class _MapRecordsStep extends _FlowStep {
  const _MapRecordsStep(
    super.id,
    this.input,
    this.saveAs,
    this.itemsPath,
    this.fields,
    this.itemsMissingAsEmpty,
    this.skipNonMapItems,
  );
  final String input;
  final String saveAs;
  final String? itemsPath;
  final Map<String, _MapFieldSpec> fields;
  final bool itemsMissingAsEmpty;
  final bool skipNonMapItems;
}

class FlowCaptchaChallenge {
  const FlowCaptchaChallenge({required this.imageBytes, required this.hint});
  final Uint8List imageBytes;
  final String hint;
}

typedef CaptchaHandler =
    Future<String?> Function(FlowCaptchaChallenge challenge);

class _CaptchaStep extends _FlowStep {
  const _CaptchaStep(
    super.id,
    this.image,
    this.saveAs,
    this.hint, {
    this.whenVar,
  });
  final String image;
  final String saveAs;
  final String hint;

  /// 条件触发：只有该布尔变量为真时才向用户弹窗。
  ///
  /// 真实教务是「先请求，被重定向到登录页或返回验证码页时才需要输码」，无条件
  /// 弹窗会在每次正常同步时打断用户。为 null 时保持历史行为（无条件弹窗）；
  /// 条件为假时本步骤整体跳过，[saveAs] 写入空串占位，让后续请求模板仍能解析。
  final String? whenVar;
}

class _EmitStep extends _FlowStep {
  const _EmitStep(super.id, this.input, this.saveAs);
  final String input;
  final String saveAs;
}

class _AssertStep extends _FlowStep {
  const _AssertStep(
    super.id,
    this.input, {
    required this.hasEquals,
    required this.equals,
    required this.hasNotEquals,
    required this.notEquals,
    required this.contains,
    required this.notContains,
    required this.containsVar,
    required this.notContainsVar,
    required this.matches,
    required this.empty,
    required this.gtVar,
    required this.gteVar,
    required this.ltVar,
    required this.lteVar,
    required this.message,
    required this.errorKind,
    required this.onFailContinue,
    required this.saveOkAs,
  });
  final String input;
  final bool hasEquals;
  final Object? equals;
  final bool hasNotEquals;
  final Object? notEquals;
  final String? contains;
  final String? notContains;
  final String? containsVar;
  final String? notContainsVar;
  final String? matches;
  final bool? empty;
  final String? gtVar;
  final String? gteVar;
  final String? ltVar;
  final String? lteVar;
  final String? message;

  /// 断言失败时向外报告的错误类型。
  ///
  /// `needsLogin` 让插件显式声明「这条断言就是登录态校验」，宿主据此把失败映射
  /// 成「需要重新登录」而不是普通同步失败；缺省 `null` 仍按普通断言失败处理。
  final String? errorKind;

  /// 断言失败时的处理方式：false = 抛错中断本轮（历史行为），
  /// true = 记录失败标记后继续执行后续步骤。
  ///
  /// 允许「先探测、需要时再处理」：插件可以用一条 onFail 为 continue 的断言判断
  /// 响应里有没有验证码页标记，再用 [saveOkAs] 的结果做后续条件触发。
  final bool onFailContinue;

  /// 断言结果写入的布尔变量名：通过写 true、未通过写 false。
  ///
  /// onFail 为 continue 时缺省为步骤 id 加 Ok 后缀（probe 对应 probeOk），也可以用
  /// saveOkAs 显式命名；未声明 onFail 且未声明 saveOkAs 时为 null，即不写入任何
  /// 变量（保持历史行为）。
  final String? saveOkAs;
}

class _ExtractStep extends _FlowStep {
  const _ExtractStep(
    super.id,
    this.input,
    this.format, {
    required this.saveAs,
    this.selector,
    this.attribute,
    this.path,
    this.pattern,
    this.group = 0,
    this.optional = false,
    this.defaultValue,
  });
  final String input;
  final String format;
  final String saveAs;
  final String? selector;
  final String? attribute;
  final String? path;
  final String? pattern;
  final int group;
  final bool optional;
  final Object? defaultValue;
}

/// `match_records` 的一条过滤规则：`groupSum` 数值列校验或 `groupNotEmpty`。
class _RecordRule {
  const _RecordRule.sum(String this.target, this.parts)
    : kind = 'groupSum',
      group = null;
  const _RecordRule.notEmpty(String this.group)
    : kind = 'groupNotEmpty',
      target = null,
      parts = const [];

  final String kind;
  final String? target;
  final List<String> parts;
  final String? group;
}

/// `match_records` 的单条 flag 条件；正则以源码形式保留，供隔离区重建。
class _RecordCondition {
  const _RecordCondition({required this.kind, this.group, this.patternSource});

  final String kind;
  final String? group;
  final String? patternSource;
}

/// `match_records` 的一条 flag：`all` 全真或 `any` 任一为真。
class _RecordFlag {
  const _RecordFlag({required this.requireAll, required this.conditions});
  final bool requireAll;
  final List<_RecordCondition> conditions;
}

class _MatchRecordsStep extends _FlowStep {
  const _MatchRecordsStep(
    super.id, {
    required this.input,
    required this.itemPath,
    required this.patternSource,
    required this.groupNames,
    required this.requireItemMatchesSource,
    required this.rules,
    required this.flags,
    required this.dedupeBy,
    required this.max,
    required this.maxMillis,
    required this.multiLine,
    required this.caseSensitive,
    required this.allowEmpty,
    required this.saveAs,
  });
  final String input;
  final String? itemPath;
  final String patternSource;
  final List<String> groupNames;
  final String? requireItemMatchesSource;
  final List<_RecordRule> rules;
  final Map<String, _RecordFlag> flags;
  final List<String> dedupeBy;
  final int max;
  final int maxMillis;
  final bool multiLine;
  final bool caseSensitive;
  final bool allowEmpty;
  final String saveAs;
}

class _CryptoStep extends _FlowStep {
  const _CryptoStep(
    super.id,
    this.algorithm,
    this.input,
    this.encoding,
    this.saveAs, {
    this.modulus,
    this.exponent,
    this.key,
    this.iv,
  });
  final String algorithm;
  final String input;
  final String encoding;
  final String saveAs;
  final String? modulus;
  final String? exponent;
  final String? key;
  final String? iv;
}

class _ParseTableStep extends _FlowStep {
  const _ParseTableStep(
    super.id,
    this.input,
    this.tableSelector,
    this.columns,
    this.saveAs, {
    this.tableIndex = 0,
  });
  final String input;
  final String tableSelector;
  final Map<String, String> columns;
  final String saveAs;
  final int tableIndex;
}

class _TableColumnSpec {
  const _TableColumnSpec({required this.aliases, required this.optional});
  final List<String> aliases;
  final bool optional;
}

class _ParseTablesStep extends _FlowStep {
  const _ParseTablesStep(
    super.id,
    this.input,
    this.tableSelector,
    this.columns,
    this.saveAs, {
    this.all = false,
    this.tableIndex = 0,
    this.allowEmpty = false,
  });
  final String input;
  final String tableSelector;
  final Map<String, _TableColumnSpec> columns;
  final String saveAs;
  final bool all;
  final int tableIndex;
  final bool allowEmpty;
}

class _ParseTableGridStep extends _FlowStep {
  const _ParseTableGridStep(
    super.id,
    this.input,
    this.tableSelector,
    this.saveAs, {
    this.tableIndex = 0,
    this.headerRows = 0,
    this.skipEmptyRows = true,
    this.allowEmpty = false,
  });
  final String input;
  final String tableSelector;
  final String saveAs;
  final int tableIndex;
  final int headerRows;
  final bool skipEmptyRows;
  final bool allowEmpty;
}

class _ParseTableIndexStep extends _FlowStep {
  const _ParseTableIndexStep(
    super.id,
    this.input,
    this.tableSelector,
    this.saveAs, {
    this.headerRows = 1,
    this.includeEmpty = false,
    this.allowEmpty = false,
  });
  final String input;
  final String tableSelector;
  final String saveAs;
  final int headerRows;
  final bool includeEmpty;
  final bool allowEmpty;
}

class _TableClassifyStep extends _FlowStep {
  const _TableClassifyStep(
    super.id,
    this.input,
    this.tableSelector,
    this.saveAs, {
    this.tableIndex = 0,
    this.all = false,
    this.allowEmpty = false,
  });
  final String input;
  final String tableSelector;
  final String saveAs;
  final int tableIndex;
  final bool all;
  final bool allowEmpty;
}

class _ParseTimetableTableStep extends _FlowStep {
  const _ParseTimetableTableStep(
    super.id,
    this.input,
    this.tableSelector,
    this.saveAs, {
    this.tableIndex = 0,
    this.semesterId = '',
    this.allowEmpty = false,
    this.cellBlockSelector,
  });
  final String input;
  final String tableSelector;
  final String saveAs;
  final int tableIndex;
  final String semesterId;
  final bool allowEmpty;
  final String? cellBlockSelector;
}

class _ParseTimetableTablesStep extends _FlowStep {
  const _ParseTimetableTablesStep(
    super.id,
    this.input,
    this.tableSelector,
    this.saveAs, {
    this.headerRows = kGenericTableHeadScanRows,
    this.semesterId = '',
    this.allowEmpty = false,
    this.cellBlockSelector,
  });
  final String input;
  final String tableSelector;
  final String saveAs;
  final int headerRows;
  final String semesterId;
  final bool allowEmpty;
  final String? cellBlockSelector;
}

class _ParseTimetableRowsStep extends _FlowStep {
  const _ParseTimetableRowsStep(
    super.id,
    this.input,
    this.saveAs, {
    this.semesterId = '',
    this.allowEmpty = false,
  });
  final String input;
  final String saveAs;
  final String semesterId;
  final bool allowEmpty;
}

class _AppendListStep extends _FlowStep {
  const _AppendListStep(super.id, this.inputs, this.saveAs, {this.uniqueBy});
  final List<String> inputs;
  final String saveAs;
  final String? uniqueBy;
}

class _ExtractLinksStep extends _FlowStep {
  const _ExtractLinksStep(
    super.id, {
    required this.input,
    required this.baseUrl,
    required this.selector,
    required this.sources,
    required this.labelFields,
    required this.includeTextAny,
    required this.matchAny,
    required this.labelPattern,
    required this.excludeTextAny,
    required this.excludeUrlContains,
    required this.max,
    required this.unwrapQueryParam,
    required this.pdfSignal,
    required this.excludeExtensions,
    required this.downloadMarkers,
    required this.majorFilter,
    required this.saveAs,
  });
  final String input;
  final String baseUrl;
  final String? selector;
  final List<String> sources;
  final List<String> labelFields;
  final List<String> includeTextAny;
  final List<String> matchAny;
  final RegExp? labelPattern;
  final List<String> excludeTextAny;
  final List<String> excludeUrlContains;
  final int max;
  final String? unwrapQueryParam;
  final String pdfSignal;
  final List<String> excludeExtensions;
  final List<String> downloadMarkers;
  final _MajorFilterSpec? majorFilter;
  final String saveAs;
}

/// `extract_links.majorFilter` 的声明式参数：宿主只提供机制，词表全部由插件给出。
class _MajorFilterSpec {
  const _MajorFilterSpec({
    required this.major,
    required this.majorSuffix,
    required this.planKeywords,
    required this.notMajorTokens,
    required this.orgSuffixes,
    required this.stripSuffixes,
    required this.stripPrefixes,
  });
  final String major;
  final String? majorSuffix;
  final List<String> planKeywords;
  final List<String> notMajorTokens;
  final List<String> orgSuffixes;
  final List<String> stripSuffixes;
  final List<String> stripPrefixes;
}

class _FetchUrlsStep extends _FlowStep {
  const _FetchUrlsStep(
    super.id,
    this.input,
    this.headers,
    this.responseType,
    this.max,
    this.saveAs,
  );
  final String input;
  final Map<String, String> headers;
  final String responseType;
  final int max;
  final String saveAs;
}

class _HttpPagesStep extends _FlowStep {
  const _HttpPagesStep(
    super.id,
    this.firstUrl,
    this.nextUrlTemplate,
    this.pageStart,
    this.maxPages,
    this.totalPattern,
    this.totalFallbackPattern,
    this.stopIfContainsAny,
    this.headers,
    this.responseType, {
    this.savePagesAs,
    this.saveHtmlAs,
    this.saveCountAs,
  });
  final String firstUrl;
  final String? nextUrlTemplate;
  final int pageStart;
  final int maxPages;
  final String? totalPattern;

  /// 总页数兜底正则：`totalPattern` 未命中时用它（默认见
  /// [kHttpPagesDefaultTotalFallbackPattern]）。`null` 表示不兜底。
  final String? totalFallbackPattern;
  final List<String> stopIfContainsAny;
  final Map<String, String> headers;
  final String responseType;
  final String? savePagesAs;
  final String? saveHtmlAs;
  final String? saveCountAs;
}

/// `http_pages` 的总页数兜底正则（默认值）。
///
/// 很多教务分页页只给「末页」链接 `...page.pageNum=N`，页面里没有「共 N 页」文字；
/// 命中时按 N+1 作为总页数（该链接指向最后一页），否则末页会少抓一页。
const String kHttpPagesDefaultTotalFallbackPattern = r'page\.pageNum=(\d+)';

class _HtmlRecordFieldSpec {
  const _HtmlRecordFieldSpec({
    required this.selectors,
    required this.attributes,
    required this.textFallback,
    required this.regex,
    required this.group,
    required this.optional,
    required this.hasDefault,
    required this.defaultValue,
  });
  final List<String> selectors;
  final List<String> attributes;
  final bool textFallback;
  final String? regex;
  final int group;
  final bool optional;
  final bool hasDefault;
  final Object? defaultValue;
}

class _ParseHtmlRecordsStep extends _FlowStep {
  const _ParseHtmlRecordsStep(
    super.id,
    this.input,
    this.itemSelectors,
    this.fields,
    this.allowEmpty,
    this.saveAs,
  );
  final String input;
  final List<String> itemSelectors;
  final Map<String, _HtmlRecordFieldSpec> fields;
  final bool allowEmpty;
  final String saveAs;
}

class _PdfTextStep extends _FlowStep {
  const _PdfTextStep(
    super.id,
    this.input,
    this.maxPages,
    this.maxChars,
    this.saveAs,
  );
  final String input;
  final int maxPages;
  final int maxChars;
  final String saveAs;
}

final RegExp _placeholder = RegExp(r'\{\{([a-z][a-zA-Z0-9]*)(\?)?\}\}');

void _validateTemplateString(String value, String path) {
  if (value.length > 4096) throw PluginFailure('FLOW_INVALID', '$path 过长');
  final stripped = value.replaceAll(_placeholder, '');
  if (stripped.contains('{{') || stripped.contains('}}')) {
    throw PluginFailure('FLOW_INVALID', '$path 含非法模板占位符');
  }
}

void _validateTemplateValue(Object? value, String path) {
  if (value is String) {
    _validateTemplateString(value, path);
    return;
  }
  if (value is Map) {
    for (final entry in value.entries) {
      if (entry.key is! String) {
        throw PluginFailure('FLOW_INVALID', '$path 的对象键须为文本');
      }
      _validateTemplateValue(entry.value, '$path.${entry.key}');
    }
    return;
  }
  if (value is List) {
    for (var i = 0; i < value.length; i++) {
      _validateTemplateValue(value[i], '$path[$i]');
    }
    return;
  }
  if (value is num || value is bool || value == null) return;
  throw PluginFailure('FLOW_INVALID', '$path 含不支持的值');
}

String _scalarText(Object? value) {
  if (value is String || value is num || value is bool) return '$value';
  throw const PluginFailure('FLOW_TEMPLATE_TYPE', '模板变量须为文本、数字或布尔值');
}

String _interpolate(
  String template,
  Map<String, Object?> vars, {
  bool uriEncode = false,
  bool rejectCrlf = false,
}) {
  return template.replaceAllMapped(_placeholder, (match) {
    final key = match.group(1)!;
    final optional = match.group(2) != null;
    if (!vars.containsKey(key) || (optional && vars[key] == null)) {
      if (optional) return '';
      throw PluginFailure('FLOW_VARIABLE_MISSING', '模板引用了不存在的变量：$key');
    }
    final text = _scalarText(vars[key]);
    if (rejectCrlf && (text.contains('\r') || text.contains('\n'))) {
      throw const PluginFailure('FLOW_TEMPLATE_INVALID', '模板变量包含非法换行');
    }
    return uriEncode ? Uri.encodeComponent(text) : text;
  });
}

Object? _resolveV2(Object? template, Map<String, Object?> vars) {
  if (template is String) {
    final exact = _placeholder.firstMatch(template);
    if (exact != null && exact.start == 0 && exact.end == template.length) {
      final key = exact.group(1)!;
      final optional = exact.group(2) != null;
      if (!vars.containsKey(key) || (optional && vars[key] == null)) {
        if (optional) return '';
        throw PluginFailure('FLOW_VARIABLE_MISSING', '请求模板引用了不存在的变量：$key');
      }
      final value = vars[key];
      if (value is Map || value is List) {
        throw const PluginFailure('FLOW_TEMPLATE_TYPE', '模板变量类型不符合请求结构');
      }
      return value;
    }
    return _interpolate(template, vars);
  }
  if (template is Map) {
    return {
      for (final entry in template.entries)
        entry.key as String: _resolveV2(entry.value, vars),
    };
  }
  if (template is List) {
    return [for (final item in template) _resolveV2(item, vars)];
  }
  return template;
}

Set<String> _missingTemplateVars(Object? template, Map<String, Object?> vars) {
  final missing = <String>{};
  void walk(Object? value) {
    if (value is String) {
      for (final match in _placeholder.allMatches(value)) {
        if (match.group(2) != null) continue;
        final key = match.group(1)!;
        if (!vars.containsKey(key)) missing.add(key);
      }
      return;
    }
    if (value is Map) {
      for (final item in value.values) {
        walk(item);
      }
      return;
    }
    if (value is List) {
      for (final item in value) {
        walk(item);
      }
    }
  }

  walk(template);
  return missing;
}

Object? _readJsonPath(Object? source, String path) {
  Object? current = source;
  for (final segment in path.split('.')) {
    if (current is Map) {
      if (!current.containsKey(segment)) {
        throw const PluginFailure('FLOW_EXTRACT_NOT_FOUND', 'JSON 路径不存在');
      }
      current = current[segment];
    } else if (current is List) {
      final index = int.tryParse(segment);
      if (index == null || index < 0 || index >= current.length) {
        throw const PluginFailure('FLOW_EXTRACT_NOT_FOUND', 'JSON 数组索引无效');
      }
      current = current[index];
    } else {
      throw const PluginFailure('FLOW_EXTRACT_NOT_FOUND', 'JSON 路径中间节点不是容器');
    }
  }
  return current;
}

Object? _coerceMappedValue(Object? raw, String type, String field) {
  if (type == 'auto' || raw == null) return raw;
  if (type == 'string') return _scalarText(raw).trim();
  if (type == 'int') {
    if (raw is int) return raw;
    if (raw is num && raw == raw.roundToDouble()) return raw.toInt();
    final v = int.tryParse('$raw'.trim());
    if (v == null) throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 无法转为整数');
    return v;
  }
  if (type == 'double') {
    final v = raw is num ? raw.toDouble() : double.tryParse('$raw'.trim());
    if (v == null) throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 无法转为数字');
    return v;
  }
  if (type == 'weeks') {
    if (raw is List) {
      final out = <int>[];
      for (final item in raw) {
        final v = item is int ? item : int.tryParse('$item');
        if (v == null || v < 1 || v > 60) {
          throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 周次无效');
        }
        if (!out.contains(v)) out.add(v);
      }
      return out..sort();
    }
    final text = _scalarText(raw).replaceAll(RegExp(r'\s'), '');
    final out = <int>{};
    for (final part in text.split(RegExp(r'[,，]'))) {
      if (part.isEmpty) continue;
      final m = RegExp(
        r'^(\d{1,2})(?:-(\d{1,2}))?周?(?:\(([单双])\))?$',
      ).firstMatch(part);
      if (m == null) {
        throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 周次格式无效');
      }
      final a = int.parse(m.group(1)!);
      final b = int.parse(m.group(2) ?? m.group(1)!);
      final parity = m.group(3);
      if (a < 1 || b < a || b > 60) {
        throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 周次范围无效');
      }
      for (var w = a; w <= b; w++) {
        if (parity == '单' && w.isEven) continue;
        if (parity == '双' && w.isOdd) continue;
        out.add(w);
      }
    }
    return out.toList()..sort();
  }
  if (type == 'weeks') {
    if (raw is List) {
      final out = <int>[];
      for (final item in raw) {
        final v = item is int ? item : int.tryParse('$item');
        if (v == null || v < 1 || v > 60) {
          throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 周次无效');
        }
        if (!out.contains(v)) out.add(v);
      }
      return out..sort();
    }
    final text = _scalarText(raw).replaceAll(RegExp(r'\s'), '');
    final out = <int>{};
    for (final part in text.split(RegExp(r'[,，]'))) {
      if (part.isEmpty) continue;
      final m = RegExp(
        r'^(\d{1,2})(?:-(\d{1,2}))?周?(?:\(([单双])\))?$',
      ).firstMatch(part);
      if (m == null) {
        throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 周次格式无效');
      }
      final a = int.parse(m.group(1)!);
      final b = int.parse(m.group(2) ?? m.group(1)!);
      final parity = m.group(3);
      if (a < 1 || b < a || b > 60) {
        throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 周次范围无效');
      }
      for (var w = a; w <= b; w++) {
        if (parity == '单' && w.isEven) continue;
        if (parity == '双' && w.isOdd) continue;
        out.add(w);
      }
    }
    return out.toList()..sort();
  }
  if (type == 'bool') {
    if (raw is bool) return raw;
    final s = '$raw'.trim().toLowerCase();
    if (s == 'true' || s == '1') return true;
    if (s == 'false' || s == '0') return false;
    throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 无法转为布尔值');
  }
  return raw;
}

Object? _applyMapTransforms(Object? raw, _MapFieldSpec spec, String field) {
  if (raw == null) return null;
  if (spec.regex != null) {
    final text = _scalarText(raw);
    final match = RegExp(spec.regex!).firstMatch(text);
    if (match == null || spec.group > match.groupCount) {
      if (!spec.hasDefault) {
        throw PluginFailure('FLOW_EXTRACT_NOT_FOUND', '字段 $field 正则未匹配');
      }
      raw = spec.defaultValue;
    } else {
      raw = match.group(spec.group);
    }
    if (raw == null) return null;
  }
  if (spec.map != null) {
    final key = _scalarText(raw);
    final lookup = spec.map!;
    if (lookup.containsKey(key)) {
      raw = lookup[key];
    } else if (spec.hasDefault) {
      raw = spec.defaultValue;
    } else {
      throw PluginFailure('FLOW_MAP_NOT_FOUND', '字段 $field 未找到映射值：$key');
    }
    if (raw == null) return null;
  }
  if (spec.offset != null) {
    final number = raw is int ? raw : int.tryParse(_scalarText(raw).trim());
    if (number == null) {
      throw PluginFailure('FLOW_MAP_INVALID', '字段 $field 无法应用数值偏移');
    }
    raw = number + spec.offset!;
  }
  return raw;
}

String _variableName(Map<String, Object?> json, String key, String op) {
  final value = json[key];
  if (value is! String || !RegExp(r'^[a-z][a-zA-Z0-9]*$').hasMatch(value)) {
    throw PluginFailure('FLOW_INVALID', '$op.$key 变量名无效');
  }
  return value;
}

String _fieldName(
  Map<String, Object?> json,
  String key,
  String op,
  String fallback,
) {
  final value = json[key];
  if (value == null) return fallback;
  if (value is! String ||
      value.isEmpty ||
      !RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,63}$').hasMatch(value)) {
    throw PluginFailure('FLOW_INVALID', '$op.$key 字段名无效');
  }
  return value;
}

Map<String, Object?> _requireObject(Object? value, String path) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), item));
  }
  throw PluginFailure('FLOW_INVALID', '$path 须为对象');
}

void _flowKeys(Map<String, Object?> value, Set<String> allowed, String path) {
  final unknown = value.keys.where((key) => !allowed.contains(key)).toList();
  if (unknown.isNotEmpty) {
    throw PluginFailure('FLOW_INVALID', '$path 含未知字段：${unknown.join(', ')}');
  }
}

String _str(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is String && value.isNotEmpty) return value;
  throw PluginFailure('FLOW_INVALID', '字段 $key 须为非空文本');
}

List<String> _stringList(
  Object? raw,
  String path, {
  required int maxItems,
  required int maxLength,
}) {
  if (raw == null) return const [];
  if (raw is! List || raw.isEmpty || raw.length > maxItems) {
    throw PluginFailure('FLOW_INVALID', '$path 须为 1..$maxItems 项数组');
  }
  final out = <String>[];
  for (final item in raw) {
    if (item is! String || item.isEmpty || item.length > maxLength) {
      throw PluginFailure('FLOW_INVALID', '$path 项无效');
    }
    out.add(item);
  }
  return List.unmodifiable(out);
}

List<String> _tokenList(
  Object? raw,
  String path, {
  required Iterable<String> allowed,
  required int maxItems,
}) {
  if (raw == null) return const [];
  final values = _stringList(raw, path, maxItems: maxItems, maxLength: 24);
  for (final value in values) {
    if (!allowed.contains(value)) {
      throw PluginFailure('FLOW_INVALID', '$path 含不支持取值：$value');
    }
  }
  if (values.toSet().length != values.length) {
    throw PluginFailure('FLOW_INVALID', '$path 含重复取值');
  }
  return values;
}

List<String> _extensionList(Object? raw, String path) {
  final values = _stringList(raw, path, maxItems: 32, maxLength: 8);
  for (final value in values) {
    if (!RegExp(r'^[a-z0-9]{1,6}$').hasMatch(value)) {
      throw PluginFailure('FLOW_INVALID', '$path 项须为小写扩展名');
    }
  }
  return values;
}

RegExp _compileFlowRegex(
  String source,
  String path, {
  required int maxLength,
  required bool multiLine,
  required bool caseSensitive,
}) {
  if (source.isEmpty || source.length > maxLength) {
    throw PluginFailure('FLOW_INVALID', '$path 无效');
  }
  try {
    return RegExp(source, multiLine: multiLine, caseSensitive: caseSensitive);
  } on FormatException {
    throw PluginFailure('FLOW_INVALID', '$path 正则无效');
  }
}

/// 按声明顺序取出命名组名，供 `match_records` 稳定字段顺序使用。
List<String> _recordGroupNames(String pattern) {
  final names = <String>[];
  for (final match in RegExp(
    r'\(\?<([a-zA-Z][a-zA-Z0-9_]*)>',
  ).allMatches(pattern)) {
    final name = match.group(1)!;
    if (!names.contains(name)) names.add(name);
  }
  return names;
}

_RecordCondition _recordCondition(
  Object? raw, {
  required List<String> groups,
  required bool multiLine,
  required bool caseSensitive,
}) {
  const path = 'match_records.flags';
  final condition = _requireObject(raw, path);
  _flowKeys(condition, const {
    'itemMatches',
    'groupNotEmpty',
    'groupMatches',
  }, path);
  if (condition.length != 1) {
    throw const PluginFailure('FLOW_INVALID', 'match_records.flags 条件须且只能声明一种');
  }
  if (condition.containsKey('itemMatches')) {
    final source = _str(condition, 'itemMatches').trim();
    _compileFlowRegex(
      source,
      '$path.itemMatches',
      maxLength: 256,
      multiLine: multiLine,
      caseSensitive: caseSensitive,
    );
    return _RecordCondition(kind: 'itemMatches', patternSource: source);
  }
  if (condition.containsKey('groupNotEmpty')) {
    final group = _str(condition, 'groupNotEmpty');
    if (!groups.contains(group)) {
      throw PluginFailure('FLOW_INVALID', '$path 引用了未知命名组：$group');
    }
    return _RecordCondition(kind: 'groupNotEmpty', group: group);
  }
  final rawMatch = _requireObject(
    condition['groupMatches'],
    '$path.groupMatches',
  );
  _flowKeys(rawMatch, const {'group', 'pattern'}, '$path.groupMatches');
  final group = _str(rawMatch, 'group');
  if (!groups.contains(group)) {
    throw PluginFailure('FLOW_INVALID', '$path 引用了未知命名组：$group');
  }
  final source = _str(rawMatch, 'pattern').trim();
  _compileFlowRegex(
    source,
    '$path.groupMatches.pattern',
    maxLength: 256,
    multiLine: multiLine,
    caseSensitive: caseSensitive,
  );
  return _RecordCondition(
    kind: 'groupMatches',
    group: group,
    patternSource: source,
  );
}

_MajorFilterSpec? _majorFilterSpec(Object? raw) {
  if (raw == null) return null;
  const path = 'extract_links.majorFilter';
  final object = _requireObject(raw, path);
  _flowKeys(object, const {
    'major',
    'majorSuffix',
    'planKeywords',
    'notMajorTokens',
    'orgSuffixes',
    'stripSuffixes',
    'stripPrefixes',
  }, path);
  final major = _str(object, 'major');
  if (major.length > 64) {
    throw PluginFailure('FLOW_INVALID', '$path.major 过长');
  }
  _validateTemplateString(major, '$path.major');
  String? majorSuffix;
  if (object['majorSuffix'] != null) {
    final value = object['majorSuffix'];
    if (value is! String || value.isEmpty || value.length > 8) {
      throw PluginFailure('FLOW_INVALID', '$path.majorSuffix 无效');
    }
    majorSuffix = value;
  }
  return _MajorFilterSpec(
    major: major,
    majorSuffix: majorSuffix,
    planKeywords: _stringList(
      object['planKeywords'],
      '$path.planKeywords',
      maxItems: 8,
      maxLength: 16,
    ),
    notMajorTokens: _stringList(
      object['notMajorTokens'],
      '$path.notMajorTokens',
      maxItems: 128,
      maxLength: 24,
    ),
    orgSuffixes: _stringList(
      object['orgSuffixes'],
      '$path.orgSuffixes',
      maxItems: 16,
      maxLength: 12,
    ),
    stripSuffixes: _stringList(
      object['stripSuffixes'],
      '$path.stripSuffixes',
      maxItems: 64,
      maxLength: 24,
    ),
    stripPrefixes: _stringList(
      object['stripPrefixes'],
      '$path.stripPrefixes',
      maxItems: 64,
      maxLength: 24,
    ),
  );
}

Map<String, String> _parseHeaders(Object? raw, String path) {
  if (raw == null) return const {};
  if (raw is! Map || raw.length > 32) {
    throw PluginFailure('FLOW_INVALID', '$path 须为不超过 32 项对象');
  }
  final headers = <String, String>{};
  for (final entry in raw.entries) {
    final key = entry.key.toString();
    final value = entry.value;
    if (!RegExp(r"^[A-Za-z0-9!#$%&'*+.^_\x60|~-]{1,64}$").hasMatch(key) ||
        value is! String ||
        value.length > 2048) {
      throw PluginFailure('FLOW_INVALID', '$path 字段无效');
    }
    _validateTemplateString(value, '$path.$key');
    headers[key] = value;
  }
  return Map.unmodifiable(headers);
}

List<String> _selectorList(Object? raw, String path, {int maxItems = 8}) {
  if (raw == null) return const [];
  final items = raw is String
      ? [raw]
      : raw is List
      ? raw
      : throw PluginFailure('FLOW_INVALID', '$path 须为文本或数组');
  if (items.isEmpty || items.length > maxItems) {
    throw PluginFailure('FLOW_INVALID', '$path 须为 1..$maxItems 项');
  }
  final out = <String>[];
  for (final item in items) {
    if (item is! String || item.isEmpty || item.length > 256) {
      throw PluginFailure('FLOW_INVALID', '$path 项无效');
    }
    out.add(item);
  }
  return List.unmodifiable(out);
}

List<String> _attributeList(Object? raw, String path) {
  if (raw == null) return const [];
  final items = raw is String
      ? [raw]
      : raw is List
      ? raw
      : throw PluginFailure('FLOW_INVALID', '$path 须为文本或数组');
  if (items.isEmpty || items.length > 8) {
    throw PluginFailure('FLOW_INVALID', '$path 须为 1..8 项');
  }
  final out = <String>[];
  for (final item in items) {
    if (item is! String ||
        !RegExp(r'^[a-zA-Z_:][a-zA-Z0-9_.:-]{0,63}$').hasMatch(item)) {
      throw PluginFailure('FLOW_INVALID', '$path 项无效');
    }
    out.add(item);
  }
  return List.unmodifiable(out);
}
