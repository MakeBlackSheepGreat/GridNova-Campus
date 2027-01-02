import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/credit_metrics.dart';

/// 汇总层跨来源去重：库里可能同时存在两套培养方案（旧 PDF 导入 + 新教务同步，
/// 或两个插件各写一份），学分汇总必须按课程号只算一次。
///
/// 真机现象（2027-01-02）：两套并存时「需修学分」显示 430、必修 317；
/// 实际教务数据是 236.5（必修 83 门 177.5 / 选修 33 门 59）。
/// 存储层仍按来源各自保留快照（多插件契约），去重只发生在汇总。
void main() {
  Map<String, Object?> course({
    required String code,
    required String name,
    required num credit,
    String type = '必修',
    String status = '1',
  }) => {
    'courseCode': code,
    'courseName': name,
    'credit': credit,
    'courseType': type,
    'status': status,
    'inPlan': true,
  };

  test('同课程号在两套方案里各出现一次时只算一次', () {
    final summary = computeCreditSummary([
      course(code: 'MA1001', name: '高等数学 A', credit: 5),
      course(code: 'PH1001', name: '大学物理 B', credit: 4),
      // 另一套方案里的同样两门课
      course(code: 'MA1001', name: '高等数学 A', credit: 5),
      course(code: 'PH1001', name: '大学物理 B', credit: 4),
    ]);
    expect(summary['requiredTotal'], 9, reason: '5 + 4，不能因为两套方案变成 18');
    expect(summary['mandatoryTotal'], 9);
    expect(summary['courseCount'], 2);
  });

  test('没有课程号时按课程名去重', () {
    final summary = computeCreditSummary([
      course(code: '', name: '形势与政策', credit: 2),
      course(code: '', name: '形势与政策', credit: 2),
      course(code: '', name: '大学体育', credit: 1, type: '限选'),
    ]);
    expect(summary['requiredTotal'], 3, reason: '2 + 1');
    expect(summary['electiveTotal'], 1);
  });

  test('不同课程号即使同名也分别计入（同名不同课）', () {
    final summary = computeCreditSummary([
      course(code: 'A1', name: '程序设计基础', credit: 3),
      course(code: 'A2', name: '程序设计基础', credit: 3),
    ]);
    expect(summary['requiredTotal'], 6);
    expect(summary['courseCount'], 2);
  });
}
