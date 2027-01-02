import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/fetch/adapter.dart';

/// 培养方案换来源时不能两套并存。
///
/// 真机现象（2027-01-02）：教务同步给出必修 139.5 + 限选 54 + 其他 43（=236.5），
/// 与原先从 PDF 导入的一套（177.5/59）同时留在库里，
/// 学分页因此显示「需修 430 / 必修 317」。这里钉住：同课程号/同名的旧来源行必须让位。
void main() {
  VaultDocument docWithOldPlan() => VaultDocument(
    planCourses: [
      PlanCourse(
        courseName: '高等数学 A',
        courseCode: 'MA1001',
        credit: 5,
        sourceId: 'plan-pdf',
      ),
      PlanCourse(
        courseName: '大学物理 B',
        courseCode: 'PH1001',
        credit: 4,
        sourceId: 'plan-pdf',
      ),
      PlanCourse(
        courseName: '只有旧方案才有的课',
        courseCode: 'OLD999',
        credit: 2,
        sourceId: 'plan-pdf',
      ),
    ],
  );

  test('新来源的同课程号行替换旧来源，避免学分翻倍', () {
    final doc = docWithOldPlan();
    final repo = Repository(doc);
    repo.merge(
      FetchBundle(
        planCourses: [
          PlanCourse(
            courseName: '高等数学 A',
            courseCode: 'MA1001',
            credit: 5,
            sourceId: 'cn.swust.campus-v2',
          ),
          PlanCourse(
            courseName: '大学物理 B',
            courseCode: 'PH1001',
            credit: 4,
            sourceId: 'cn.swust.campus-v2',
          ),
        ],
      ),
      sourceId: 'cn.swust.campus-v2',
    );

    final codes = doc.planCourses.map((c) => c.courseCode).toList()..sort();
    expect(
      codes,
      ['MA1001', 'OLD999', 'PH1001'],
      reason: '同课程号只留新来源一条；旧方案独有的课程不能被误删',
    );
    final total = doc.planCourses.fold<double>(0, (s, c) => s + (c.credit ?? 0));
    expect(total, 11, reason: '5 + 4 + 2，不能因为两套并存变成 20');
  });

  test('没有课程号时按课程名去重', () {
    final doc = VaultDocument(
      planCourses: [
        PlanCourse(courseName: '形势与政策', credit: 2, sourceId: 'plan-pdf'),
      ],
    );
    final repo = Repository(doc);
    repo.merge(
      FetchBundle(
        planCourses: [
          PlanCourse(
            courseName: '形势与政策',
            credit: 2,
            sourceId: 'cn.swust.campus-v2',
          ),
        ],
      ),
      sourceId: 'cn.swust.campus-v2',
    );
    expect(doc.planCourses, hasLength(1));
    expect(doc.planCourses.single.sourceId, 'cn.swust.campus-v2');
  });
}
