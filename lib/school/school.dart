/// 学校档案：把「某个学校特有」的东西集中到一处。
///
/// ## 为什么需要这一层
///
/// 项目原来把学校相关的数据散在三个地方：
///
///   * `core/campus_time.dart`——作息时间、校历、法定节假日、时段划分
///   * `fetch/jwglxt.dart` / `aexp.dart`——教务系统的地址和解析规则
///   * `ui/credit_model.dart`——通识选修 5 学分这类学分规则
///
/// 其中 `fetch/` 那边已经有 [AcademicAdapter] 这套抽象了（一个学校可以有
/// 多个教务系统），但「作息/校历/学分规则」这些**与教务系统无关、只与学校
/// 有关**的东西还是硬编码的。
///
/// 想换一所学校，得同时改这三处，而且没有清单能告诉你「到底要改哪些」。
///
/// ## 这一层解决什么
///
/// [SchoolProfile] 就是这个清单：一个学校需要提供哪些东西，接口里全写着。
/// 接入新学校的流程变成：
///
///   1. 新建 `lib/school/<学校 id>_profile.dart`
///   2. 实现 [SchoolProfile]，把该校的作息、校历、学分规则填进去
///   3. 为该学校的教务系统写 [AcademicAdapter]（如果已有适配的教务系统就复用）
///   4. 在 [SchoolRegistry] 里注册
///
/// 上层的 `AppState`、课表网格、学分页只认 [SchoolProfile]，不认具体学校。
library;

import '../core/campus_time.dart';
import '../data/models.dart';
import '../fetch/adapter.dart';

/// 一所学校的全部特有信息。
abstract class SchoolProfile {
  const SchoolProfile();

  /// 稳定 id，如 `swust`。存进数据文件，不能随便改。
  String get id;

  /// 全名，如「西南科技大学」。
  String get name;

  /// 简称，如「西科」。用于标题、空状态文案。
  String get shortName;

  /// 一句话定位，如「西南科技大学本地校园管理中心」。
  String get tagline;

  // ── 认证 ────────────────────────────────────────────────

  /// 统一身份认证的基地址。
  Uri get casBaseUrl;

  /// 校外访问提示（如「先连校园网或开 aTrust」）。null 表示不需要。
  String? get vpnHint;

  // ── 教务系统 ────────────────────────────────────────────

  /// 本校有哪些教务系统，按推荐顺序排列。
  List<SourceKind> get sourceKinds;

  // ── 作息与校历 ──────────────────────────────────────────

  /// 默认作息（第 1 节课几点开始）。
  Schedule get defaultSchedule;

  /// 已知学期的开学日与周数，key 形如 `2026-2027-1`。
  Map<String, TermDate> get calendar;

  /// 法定节假日。
  List<SwustHoliday> get holidays;

  /// 时段划分（上午/下午/晚上）。
  List<PeriodBand> get bands;

  // ── 学分规则 ────────────────────────────────────────────

  /// 培养方案之外、学校额外要求的学分项。
  ///
  /// 教务系统只返回本专业的计划课程，像「通识选修 5 学分」这种校级要求
  /// 不在里面，只能由学校档案提供。
  List<GeneralRequirement> get generalRequirements;

  // ── 常用入口 ────────────────────────────────────────────

  /// 综合页的常用链接。为空表示不显示。
  List<CampusLink> get campusLinks;

  // ── 实用信息 ────────────────────────────────────────────

  /// 常用电话（校医院、一卡通、保卫处…）。为空表示不显示。
  List<CampusContact> get contacts => const [];

  /// 校区班车时刻。为空表示不显示。
  List<ShuttleLine> get shuttles => const [];

  /// 生活服务（图书馆、食堂、场馆…）。为空表示不显示。
  List<CampusFacility> get facilities => const [];
}

/// 一个常用联系电话。
///
/// 放在学校档案里而不是 UI 里：这些号码是学校特有的，换学校要整套换掉。
class CampusContact {
  const CampusContact({
    required this.name,
    required this.phone,
    this.note = '',
    this.emergency = false,
  });

  /// 名称，如「校医院急诊」。
  final String name;

