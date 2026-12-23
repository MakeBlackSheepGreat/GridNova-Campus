/// 西南科技大学公开校园服务信息（从归档学校档案恢复，2026-12 核对）。
/// 这些信息可能随学校通知变化；仅作导航参考。
library;

class SwustCampusLink {
  const SwustCampusLink({
    required this.title,
    required this.subtitle,
    required this.url,
    this.needsCampusNetwork = false,
  });
  final String title;
  final String subtitle;
  final String url;
  final bool needsCampusNetwork;
}

class SwustContact {
  const SwustContact({
    required this.name,
    required this.phone,
    this.note = '',
    this.emergency = false,
  });
  final String name;
  final String phone;
  final String note;
  final bool emergency;
}

class SwustShuttleLine {
  const SwustShuttleLine({
    required this.from,
    required this.to,
    required this.times,
    this.note = '',
  });
  final String from;
  final String to;
  final List<String> times;
  final String note;
}

class SwustFacility {
  const SwustFacility({
    required this.name,
    required this.detail,
    this.note = '',
  });
  final String name;
  final String detail;
  final String note;
}

const List<SwustCampusLink> swustCampusLinks = [
  SwustCampusLink(
    title: '校历',
    subtitle: '每学期的开学日与教学周安排',
    url: 'https://www.swust.edu.cn/11130/list.htm',
  ),
  SwustCampusLink(
    title: '新教务系统',
    subtitle: '正方 jwglxt · 课表 / 成绩 / 考试',
    url: 'https://jwxt.swust.edu.cn/',
    needsCampusNetwork: true,
  ),
  SwustCampusLink(
    title: '老教务系统',
    subtitle: '矩阵教务 · 成绩与学籍',
    url: 'https://matrix.swust.edu.cn/',
    needsCampusNetwork: true,
  ),
  SwustCampusLink(
    title: '图书馆',
    subtitle: '借阅查询 · 电子资源',
    url: 'https://lib.swust.edu.cn/',
    needsCampusNetwork: true,
  ),
];

const List<SwustContact> swustContacts = [
  SwustContact(
    name: '校医院急诊',
    phone: '0816-2419120',
    note: '校本部 24 小时',
    emergency: true,
  ),
  SwustContact(
    name: '西山校区医务室',
    phone: '0816-6332173',
    note: '24 小时应诊',
    emergency: true,
  ),
  SwustContact(name: '校园卡服务', phone: '0816-6089286', note: '运维 6089289'),
  SwustContact(name: '网络与信息化处', phone: '0816-6089289', note: '校园网 / 一卡通系统故障'),
];

const List<SwustShuttleLine> swustShuttles = [
  SwustShuttleLine(
    from: '青义校区（油库）',
    to: '西山校区（行政楼）',
    times: ['7:20', '8:00', '9:20', '10:00', '12:00', '13:20', '16:00'],
    note: '法定节假日停运；如遇校内交通管制按保卫处路线运行',
  ),
  SwustShuttleLine(
    from: '西山校区（子云路）',
    to: '青义校区（油库）',
    times: [
      '7:20',
      '8:00',
      '9:20',
      '10:00',
      '12:00',
      '13:20',
      '17:50',
      '20:30',
    ],
    note: '7:20 / 8:00 / 13:20 三班从西山校区西门始发',
  ),
];

const List<SwustFacility> swustFacilities = [
  SwustFacility(
    name: '图书馆',
    detail: '7:30 – 22:00',
    note: '每周五 17:30 关闭书库整理；本科生可借 5 册，借期 90 天',
  ),
  SwustFacility(
    name: '学生食堂',
    detail: '7 个',
    note: '西区 清芬苑 / 龙山苑 / 梧桐苑 / 西苑，中区 五洲苑，东区 科大苑 / 龙溪苑，西山 子云苑',
  ),
  SwustFacility(
    name: '游泳池',
    detail: '工作日 18:00 – 19:30 · 周末 17:00 – 18:30',
    note: '6/1–7/5 西区，7/6–9/30 东区；「西南科大场馆中心」购票',
  ),
  SwustFacility(
    name: '师生综合服务大厅',
    detail: '一窗受理 · 集成服务',
    note: '2025 年 3 月启用，线上 100+ 服务走一站式大厅',
  ),
];
