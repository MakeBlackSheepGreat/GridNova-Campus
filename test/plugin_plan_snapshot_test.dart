import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_data_snapshot.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

/// 培养方案页的开关变量是 `planCourseRows`。旧实现只从 `LegacyVaultView`（旧保险库
/// 的 `pdfPlan`）投影，而声明式导入只写 `planCourses`、从不写 `pdfPlan`，于是新装/
/// 重装用户整页空态。本用例锁住「快照优先取当前仓库 planCourses」这条修复。
Future<AppState> _stateWithPlan(List<PlanCourse> planCourses) async {
  final temp = Directory.systemTemp.createTempSync('plan-rows-');
  final state = AppState(vault: Vault(directory: temp, keyStore: InMemoryKeyStore()));
  addTearDown(() async {
    state.dispose();
    await temp.delete(recursive: true);
  });
  await state.init();
  await state.createVault();
  state.repository!.document.planCourses.addAll(planCourses);
  return state;
}

void main() {
  test('当前仓库有培养方案课程时，快照的 planCourseRows 不再为空', () async {
    final state = await _stateWithPlan([
      const PlanCourse(
        courseName: '高等数学',
        courseCode: 'C001',
        credit: 4,
        courseType: '学科基础课',
        semesterName: '第 1 学期',
      ),
      const PlanCourse(
        courseName: '数字信号处理',
        courseCode: 'D001',
        credit: 3,
        courseType: '学位课',
        semesterName: '第 5 学期',
      ),
    ]);
    final snapshot = buildPluginDataSnapshot(state);
    final rows = snapshot['planCourseRows']! as List;
    expect(rows, hasLength(2));
    expect(snapshot['planCourseRowCount'], 2);
    expect((rows.first as Map)['courseName'], '高等数学');
    final degree = snapshot['planDegreeCourses']! as List;
    expect(degree, hasLength(1), reason: '只有性质含「学位」的那门进学位课清单');
    expect((degree.single as Map)['courseName'], '数字信号处理');
  });

  test('仓库为空时回落到旧保险库口径（不报错、返回空行）', () async {
    final state = await _stateWithPlan(const []);
    final snapshot = buildPluginDataSnapshot(state);
    expect(snapshot['planCourseRows'], isEmpty);
    expect(snapshot['planCourseRowCount'], 0);
  });
}
