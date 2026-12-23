/// 西南科技大学校历、放假、作息默认数据与讲次分组。
///
/// 2026-12-22 从主应用 `lib/core/campus_time.dart` 迁出，归集到统一插件仓库。
/// 主应用不再内置本表中的学校数据；后续接入校本插件后由插件按授权提供。
library;

/// 讲次分组（用于课表网格的上午/下午/晚上分带）。
class PeriodBand {
  const PeriodBand({
    required this.label,
    required this.startSlot,
    required this.endSlot,
  });

  final String label;
  final int startSlot;
  final int endSlot;
}

const List<PeriodBand> swustBands = [
  PeriodBand(label: '上午', startSlot: 1, endSlot: 4),
  PeriodBand(label: '下午', startSlot: 5, endSlot: 8),
  PeriodBand(label: '晚上', startSlot: 9, endSlot: 12),
];

/// 西南科技大学校历（各学期第 1 周周一与总周数）。
///
/// 数据来源：学校官网「校历」栏目
///   https://www.swust.edu.cn/11130/list.htm
/// 页面里嵌的是 PDF（pdfjs 渲染），文字用 CID 编码，运行时解析成本高，
/// 所以把已核实的学期写成常量。更新时打开上面的链接，
/// 看 PDF 里「周次 1」那一行的周一日期，替换/新增到这里。
///
/// key 形如 `2026-2027-1`（学年-学期序号）。
/// 内置校历查表：按学期 id 取官方开学日与周数。
///
/// 抓取层（jwglxt / aexp）不应该直接引用 [swustCalendar]——
/// 那样换学校还得改抓取器。统一走这个函数，将来换成
/// 学校档案驱动的查表只需改这一处。
({int year, int month, int day, int weeks})? builtinTermOf(String semesterId) =>
    swustCalendar[semesterId];

const Map<String, ({int year, int month, int day, int weeks})> swustCalendar = {
  // 2026-2027 学年第一学期：2026 年 8 月 31 日（周一）开学，共 20 周
  '2026-2027-1': (year: 2026, month: 8, day: 31, weeks: 20),
  // 2026-2027 学年第二学期：2027 年 2 月 22 日（周一）正式上课，共 20 周
  // 来源：2027年春季、秋季学期校历 PDF，2 月第 1 周 22 日「正式上课」
  '2026-2027-2': (year: 2027, month: 2, day: 22, weeks: 20),
  // 2027-2028 学年第一学期：2027 年 8 月 30 日（周一）正式上课，共 20 周
  // 来源：同上 PDF，8 月第 1 周 30 日「正式上课」
  '2027-2028-1': (year: 2027, month: 8, day: 30, weeks: 20),
};

/// 一个法定节假日（放假区间）。
class SwustHoliday {
  const SwustHoliday({
    required this.name,
    required this.start,
    required this.end,
  });

  final String name;

  /// 放假第一天（含）。
  final DateTime start;

  /// 放假最后一天（含）。
  final DateTime end;
}

/// 校历里的法定节假日。
///
/// 来源：教务处《2027年春季、秋季学期校历》PDF。
///
/// ## 只记放假，不记补班
///
/// PDF 里有「X月X日班」的标注，那是**教职工补班**。学校学生不调休——
/// 补班日学生照常放假，所以这里不收录。
final List<SwustHoliday> swustHolidays = [
  // ── 2026 秋 ──
  SwustHoliday(
    name: '中秋节',
    start: DateTime(2026, 9, 15),
    end: DateTime(2026, 9, 15),
  ),
  SwustHoliday(
    name: '国庆节',
    start: DateTime(2026, 10, 1),
    end: DateTime(2026, 10, 7),
  ),
  SwustHoliday(
    name: '元旦',
    start: DateTime(2027, 1, 1),
    end: DateTime(2027, 1, 1),
  ),
  // ── 2027 春 ──
  SwustHoliday(
    name: '清明节',
    start: DateTime(2027, 4, 3),
    end: DateTime(2027, 4, 5),
  ),
  SwustHoliday(
    name: '劳动节',
    start: DateTime(2027, 5, 1),
    end: DateTime(2027, 5, 5),
  ),
  SwustHoliday(
    name: '端午节',
    start: DateTime(2027, 6, 9),
    end: DateTime(2027, 6, 9),
  ),
  // ── 2027 秋 ──
  SwustHoliday(
    name: '中秋节',
    start: DateTime(2027, 9, 15),
    end: DateTime(2027, 9, 15),
  ),
  SwustHoliday(
    name: '国庆节',
    start: DateTime(2027, 10, 1),
    end: DateTime(2027, 10, 7),
  ),
  SwustHoliday(
    name: '元旦',
    start: DateTime(2028, 1, 1),
    end: DateTime(2028, 1, 1),
  ),
];

/// 某天是不是法定节假日。是则返回该假期，否则 null。
SwustHoliday? holidayOf(DateTime day) {
  final d = DateTime(day.year, day.month, day.day);
  for (final h in swustHolidays) {
    if (!d.isBefore(h.start) && !d.isAfter(h.end)) return h;
  }
  return null;
}
