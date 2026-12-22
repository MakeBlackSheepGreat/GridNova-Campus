import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/plugins/modules/swust_legacy/swust_records_page.dart';

ExamRecord _e(String name, DateTime? date, String? start) => ExamRecord(
  id: name,
  semesterId: '2026-2027-1',
  courseName: name,
  examDate: date,
  startTime: start,
);

void main() {
  test('本地考试安排按日期与开始时间排序，未定日期排最后', () {
    final list = sortExamsForDisplay([
      _e('未定', null, null),
      _e('下午', DateTime(2026, 12, 25), '14:00'),
      _e('上午', DateTime(2026, 12, 25), '09:00'),
      _e('更早', DateTime(2026, 12, 24), '10:00'),
    ]);
    expect(list.map((e) => e.courseName), ['更早', '上午', '下午', '未定']);
  });
}
