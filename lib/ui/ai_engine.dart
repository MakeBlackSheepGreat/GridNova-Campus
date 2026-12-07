/// AI 解析引擎。
///
/// ## 为什么要有这一层
///
/// 「听懂一句话」这件事有两种实现路径：
///
///   * **规则解析**——正则 + 关键词，覆盖「明天下午三点开会」这类
///     固定句式，零延迟零内存；
///   * **模型推理**——把模型跑在设备上，能扛住更自由的表达，
///     但要有推理引擎和模型文件。
///
/// 上层（AI 面板、长按语音）不该关心用的是哪一种，所以抽这层接口。
/// 换引擎只改 [AiEngines.active]，UI 一行不动。
///
/// ## Needle
///
/// [cactus-compute/needle](https://github.com/cactus-compute/needle) 是
/// 一个 26M（Needle 1）/ 45M（Needle 2）的工具调用模型，输出就是
/// 「调哪个函数、参数是什么」的 JSON，正好对上我们这个场景。
///
/// 但接它需要原生推理引擎（Cactus 的 libcactus.so / xcframework），
/// 四端各一套，Windows 和 Linux 目前没有官方支持。所以这一版：
///
///   * 接口留好，[NeedleEngine] 存在但 [NeedleEngine.isReady] 恒为 false；
///   * 设置页能选，选不到引擎时自动回落到规则解析并提示；
///   * 真要接的时候，只需实现 [NeedleEngine.parse]。
library;

import 'ai_command.dart';

/// 引擎类型。
enum AiEngineKind {
  /// 规则解析（默认，零依赖）。
  rules('规则解析', '本地正则匹配，零延迟'),

  /// Needle 模型（实验性，需要额外下载）。
  needle('Needle 模型', '设备端推理，能理解更自由的说法');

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

/// Needle 引擎占位。
///
/// 真正接上需要：
///   1. 把 `needle2.cact`（13.7 MB）下载到应用目录；
///   2. 通过 Cactus 的 `libcactus.so` / `xcframework` 加载并推理；
///   3. 把模型的 JSON 输出映射成 [AiCommand]。
///
/// 第 2 步是四套原生桥，Windows/Linux 官方还没支持，所以这一版先不接。
/// 保留这个类是为了让设置页的选项有真实落点，而不是摆个假开关。
class NeedleEngine implements AiEngine {
  const NeedleEngine();

  @override
  AiEngineKind get kind => AiEngineKind.needle;

  @override
  bool get isReady => false;

  @override
  String get unavailableReason =>
      '这个平台还没有 Needle 推理引擎，暂时用规则解析';

  @override
  Future<AiCommand> parse(String text) async =>
      throw UnsupportedError('Needle 引擎尚未接入');
}

/// 引擎注册表。
class AiEngines {
  AiEngines._();

  static const rules = RulesEngine();
  static const needle = NeedleEngine();

  /// 按名字取引擎，认不出来就给规则引擎。
  static AiEngine byName(String? name) {
    if (name == AiEngineKind.needle.name) return needle;
    return rules;
  }

  /// 实际要用的引擎：选中的那个不可用就回落到规则解析。
  static AiEngine resolve(String? name) {
    final picked = byName(name);
    return picked.isReady ? picked : rules;
  }
}
