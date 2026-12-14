/// AI 解析引擎。
///
/// ## 两种实现
///
///   * **规则解析**——正则 + 关键词，覆盖「明天下午三点开会」这类
///     固定句式，零延迟零内存；
///   * **本地模型**——把 GGUF 跑在设备上，能扛住更自由的表达，
///     但要先下载 241~656 MB。
///
/// 上层（AI 面板、长按语音）不该关心用的是哪一种，所以抽这层接口。
///
/// ## 为什么模型是可选下载而不是内置
///
/// 最小的 FunctionGemma 241 MB，最大的 MiniCPM5-1B 656 MB。塞进 APK
/// 会让安装包从 20.7 MB 涨到 260~680 MB，而大部分用户根本不用 AI 输入。
/// 所以做成按需下载，源全部是国内公共社区（魔搭 ModelScope）。
library;

import '../ai/llm_engine.dart';
import '../ai/local_model.dart';
import 'ai_command.dart';

/// 引擎类型。
enum AiEngineKind {
  /// 规则解析（默认，零依赖）。
  rules('规则解析', '本地正则匹配，零延迟'),

  /// 设备端模型（需要下载）。
  local('本地模型', '设备端推理，能理解更自由的说法');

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

/// 引擎注册表。
class AiEngines {
  AiEngines._();

  static const rules = RulesEngine();

  /// 有状态（要缓存模型可用性），所以是单例不是 const。
  static final local = LocalLlmEngine();

  /// 按名字取引擎，认不出来就给规则引擎。
  static AiEngine byName(String? name) {
    if (LlmEngine.supported && name == AiEngineKind.local.name) return local;
    return rules;
  }

  /// 实际要用的引擎：选中的那个不可用就回落到规则解析。
  static AiEngine resolve(String? name) {
    final picked = byName(name);
    return picked.isReady ? picked : rules;
  }
}
