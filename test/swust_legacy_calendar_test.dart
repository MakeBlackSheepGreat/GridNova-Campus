import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/modules/swust_legacy/calendar_fetcher.dart';
import 'package:gridnova_campus/plugins/modules/swust_legacy/campus_time_swust.dart';

void main() {
  test('归档校历与节假日恢复后学期查询和放假区间正确', () {
    expect(swustCalendar, hasLength(greaterThanOrEqualTo(3)));
    final term = builtinTermOf('2026-2027-1');
    expect(term, isNotNull);
    expect((term!.year, term.month, term.day, term.weeks), (2026, 8, 31, 20));
    expect(holidayOf(DateTime(2026, 10, 1))?.name, '国庆节');
    expect(holidayOf(DateTime(2026, 10, 7))?.name, '国庆节');
    expect(holidayOf(DateTime(2026, 10, 8)), isNull);
    expect(swustBands.map((b) => b.label), ['上午', '下午', '晚上']);
    final parsed = CalendarTerm.fromJson(
      CalendarTerm(
        semesterId: '2027-2028-1',
        startDate: DateTime(2027, 8, 30),
        weeks: 20,
      ).toJson(),
    );
    expect(parsed?.semesterId, '2027-2028-1');
    expect(parsed?.startDate, DateTime(2027, 8, 30));
  });
}
