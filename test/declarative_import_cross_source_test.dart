import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_import.dart';

Map<String, Object?> _coursesOnly() => {
  'courses': [
    {'semesterId': '2026-2027-1', 'name': '模拟电子技术', 'code': 'ME101' },
  ],
};

void main() {
  test('同一门课由不同数据源各写一次时派生同一个课程 id（sourceId 不进 id）', () {
    final jwxt = DeclarativeImportMapper.fromOutputs(
      _coursesOnly(),
      sourceId: 'plugin.swust.jwxt',
    );
    final aexp = DeclarativeImportMapper.fromOutputs(
      {
        'courses': [
          {'semesterId': '2026-2027-1', 'name': '模拟电子技术' },
        ],
      },
      sourceId: 'plugin.swust.aexp',
    );
    expect(jwxt.courses.single.id, aexp.courses.single.id);
    expect(jwxt.courses.single.id, startsWith('plugin-course-'));
    expect(jwxt.courses.single.provenance?.sourceId, 'plugin.swust.jwxt');
    expect(aexp.courses.single.provenance?.sourceId, 'plugin.swust.aexp');
  });

  test('时段自带的外部 courseId 按同学期同名课程对齐到派生 id', () {
    final bundle = DeclarativeImportMapper.fromOutputs(
      {
        'courses': [
          {'semesterId': '2026-2027-1', 'name': '模拟电子技术' },
        ],
        'sessions': [
          {
            'courseId': '2026-2027-1|模拟电子技术',
            'courseName': '模拟电子技术',
            'semesterId': '2026-2027-1',
            'weekday': 3,
            'startSlot': 3,
            'endSlot': 4,
          },
        ],
      },
      sourceId: 'plugin.swust.aexp',
    );
    expect(bundle.courses, hasLength(1));
    expect(bundle.sessions.single.courseId, bundle.courses.single.id);
    expect(
      bundle.warnings.any((n) => n.contains('对齐')),
      isTrue,
      reason: '对齐结果要能在同步摘要里看到',
    );
  });

  test('单条时段时间无效时跳过并计入提示，其余时段照常写入', () {
    final bundle = DeclarativeImportMapper.fromOutputs(
      {
        'courses': [
          {'semesterId': '2026-2027-1', 'name': '模拟电子技术' },
        ],
        'sessions': [
          {
            'courseId': '2026-2027-1|模拟电子技术',
            'courseName': '模拟电子技术',
            'semesterId': '2026-2027-1',
            'weekday': 0,
            'startSlot': 0,
            'endSlot': 0,
          },
          {
            'courseId': '2026-2027-1|模拟电子技术',
            'courseName': '模拟电子技术',
            'semesterId': '2026-2027-1',
            'weekday': 4,
            'startSlot': 5,
            'endSlot': 6,
          },
        ],
      },
      sourceId: 'plugin.swust.aexp',
    );
    expect(bundle.sessions, hasLength(1));
    expect(bundle.sessions.single.weekday, 4);
    expect(bundle.warnings.any((n) => n.contains('时间信息无效')), isTrue);
  });
}