  /// 号码。保留原始格式（可能有短号，如 2419120）。
  final String phone;

  /// 补充说明，如「24 小时」。
  final String note;

  /// 是否是急诊类。UI 上用醒目的颜色标出来。
  final bool emergency;
}

/// 一条班车线路。
class ShuttleLine {
  const ShuttleLine({
    required this.from,
    required this.to,
    required this.times,
    this.note = '',
  });

  /// 起点，如「青义校区（油库）」。
  final String from;

  /// 终点，如「西山校区（行政楼）」。
  final String to;

  /// 发车时刻，形如 `['7:20', '8:00']`。保持原始写法不排序，
  /// 因为学校公告里就是按时间顺序列的。
  final List<String> times;

  /// 备注，如「法定节假日停运」。
  final String note;
}

/// 一个生活服务场所/信息（图书馆、食堂、场馆…）。
class CampusFacility {
  const CampusFacility({
    required this.name,
    required this.detail,
    this.note = '',
  });

  final String name;

  /// 主要内容，如「7:30 – 22:00」。
  final String detail;

  /// 补充说明。
  final String note;
}

/// 一个学期的开学日与周数。
typedef TermDate = ({int year, int month, int day, int weeks});

/// 一个通识/校级学分要求项。
///
/// **这是全项目唯一的一份定义。**
///
/// `ui/credit_model.dart` 里曾经有一份同名但字段不同的（required/earned），
/// 两份互不兼容，结果学分页一个都没用上，界面上从来没有展示过
/// 这 5 学分。现在合并到这里：[credit] 是要求值，
/// 实际修到多少由 [earned] 从成绩数据里现算，不再硬编码 0。
class GeneralRequirement {
  const GeneralRequirement({
    required this.name,
    required this.credit,
    this.note = '',
    this.matchers = const [],
  });

  /// 要求项名称，用于界面展示。
  final String name;

  /// 要求达到的学分数。
  final double credit;

  /// 补充说明，例如「艺术鉴赏、音乐、美术类」。
  final String note;

  /// 哪些课程算作这一项。
  ///
  /// 教务系统没有「通识选修属于哪一类」这个字段——只给了课程名、
  /// 课程性质和课程类别。所以只能在课程名/类别里找关键词。
  /// 匹配不到就退回 [credit] = 0，界面显示「未认定」，
  /// 不会凭空算出一个假的已修学分。
  final List<String> matchers;

  /// [courseName] / [category] 是否命中本要求项。
  bool matches(String courseName, String? category) {
    if (matchers.isEmpty) return false;
    final haystack = '$courseName ${category ?? ''}';
    for (final m in matchers) {
      if (m.isNotEmpty && haystack.contains(m)) return true;
    }
    return false;
  }
}

/// 综合页的一个常用入口。
class CampusLink {
  const CampusLink({
    required this.title,
    required this.subtitle,
    required this.url,
    this.needsCampusNetwork = false,
  });

  final String title;
  final String subtitle;
  final String url;

  /// 是否必须先连校园网 / VPN。
  final bool needsCampusNetwork;
}

/// 学校注册表。
///
/// 目前只登记了西南科技大学。接入第二所学校时，在 [registerBuiltin] 里
/// 多一行即可，[SchoolRegistry.active] 会按数据文件里记录的 id 选。
class SchoolRegistry {
  SchoolRegistry._();

  static final SchoolRegistry instance = SchoolRegistry._();

  final Map<String, SchoolProfile> _schools = {};

  void register(SchoolProfile school) => _schools[school.id] = school;

  SchoolProfile? byId(String? id) {
    if (id == null) return null;
    return _schools[id];
  }

  List<SchoolProfile> get all => _schools.values.toList();

  /// 数据文件没记录学校时用的默认值。
  SchoolProfile get fallback {
    if (_schools.isEmpty) {
      throw StateError('没有注册任何学校档案，检查 SchoolRegistry.registerBuiltin');
    }
    return _schools.values.first;
  }

  /// 按 id 取学校，取不到就用默认。
  SchoolProfile resolve(String? id) => byId(id) ?? fallback;
}
