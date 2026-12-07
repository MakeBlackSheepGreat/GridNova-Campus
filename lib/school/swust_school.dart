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

  // ── 实用信息 ────────────────────────────────────────────
  //
  // 全部来自学校后勤 / 校医院 / 图书馆 / 网络与信息化处的公开公告
  //（2026-12 核对）。这些是会变的：改了记得同步，别让用户按着
  // 过期的时刻表去等车。

  @override
  List<CampusContact> get contacts => const [
        CampusContact(
          name: '校医院急诊',
          phone: '0816-2419120',
          note: '校本部 24 小时',
          emergency: true,
        ),
        CampusContact(
          name: '西山校区医务室',
          phone: '0816-6332173',
          note: '24 小时应诊',
          emergency: true,
        ),
        CampusContact(
          name: '校园卡服务',
          phone: '0816-6089286',
          note: '运维 6089289',
        ),
        CampusContact(
          name: '网络与信息化处',
          phone: '0816-6089289',
          note: '校园网 / 一卡通系统故障',
        ),
      ];

  @override
  List<ShuttleLine> get shuttles => const [
        ShuttleLine(
          from: '青义校区（油库）',
          to: '西山校区（行政楼）',
          times: ['7:20', '8:00', '9:20', '10:00', '12:00', '13:20', '16:00'],
          note: '法定节假日停运；如遇校内交通管制按保卫处路线运行',
        ),
        ShuttleLine(
          from: '西山校区（子云路）',
          to: '青义校区（油库）',
          times: ['7:20', '8:00', '9:20', '10:00', '12:00', '13:20', '17:50', '20:30'],
          note: '7:20 / 8:00 / 13:20 三班从西山校区西门始发',
        ),
      ];

  @override
  List<CampusFacility> get facilities => const [
        CampusFacility(
          name: '图书馆',
          detail: '7:30 – 22:00',
          note: '每周五 17:30 关闭书库整理；本科生可借 5 册，借期 90 天',
        ),
        CampusFacility(
          name: '学生食堂',
          detail: '7 个',
          note: '西区 清芬苑 / 龙山苑 / 梧桐苑 / 西苑，中区 五洲苑，'
              '东区 科大苑 / 龙溪苑，西山 子云苑',
        ),
        CampusFacility(
          name: '游泳池',
          detail: '工作日 18:00 – 19:30 · 周末 17:00 – 18:30',
          note: '6/1–7/5 西区，7/6–9/30 东区；「西南科大场馆中心」购票',
        ),
        CampusFacility(
          name: '师生综合服务大厅',
          detail: '一窗受理 · 集成服务',
          note: '2025 年 3 月启用，线上 100+ 服务走一站式大厅',
        ),
      ];
}

/// 注册内置学校。启动时调一次。
void registerBuiltinSchools() {
  SchoolRegistry.instance.register(const SwustSchool());
}
