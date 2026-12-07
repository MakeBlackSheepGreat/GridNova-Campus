/// 设备端模型的真机验证。
///
/// 规则解析用单元测试就能验，但模型必须跑在真机的推理引擎上——
/// 桌面单测加载不了 llama.cpp 的原生库，也没法反映手机上的真实耗时。
///
/// 跑法：
///   flutter test integration_test/llm_inference_test.dart -d <设备序列号>
///
/// 前提：设置 → AI 工具 → 本地模型 已下载完成。
library;

// 测试里就是要打日志，看清模型到底解析成了什么。
// ignore_for_file: avoid_print

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:gridnova_campus/ai/llm_engine.dart';
import 'package:gridnova_campus/ai/local_model.dart';
import 'package:gridnova_campus/ui/ai_command.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('模型文件已就绪', () async {
    final ready = await LocalModelStore.instance.isReady();
    final bytes = await LocalModelStore.instance.downloadedBytes();
    expect(ready, isTrue,
        reason: '模型没下载，先在设置里下载（${bytes ~/ 1024 ~/ 1024} MB）');
  });

  test('加载模型', () async {
    final t0 = DateTime.now();
    await LlmEngine.instance.ensureLoaded();
    final ms = DateTime.now().difference(t0).inMilliseconds;
    print('[llm] 加载耗时 ${ms}ms');
    expect(LlmEngine.instance.isLoaded, isTrue);
  }, timeout: const Timeout(Duration(minutes: 3)));

  group('解析（模型兜底）', () {
    // 规则接不住的说法：没有「几点」、没有「明天」这种显式时间词，
    // 但人能听懂。这才是模型该干的活。
    const cases = <String, String>{
      '下周三之前找个下午把实验报告交了': '规则接不住：相对时间 + 时段 + 动作',
      '这周五没课，中午去二食堂吃个饭': '规则可能接住「周五中午」，但地点抓不准',
      '后天上午跟导师在办公室碰一下': '「碰一下」是口语化的开会',
    };

    for (final entry in cases.entries) {
      test('「${entry.key}」', () async {
        final t0 = DateTime.now();
        final cmd = await LlmEngine.instance.parse(entry.key);
        final ms = DateTime.now().difference(t0).inMilliseconds;

        print('[llm] ${entry.key}');
        print('[llm]   耗时 ${ms}ms');
        print('[llm]   kind=${cmd.kind}');
        print('[llm]   title=${cmd.eventTitle}');
        print('[llm]   at=${cmd.startAt}');
        print('[llm]   loc=${cmd.location}');
        print('[llm]   备注：${entry.value}');

        expect(cmd.kind, AiKind.createEvent,
            reason: '这句应该能解析成日程');
        expect(cmd.eventTitle, isNotEmpty);
        expect(cmd.startAt, isNotNull);
      }, timeout: const Timeout(Duration(minutes: 3)));
    }
  });

  test('规则能接住的句子不会走模型', () async {
    // 已经是 createEvent 且有时间，_parse 里会直接返回规则结果。
    final byRules = AiCommand.parse('明天下午3点开会');
    expect(byRules.kind, AiKind.createEvent);

    final t0 = DateTime.now();
    final viaEngine = await LlmEngine.instance.parse('明天下午3点开会');
    final ms = DateTime.now().difference(t0).inMilliseconds;
    print('[llm] 规则命中句耗时 ${ms}ms（应该 < 50ms，没走推理）');

    expect(viaEngine.eventTitle, byRules.eventTitle);
    expect(viaEngine.startAt, byRules.startAt);
  });

  tearDownAll(() async {
    await LlmEngine.instance.dispose();
  });
}
