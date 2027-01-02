import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_import.dart';

/// 培养方案的学期文本由宿主拼。
///
/// 教务给的是「学年 + 学期」两列：`JYXDXNMC`=2026-2027、`JYXDXQMC`=2，
/// 界面按「2026-2027-2」分组。插件侧没有拼串算子，之前把学期文本直接映射成学年，
/// 真机上「按学期汇总」就只剩「2026-2027」这种没有学期号的组。
void main() {
  test('学年 + 学期两列拼成 2026-2027-2', () {
    final bundle = DeclarativeImportMapper.fromOutputs(
      {
        'planCourses': [
          {
            'courseName': '高等数学 A',
            'courseCode': 'MA1001',
            'actualYear': '2025-2026',
            'actualTerm': '2',
            'suggestedYear': '2026-2027',
            'suggestedTerm': '1',
          },
        ],
      },
      sourceId: 'plugin.swust.jwglxt',
    );
    final course = bundle.planCourses.single;
    expect(course.semesterName, '2025-2026-2', reason: '实际修读学期要带学期号');
    expect(course.suggestedSemester, '2026-2027-1', reason: '建议学期也要带学期号');
  });

  test('显式给的学期文本优先，不被学年/学期覆盖', () {
    final bundle = DeclarativeImportMapper.fromOutputs(
      {
        'planCourses': [
          {
            'courseName': '大学物理 B',
            'semesterName': '2026-2027-1',
            'actualYear': '2025-2026',
            'actualTerm': '2',
          },
        ],
      },
      sourceId: 'plugin.swust.jwglxt',
    );
    expect(bundle.planCourses.single.semesterName, '2026-2027-1');
  });
}
