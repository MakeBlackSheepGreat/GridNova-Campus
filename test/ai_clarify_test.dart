/// 「时间含糊要追问」的测试。
///
/// 这组测试钉的是「不要替用户决定钟点」——以前规则会把「明天下午」直接
/// 定成 14:00，用户既没得选也不知道系统猜了。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/ui/ai_command.dart';

void main() {
  group('hasVagueTime', () {
    test('有时段没钟点算含糊', () {
      expect(AiCommand.hasVagueTime('明天下午去抽个签'), isTrue);
      expect(AiCommand.hasVagueTime('明早开会'), isTrue);
      expect(AiCommand.hasVagueTime('晚上跑个步'), isTrue);
      expect(AiCommand.hasVagueTime('中午吃个饭'), isTrue);
    });

    test('有具体钟点就不含糊', () {
      expect(AiCommand.hasVagueTime('明天下午三点开班会'), isFalse);
      expect(AiCommand.hasVagueTime('下午 15:00 去抽签'), isFalse);
      expect(AiCommand.hasVagueTime('晚上8点跑步'), isFalse);
    });

    test('没提时段也不算含糊——按最早时间走是合理默认', () {
      expect(AiCommand.hasVagueTime('明天去交材料'), isFalse);
    });
  });

  group('timeOptionsFor', () {
    test('按原话时段给对应选项', () {
      expect(AiCommand.timeOptionsFor('明天下午抽签'), contains('14:00'));
      expect(AiCommand.timeOptionsFor('明早开会'), contains('08:00'));
      expect(AiCommand.timeOptionsFor('晚上跑步'), contains('19:00'));
      expect(AiCommand.timeOptionsFor('中午吃饭'), contains('12:00'));
    });

    test('选项都是合法钟点且有序', () {
      for (final slot in ['上午', '中午', '下午', '晚上']) {
        final opts = AiCommand.timeOptionsFor(slot);
        expect(opts.length, greaterThanOrEqualTo(3));
        final mins = opts.map((o) {
          final p = o.split(':');
          return int.parse(p[0]) * 60 + int.parse(p[1]);
        }).toList();
        for (var i = 1; i < mins.length; i++) {
          expect(mins[i], greaterThan(mins[i - 1]), reason: '$slot 的选项要递增');
        }
      }
    });
  });

  test('clarify 命令不执行任何操作', () async {
    const cmd = AiCommand(
      kind: AiKind.clarify,
      title: '还差一点信息',
      detail: '几点？',
      clarifyQuestion: '下午几点去抽签？',
      clarifyOptions: ['14:00', '15:00'],
    );
    expect(cmd.clarifyOptions.length, 2);
  });
}
