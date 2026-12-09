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
/// ## 为什么不是 Needle
///
/// [cactus-compute/needle](https://github.com/cactus-compute/needle) 的思路
/// 完全对——14MB、专做工具调用和结构化抽取。但它只有 Cactus 自家的原生
/// 推理引擎，Windows/Linux 没有官方支持，而这个应用要跑五端。
///
/// 现在用的是 **Qwen2.5-0.5B-Instruct（GGUF）** + llamadart：
///
///   * GGUF 走 llama.cpp，五端都支持；
///   * 纯 Dart 调用，不用自己写四套原生桥；
///   * 468MB，按需下载，不进安装包。
///
/// 见 lib/ai/local_model.dart 与 lib/ai/llm_engine.dart。
library;

import '../ai/llm_engine.dart';
import '../ai/local_model.dart';
import '../ai/needle_engine.dart';
import 'ai_command.dart';

/// 引擎类型。
enum AiEngineKind {
  /// 规则解析（默认，零依赖）。
  rules('规则解析', '本地正则匹配，零延迟'),

  /// 设备端模型（需要额外下载）。
  local('本地模型', '设备端推理，能理解更自由的说法'),

  /// Needle 2：自带引擎的小模型，模型烤在二进制里。
  ///
  /// 和上面那个的区别：不用下载、不用 llama.cpp、只有 Android 能用。
  /// 输出受 grammar 约束，天然是合法 JSON。
  needle('Needle', '45M 参数，自带引擎，仅 Android');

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

/// 设备端模型引擎。
///
/// 真正的推理在 [LlmEngine] 里；这里只负责把「引擎是否可用」
/// 翻译成设置页要的状态。
///
/// 注意 [isReady] 是异步的（要检查磁盘上的模型文件），而界面用的是
/// 同步 getter——所以状态由 [refresh] 预先查好放进来，界面读缓存。
class LocalLlmEngine implements AiEngine {
  LocalLlmEngine();

  bool _ready = false;
  String _reason = '模型还没下载';

  @override
  AiEngineKind get kind => AiEngineKind.local;

  @override
  bool get isReady => _ready;

  @override
  String get unavailableReason => _ready ? '' : _reason;

  /// 重新检查并返回是否可用。
  ///
  /// [spec] 为空时用引擎当前加载的模型。
  Future<bool> refreshAndCheck([LocalModelSpec? spec]) async {
    await refresh(spec);
    return _ready;
  }

  /// 重新检查模型文件。设置页打开、切换模型时调一次。
  Future<void> refresh([LocalModelSpec? spec]) async {
    try {
      if (spec != null) await LlmEngine.instance.selectModel(spec);
      final ok = await LlmEngine.instance.isAvailable();
      _ready = ok;
      _reason = ok ? '' : '模型还没下载，去「本地模型」里下载后可用';
    } catch (e) {
      _ready = false;
      _reason = '检查模型失败：$e';
    }
  }

  @override
  Future<AiCommand> parse(String text) async {
    if (!_ready) await refresh();
    if (!_ready) return AiCommand.parse(text);
    return LlmEngine.instance.parse(text);
  }
}

/// Needle 2 引擎。
///
/// 模型烤在 libneedle_jni.so 里（13.9 MB），不需要下载；输出受 grammar
/// 约束，所以不会像 0.5B 那样吐出「好的，请问谁想查询哪一天呢？」。
///
/// 代价：只有 arm64 的静态库，**只有 Android 能用**。其他平台这个选项
/// 会置灰。
class NeedleAiEngine implements AiEngine {
  NeedleAiEngine();

  bool _ready = false;
  bool _checked = false;
  String _reason = '';

  @override
  AiEngineKind get kind => AiEngineKind.needle;

  @override
  bool get isReady => _ready;

  @override
  String get unavailableReason => _ready ? '' : _reason;

  /// 检查平台支持与模型加载。设置页打开时调一次。
  Future<bool> refreshAndCheck() async {
    if (!NeedleEngine.instance.isSupported) {
      _checked = true;
      _ready = false;
      _reason = '仅支持 Android arm64';
      return false;
    }
    final ok = await NeedleEngine.instance.ensureLoaded();
    _checked = true;
    _ready = ok;
    _reason = ok ? '' : 'Needle 引擎加载失败';
    return ok;
  }

  @override
  Future<AiCommand> parse(String text) async {
    if (!_checked) await refreshAndCheck();
    if (!_ready) return AiCommand.parse(text);
    return LlmEngine.instance.parseWithNeedle(text);
  }
}

/// 引擎注册表。
class AiEngines {
  AiEngines._();

  static const rules = RulesEngine();

  /// 有状态（要缓存模型可用性），所以是单例不是 const。
  static final local = LocalLlmEngine();

  /// 按名字取引擎，认不出来就给规则引擎。
  ///
  /// 旧版本存的 `needle` 也映射到本地模型——那次改名只是换了实现，
  /// 语义没变，没必要让用户的设置被重置。
  /// Needle 引擎（自带模型，仅 Android）。
  static final needle = NeedleAiEngine();

  static AiEngine byName(String? name) {
    if (name == AiEngineKind.local.name) return local;
    if (name == AiEngineKind.needle.name) return needle;
    return rules;
  }

  /// 实际要用的引擎：选中的那个不可用就回落到规则解析。
  static AiEngine resolve(String? name) {
    final picked = byName(name);
    return picked.isReady ? picked : rules;
  }
}
