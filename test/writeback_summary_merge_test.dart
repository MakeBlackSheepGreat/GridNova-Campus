import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';

void main() {
  test('多个数据集写回摘要合并为一句，数值相加', () {
    final merged = mergeWritebackSummaries(const [
      '已写回：课程 +11，时段 +52，成绩 +0，考试 +0，更新 24',
      '已写回：课程 +0，时段 +0，成绩 +0，考试 +0，更新 0',
    ]);
    expect(merged, '已写回：课程 +11，时段 +52，成绩 +0，考试 +0，更新 24');
    expect('已写回'.allMatches(merged).length, 1);
  });

  test('非标准句式退回原样拼接，不吞自定义文案', () {
    final merged = mergeWritebackSummaries(const [
      '已写回：课程 +1，时段 +2，成绩 +3，考试 +4，更新 5',
      '培养方案课程 12',
    ]);
    expect(merged, contains('培养方案课程 12'));
    expect(merged, contains('；'));
  });

  test('单条摘要原样返回', () {
    const only = '已写回：课程 +1，时段 +2，成绩 +3，考试 +4，更新 5';
    expect(mergeWritebackSummaries(const [only]), only);
    expect(mergeWritebackSummaries(const []), '');
  });
}
