/// AI 指令解析的实测。
///
/// 用户提的原始需求：「明天早上11点去东八抽签」这种很随机的日程，
/// 能不能抽出时间、地点、事件？
///
/// 这条不是编的——它是这一类输入的代表：
///   * 相对日期 + 中文时段（明天早上）
///   * 阿拉伯数字钟点（11点）
///   * 「去 + 地点」结构（去东八）
///   * 动词短语做事件名（抽签）
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/ui/ai_command.dart';

void main() {
  // 固定「现在」为 2026-12-08 周二 00:40，避免测试跟真实时钟漂移。
  final now = DateTime(2026, 12, 8, 0, 40);

  AiCommand parse(String s) => AiCommand.parse(s, now: now);

  group('用户原句：明天早上11点去东八抽签', () {
    test('能识别为新建日程', () {
      final c = parse('明天早上11点去东八抽签');
      expect(c.kind, AiKind.createEvent);
    });

    test('时间 = 明天 11:00', () {
      final c = parse('明天早上11点去东八抽签');
      expect(c.startAt, DateTime(2026, 12, 9, 11, 0));
    });

    test('地点 = 东八', () {
      final c = parse('明天早上11点去东八抽签');
      expect(c.location, '东八');
    });

    test('事件 = 抽签（地点不该混进标题）', () {
      final c = parse('明天早上11点去东八抽签');
      expect(c.eventTitle, '抽签');
    });
  });

  group('地点的各种说法', () {
    test('去X', () {
      expect(parse('明天下午3点去图书馆还书').location, '图书馆');
    });

    test('在X', () {
      expect(parse('明天下午3点在体育馆打球').location, '体育馆');
    });

    test('@X', () {
      expect(parse('明天下午3点 @东八 抽签').location, '东八');
    });

    test('没有地点时为 null', () {
      expect(parse('明天下午3点开班会').location, isNull);
    });
  });

  group('时间解析不回归', () {
    test('下午3点 = 15:00', () {
      expect(parse('明天下午3点开班会').startAt, DateTime(2026, 12, 9, 15));
    });

    test('晚上8点半', () {
      expect(parse('明天晚上8点半看电影').startAt, DateTime(2026, 12, 9, 20, 30));
    });

    test('只有日期默认 9 点', () {
      expect(parse('后天交作业').startAt, DateTime(2026, 12, 10, 9));
    });
  });
}
