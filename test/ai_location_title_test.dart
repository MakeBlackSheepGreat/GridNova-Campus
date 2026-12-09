import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/ui/ai_command.dart';

void main() {
  group('地点提取与标题提取', () {
    test('各种口语中的地点准确抽取', () {
      final cases = {
        '明天下午三点在东八开会': ('东八', '开会'),
        '明天下午三点去二食堂吃饭': ('二食堂', '吃饭'),
        '明早八点图书馆占座': ('图书馆', '占座'),
        '晚上七点半去操场跑步': ('操场', '跑步'),
        '周五下午@东八 集合': ('东八', '集合'),
        '后天上午去第三实验楼做实验': ('第三实验楼', '做实验'),
        '明天下午去抽个签 15:00': (null, '抽个签'),
        '下周一上午十点去行政楼办事': ('行政楼', '办事'),
        '后天下午在东9-302交作业': ('东9-302', '交作业'),
      };

      for (final entry in cases.entries) {
        final cmd = AiCommand.parse(entry.key);
        expect(
          cmd.location,
          entry.value.$1,
          reason: '${entry.key} 的地点应为 ${entry.value.$1}',
        );
        expect(
          cmd.eventTitle,
          entry.value.$2,
          reason: '${entry.key} 的标题应为 ${entry.value.$2}',
        );
      }
    });
  });
}
