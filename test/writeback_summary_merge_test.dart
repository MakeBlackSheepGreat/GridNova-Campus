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

  test('真机持久化样本：5 段已写回 + 1 段校历说明', () {
    const raw =
        '已写回：课程 +11，时段 +52，成绩 +0，考试 +0，更新 24；'
        '已写回：课程 +0，时段 +0，成绩 +0，考试 +8，更新 0；'
        '已写回：课程 +0，时段 +0，成绩 +0，考试 +0，更新 0；'
        '已写回：课程 +0，时段 +0，成绩 +0，考试 +0，更新 0；'
        '已写回：课程 +0，时段 +0，成绩 +0，考试 +0，更新 34；'
        '校历接口未返回学期，未写入任何数据，原学期保留。';
    final merged = mergeWritebackSummaries(const [raw]);
    expect('已写回'.allMatches(merged).length, 1);
    expect(merged, contains('课程 +11'));
    expect(merged, contains('考试 +8'));
    expect(merged, contains('更新 58'));
    expect(merged, contains('校历接口未返回学期'));
    expect(merged.contains('；，'), isFalse);
  });

  test('非写回文案原样保留且去重', () {
    final merged = mergeWritebackSummaries(const [
      '培养方案课程 12',
      '培养方案课程 12',
      '学籍信息已更新',
    ]);
    expect(merged, '培养方案课程 12；学籍信息已更新');
  });

  test('单条摘要原样返回，空列表返回空串', () {
    const only = '已写回：课程 +1，时段 +2，成绩 +3，考试 +4，更新 5';
    expect(mergeWritebackSummaries(const [only]), only);
    expect(mergeWritebackSummaries(const []), '');
  });
}
