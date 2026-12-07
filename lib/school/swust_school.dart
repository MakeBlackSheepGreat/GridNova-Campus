/// 西南科技大学的学校档案。
///
/// 把原来散在三处的学校特有数据集中到这里：
///
///   * `core/campus_time.dart`——作息、校历、节假日、时段
///   * `ui/credit_model.dart`——通识选修 5 学分
///   * `ui/campus_hub_page.dart`——常用入口链接
///
/// 这些数据本身没变，只是换了归属。接第二所学校时照着这个文件写一份即可。
library;

import '../../core/campus_time.dart';
import '../../data/models.dart';
import 'school.dart';

/// 西南科技大学。
class SwustSchool extends SchoolProfile {
  const SwustSchool() : super();

  @override
  String get id => 'swust';

  @override
  String get name => '西南科技大学';

  @override
  String get shortName => '西科';

  @override
  String get tagline => '西南科技大学本地校园管理中心';

  // ── 认证 ────────────────────────────────────────────────

  @override
  Uri get casBaseUrl => Uri.parse('https://cas.swust.edu.cn');

  @override
  String? get vpnHint => '以下入口需先连接校园网或 aTrust';

  // ── 教务系统 ────────────────────────────────────────────

  @override
  List<SourceKind> get sourceKinds => const [
        SourceKind.jwglxt, // 正方新教务，数据最全
        SourceKind.aexp, // 矩阵老教务，作为备选
      ];

  // ── 作息与校历 ──────────────────────────────────────────

  @override
  Schedule get defaultSchedule => Schedule.swust;

  @override
  Map<String, TermDate> get calendar => swustCalendar.map(
        (k, v) => MapEntry(
          k,
          (year: v.year, month: v.month, day: v.day, weeks: v.weeks),
        ),
      );

  @override
  List<SwustHoliday> get holidays => swustHolidays;

  @override
  List<PeriodBand> get bands => swustBands;

  // ── 学分规则 ────────────────────────────────────────────

  @override
  List<GeneralRequirement> get generalRequirements => const [
        GeneralRequirement(
          name: '国家安全教育',
          credit: 1,
          note: '必修通识，课程名含「国家安全」',
          matchers: ['国家安全'],
        ),
        GeneralRequirement(
          name: '美育通识课',
          credit: 2,
          note: '艺术鉴赏、音乐、美术类',
          matchers: ['美育', '艺术', '音乐', '美术', '鉴赏', '书画', '舞蹈', '戏剧'],
        ),
        GeneralRequirement(
          name: '其他任选通识课',
          credit: 2,
          note: '其余通识类任选课（通识选修合计 5 学分，修满即满足）',
          // 前两项之外的都归这里；合计口径见 GeneralRequirementStatus。
          matchers: ['通识'],
        ),
      ];

  // ── 常用入口 ────────────────────────────────────────────

  @override
  List<CampusLink> get campusLinks => const [
        CampusLink(
          title: '校历',
          subtitle: '每学期的开学日与教学周安排',
          url: 'https://www.swust.edu.cn/11130/list.htm',
        ),
        CampusLink(
          title: '校园地图',
          subtitle: '查看校区分布与楼栋位置',
          url: 'https://gis.swust.edu.cn/',
        ),
        CampusLink(
          title: '新教务系统',
          subtitle: '正方 jwglxt · 课表 / 成绩 / 考试',
          url: 'https://jwxt.swust.edu.cn/',
          needsCampusNetwork: true,
        ),
        CampusLink(
          title: '老教务系统',
          subtitle: '矩阵教务 · 成绩与学籍',
          url: 'https://matrix.swust.edu.cn/',
          needsCampusNetwork: true,
        ),
        CampusLink(
          title: '图书馆',
          subtitle: '借阅查询 · 电子资源',
          url: 'https://lib.swust.edu.cn/',
          needsCampusNetwork: true,
        ),
      ];
}

/// 注册内置学校。启动时调一次。
void registerBuiltinSchools() {
  SchoolRegistry.instance.register(const SwustSchool());
}
