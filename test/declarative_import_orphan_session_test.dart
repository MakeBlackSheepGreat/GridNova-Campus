import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_import.dart';

/// 孤儿时段不应变成「未命名课程」。
///
/// 真机现象（2027-01-02）：新教务课表里实验课行的 `kcmc`（课程名）为空，
/// 会话只带课程号；而课程行按「学期 + 课程名」派生 id，于是会话引用的课程号
/// 不在课程列表里、又没有名字可对齐，宿主把这类时段留在库里 → 界面多出
/// 「上课安排 · 未命名课程」。这里钉住：这类时段必须被跳过并计数。
void main() {
  test('引用了不存在课程且无课程名的时段被跳过并计数', () {
    final bundle = DeclarativeImportMapper.fromOutputs(
      {
        'courses': [
          {'semesterId': '2026-2027-1', 'name': '高等数学' },
        ],
        'sessions': [
          // 正常时段：引用本次派生课程
          {
            'courseName': '高等数学',
            'semesterId': '2026-2027-1',
            'weekday': 1,
            'startSlot': 1,
            'endSlot': 2,
          },
          // 孤儿：课程号指向不存在的课程，且没有课程名可对齐
          {
            'courseId': 'KCH0001',
            'semesterId': '2026-2027-1',
            'weekday': 3,
            'startSlot': 9,
            'endSlot': 12,
          },
        ],
      },
      sourceId: 'plugin.swust.jwglxt',
    );
    expect(bundle.sessions, hasLength(1));
    expect(bundle.sessions.single.courseId, bundle.courses.single.id);
    expect(
      bundle.warnings.any((n) => n.contains('找不到对应课程')),
      isTrue,
      reason: '跳过要能在同步摘要里看到，实际 warnings=${bundle.warnings}',
    );
  });
}
