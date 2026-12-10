/// AI 解析引擎。
///
/// ## 现在只剩一种
///
/// 之前这里有三级：规则解析 / 本地模型（GGUF + llama.cpp）/ Needle
/// （自带引擎）。全部去掉了，原因：
///
///   * **准确率天花板**：BFCL v3 榜单上，1B 以下的模型工具调用准确率
///     最高 50%（Qwen3-0.6B 46.4、LFM2.5-350M 44.1、Gemma 3 1B 16.6）。
///     而日程解析是「时间 + 地点 + 动作」的槽位填充，规则能穷举。
///   * **体积代价**：FunctionGemma 241 MB、Qwen 468 MB、Needle 13 MB
///     内置。塞进 APK 让安装包从 72 MB 涨到 300 MB+。
///   * **输出不稳定**：FunctionGemma 会漏槽位（`{"title":"吃饭"}`），
///     Needle 中文不拆槽位（整句塞进 title）。最后还是靠规则兜底。
///
/// 规则实测覆盖 70%（20 句真实口语，误判 0），剩下 30% 是「十分钟后」
/// 「待会儿」这类模糊表达——这类表达即便给 1B 模型，也未必比
/// 规则 + 追问更好。
///
/// 想要更强能力的用户，自己去国内社区下载模型走外挂路线。
library;

import 'ai_command.dart';

/// 引擎类型。
enum AiEngineKind {
  /// 规则解析（唯一内置）。
  rules('规则解析', '本地正则匹配，零延迟');

  const AiEngineKind(this.label, this.description);
  final String label;
  final String description;
}

/// 一个解析引擎。
abstract class AiEngine {
  AiEngineKind get kind;

  /// 是否可以立刻使用。false 时 UI 应该禁用这个选项。
  bool get isReady;

  /// 不可用的原因（[isReady] 为 true 时为空）。
  String get unavailableReason;

  /// 解析一句话。
  Future<AiCommand> parse(String text);
}

/// 规则引擎：包一层 [AiCommand.parse]。
class RulesEngine implements AiEngine {
  const RulesEngine();

  @override
  AiEngineKind get kind => AiEngineKind.rules;

  @override
  bool get isReady => true;

  @override
  String get unavailableReason => '';

  @override
  Future<AiCommand> parse(String text) async => AiCommand.parse(text);
}

/// 引擎注册表。
class AiEngines {
  AiEngines._();

  static const rules = RulesEngine();

  /// 按名字取引擎。只有一个，认不出来也给规则。
  static AiEngine byName(String? name) => rules;

  /// 实际要用的引擎。
  static AiEngine resolve(String? name) => rules;
}
