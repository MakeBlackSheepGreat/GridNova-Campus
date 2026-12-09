/// 设备端模型解析：把一句话变成 [AiCommand]。
///
/// ## 和规则解析的分工
///
/// 规则解析覆盖「明天下午三点开会」这类常见说法，零延迟。
/// 模型负责规则接不住的部分：「下下周三之前找个下午把材料交了」
/// 这种带推理、带相对时间的表达。
///
/// 顺序是**规则优先、模型兜底**：规则能解析出时间就不叫模型，
/// 省一次几百毫秒的推理。规则失败才走模型。
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:llamadart/llamadart.dart';

import '../ui/ai_command.dart';
import 'local_model.dart';
import 'needle_engine.dart';

/// 用设备端模型解析自然语言。
class LlmEngine {
  LlmEngine._();

  static final LlmEngine instance = LlmEngine._();

  LlamaEngine? _engine;
  Future<void>? _loading;
  bool _broken = false;

  /// 当前加载的是哪个模型。切换模型时用它判断要不要重载。
  String? _loadedModelId;

  /// 当前选中的模型。
  ///
  /// 存在这里而不是每次读设置，是为了让 _load 和 dispose 知道
  /// 该开哪个文件、该关哪个引擎。
  LocalModelSpec _spec = kDefaultLocalModel;

  LocalModelSpec get spec => _spec;

  /// 模型文件就绪且引擎可以加载。
  Future<bool> isAvailable() async {
    if (_broken) return false;
    return LocalModelStore.instance.isReady(_spec);
  }

  /// 已经加载在内存里（推理不用再等）。
  bool get isLoaded => _engine != null;

  /// 尝试加载，失败返回 false 而不是抛。
  ///
  /// 解析路径上不该因为模型加载失败就整个崩掉——
  /// 退回规则仍然能给用户一个可用的结果。
  Future<bool> _tryLoad() async {
    try {
      await ensureLoaded();
      return _engine != null;
    } catch (e) {
      debugPrint('[llm] 加载失败，退回规则：$e');
      return false;
    }
  }

  /// 加载模型。重复调用会复用同一次加载。
  Future<void> ensureLoaded() {
    final loaded = _engine;
    if (loaded != null) return Future.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final f = await LocalModelStore.instance.file(_spec);
      if (!await f.exists()) {
        throw StateError('模型文件不存在：${_spec.fileName}');
      }
      final engine = LlamaEngine(LlamaBackend());
      await engine.setModel(LlamaModel(ModelSource.path(f.path)));
      _engine = engine;
      _loadedModelId = _spec.id;
    } catch (e) {
      // 加载失败就把自己标成坏掉，避免每次输入都卡在重试上。
      _broken = true;
      _loading = null;
      rethrow;
    }
  }

  /// 释放内存。模型占 500MB 左右，切到后台或用户关掉开关时该放掉。
  Future<void> dispose() async {
    final e = _engine;
    _engine = null;
    _loading = null;
    _loadedModelId = null;
    _broken = false;
    await e?.dispose();
  }

  /// 切换模型。已加载的是同一个就直接返回，否则卸载重载。
  Future<void> selectModel(LocalModelSpec spec) async {
    if (_loadedModelId == spec.id && _engine != null) {
      _spec = spec;
      return;
    }
    if (_spec.id != spec.id) {
      // 换模型必须先把旧的放掉：两个 GGUF 同时驻留会吃掉 700MB+。
      await dispose();
    }
    _spec = spec;
  }

  /// 解析一句话。
  ///
  /// 走「让模型直接吐 JSON」这条路，不走 tool calling。
  ///
  /// 原本用的是 [ToolDefinition] + `toolChoice: required`，理论上更优雅——
  /// 模型给的参数天然是结构化的。但真机实测（Qwen2.5 0.5B）：每次推理都跑
  /// 了 5~12 秒，然后抛异常退回规则，一次都没成功过。
  ///
  /// 0.5B 这个量级对 JSON 工具调用的格式支持很勉强。改成明确要求输出 JSON
  /// 文本、自己再解析——虽然多了「抠 JSON」这一步，但它真的能出结果。
  Future<AiCommand> parse(String text, {DateTime? now}) async {
    final base = now ?? DateTime.now();
    final byRules = AiCommand.parse(text, now: base);

    // 模型优先，规则兜底——不是反过来。
    //
    // 之前写的是「规则先跑，能解析就不烧推理」，实测这条策略是错的：
    //
    //   「下周三之前找个下午把实验报告交了」
    //     → 规则给出 title=「之前找个把实验报告交了」，时间 09:00
    //
    // 规则对这句话不是「失败」，而是「自信地给出错误答案」。
    // 只要它返回 createEvent，模型就永远轮不上，用户看到的仍然是
    // 那堆被挖掉时间词之后的残渣。
    //
    // 所以：选了「本地模型」就该由模型主导，规则只在模型挂了时兜底。
    final engineLoaded = await _tryLoad();
    if (!engineLoaded) return byRules;

    final engine = _engine;
    if (engine == null) return byRules;

    final dateNow = base;

    final session = ChatSession(engine, systemPrompt: _systemPrompt(dateNow));

    Map<String, dynamic>? parsed;
    try {
      // 把用户的话和格式要求一起发。FunctionGemma 这类工具调用模型
      // 对 system prompt 的遵循不如对话模型，把约束贴着输入再提一次
      // 命中率高很多。
      final reply = await session.send('$text\n\n只输出 JSON，不要说话。');
      // 原文留在 logcat 里，解析不对时能直接看出模型给了什么。
      debugPrint('[llm] 原文：${reply.text.replaceAll('\n', ' ')}');
      parsed = _extractJson(reply.text);
    } catch (e) {
      // 模型出错不该让整个 AI 面板崩掉，退回规则结果。
      debugPrint('[llm] 推理失败，退回规则：$e');
      return byRules;
    }

    if (parsed == null) {
      debugPrint('[llm] 没从回复里找到 JSON，退回规则');
      return byRules;
    }
    return _toCommand(parsed, dateNow, source: text) ?? byRules;
  }

  /// 从模型回复里取出第一个 JSON 对象。
  ///
  /// 0.5B 模型经常在 JSON 前后加「好的，解析结果如下：」或者裹一层
  /// ```json 围栏，所以不能直接 jsonDecode 整段。
  ///
  /// 按括号配对找，而不是用正则——标题里可能出现 `{`，正则容易切歪。
  /// 从模型回复里取出第一个 JSON 对象。
  ///
  /// FunctionGemma 这类工具调用模型有时会把 JSON 包在特殊 token 里，
  /// 或者前面加一句「好的」，所以先把所有非 JSON 的噪音剥掉。
  static Map<String, dynamic>? _extractJson(String raw) {
    final start = raw.indexOf('{');
    if (start < 0) return null;

    var depth = 0;
    var inString = false;
    var escaped = false;

    for (var i = start; i < raw.length; i++) {
      final ch = raw[i];
      if (escaped) {
        escaped = false;
        continue;
      }
      if (ch == r'\') {
        escaped = true;
        continue;
      }
      if (ch == '"') {
        inString = !inString;
        continue;
      }
      if (inString) continue;
      if (ch == '{') depth++;
      if (ch == '}') {
        depth--;
        if (depth == 0) {
          final slice = raw.substring(start, i + 1);
          try {
            final decoded = jsonDecode(slice);
            if (decoded is Map<String, dynamic>) return decoded;
          } catch (_) {
            return null;
          }
          return null;
        }
      }
    }
    return null;
  }

  // ── 提示词与结构 ──────────────────────────────────────────

  static String _systemPrompt(DateTime now) {
    const names = ['一', '二', '三', '四', '五', '六', '日'];
    final today =
        '${now.year}-${_two(now.month)}-${_two(now.day)}（周${names[now.weekday - 1]}）';
    return '''
你是一个 JSON 输出函数，不是聊天助手。禁止说任何话，只输出 JSON。

把用户的话转成日程。你的输出必须能被 JSON.parse() 直接解析，
第一个字符必须是 {，最后一个字符必须是 }。

今天是 $today，现在 ${_two(now.hour)}:${_two(now.minute)}。

输出格式（不要加任何解释、不要用代码围栏、不要说「好的」「请问」）：
{"title":"做什么","startTime":"HH:mm","endTime":"HH:mm","location":"地点","remindBeforeMinutes":15}

如果时间含糊到没法填出可信的钟点，就输出：
{"ask":"要问用户的一句话","options":["选项1","选项2","选项3"]}

规则：
1. title 只写做什么，不要把时间和地点混进去，也不要改写成别的动作。
   例：「这周五中午去二食堂吃个饭」→ title「吃饭」，location「二食堂」。
   例：「跟导师在办公室碰一下」→ title「碰一下」，location「办公室」。
2. 用户说「下午」「晚上」「上午」但**没说具体几**，不要自己编一个钟点，
   走 ask 让用户选。只有整句话里根本没有时间信息时，才默认 09:00。
   例：「明天下午去抽个签」→ {"ask":"下午几点去抽签？","options":["14:00","15:00","16:00"]}
   例：「明早开会」→ {"ask":"几点开会？","options":["08:00","09:00","10:00"]}
3. 没说结束就是开始后 1 小时。
4. 没说地点就填空字符串；没说提醒就填 15。
5. 不是在描述日程就输出 {"title":""}。

注意：不要输出日期。日期由程序按原话另外计算。
必须用简体中文。用户说「吃饭」就写「吃饭」，不要写成「吃飯」。

反面例子（绝对不要这样）：
  ✗ 好的，请问您想查询哪一天？
  ✗ 以下是我的解析结果：{"title":"吃饭"}
  ✗ ```json
      {"title":"吃饭"}
    ```

正确例子（只输出这一行）：
  {"title":"吃饭","startTime":"12:00","endTime":"13:00","location":"二食堂","remindBeforeMinutes":15}
''';
  }

  static String _two(int v) => v.toString().padLeft(2, '0');

  /// 把模型给的 JSON 转成 [AiCommand]。
  ///
  /// 任何一项解析不出来就返回 null，让调用方退回规则结果——
  /// 宁可给出「没听懂」，也不要给一个时间错乱的日程。
  static AiCommand? _toCommand(
    Map<String, dynamic> p,
    DateTime now, {
    String source = '',
  }) {
    // 模型认为时间不够明确，反过来问用户。
    //
    // 这一步要放在最前面：只要给了 ask，就别再去凑 title / startAt 了，
    // 否则会拼出一个「有标题、时间错、还不告诉用户」的结果。
    final ask = (p['ask'] as String? ?? '').trim();
    if (ask.isNotEmpty) {
      final opts = [
        for (final o in (p['options'] as List? ?? const []))
          if (o is String && o.trim().isNotEmpty) o.trim(),
      ];
      return AiCommand(
        kind: AiKind.clarify,
        title: '还差一点信息',
        detail: ask,
        clarifyQuestion: ask,
        clarifyOptions: opts.isEmpty ? AiCommand.timeOptionsFor(source) : opts,
      );
    }

    if (p['isEvent'] == false) return null;

    final title = (p['title'] as String? ?? '').trim();
    if (title.isEmpty) return null;

    // 日期从**用户原话**算，完全不经过模型。
    //
    // 试过让模型输出 dateExpr 再由代码换算，实测 0.5B 连「提取原话里的
    // 日期说法」都做不好：
    //
    //   「下周三之前…」 → 「明天」
    //   「这周五没课…」 → 「今天」
    //   「后天上午…」   → 「明天」
    //
    // 相对日期的算术是小模型的硬伤，而规则解析这段是确定性的、已经
    // 被单元测试钉死。所以分工改成：日期归规则，钟点/标题/地点归模型。
    // 日期和钟点都由规则从原话算，模型只负责「读懂在说什么」。
    //
    // 试过让模型输出 dateExpr 再由代码换算，实测 0.5B 连「提取原话里的
    // 日期说法」都做不好：「下周三」说成「明天」、「这周五」说成「今天」、
    // 「后天」说成「明天」。钟点同样：说「下午3点」它给 13:00——把
    // 「下午」当成了固定偏移，无视了「3点」。
    //
    // 相对日期和时刻的算术是小模型的硬伤，而规则那段是确定性的、
    // 已经被单元测试钉死。所以分工是：
    //   规则 → 日期、钟点
    //   模型 → 标题、地点（这两件规则做不好，正是上模型的理由）
    final ruleWhen = AiCommand.resolveWhen(source, now: now);
    final startAt = ruleWhen ?? DateTime(now.year, now.month, now.day, 9);

    // 结束时间也用规则：模型给的常常是「09:00–09:00」这种无效区间。
    var endAt = startAt.add(const Duration(hours: 1));
    final modelEnd = _parseTime(p['endTime'] as String?);
    if (modelEnd != null &&
        modelEnd.hour * 60 + modelEnd.minute >
            startAt.hour * 60 + startAt.minute) {
      endAt = DateTime(
        startAt.year,
        startAt.month,
        startAt.day,
        modelEnd.hour,
        modelEnd.minute,
      );
    }

    // 地点：模型没给就用规则兜底。
    //
    // FunctionGemma 270M 经常只吐 {"title":"吃饭"}，把地点整段漏掉——
    // 它比 Qwen 更小，指令遵循更不稳定。但规则的地点抽取是确定性的、
    // 已经被单元测试钉死，所以模型漏了就用规则补。
    var loc = (p['location'] as String? ?? '').trim();
    if (loc.isEmpty) {
      loc = AiCommand.locationOf(source) ?? '';
    }
    final remind = (p['remindBeforeMinutes'] as num?)?.toInt();

    return AiCommand(
      kind: AiKind.createEvent,
      title: '新建日程',
      detail:
          '${startAt.month}/${startAt.day} '
          '${_two(startAt.hour)}:${_two(startAt.minute)}'
          ' – ${_two(endAt.hour)}:${_two(endAt.minute)}'
          '${loc.isEmpty ? '' : ' @$loc'}\n$title',
      eventTitle: title,
      location: loc.isEmpty ? null : loc,
      remindBeforeMinutes: remind,
      startAt: startAt,
      endAt: endAt,
    );
  }

  /// 用 Needle 解析一句话。
  ///
  /// 和 [parse] 走完全不同的路径：
  ///
  ///   * Needle 自带引擎，不需要 llama.cpp；
  ///   * 输出受 grammar 约束，保证是合法 JSON，不会吐「好的，请问…」；
  ///   * 模型很小（45M），日期算术同样不可靠，所以日期/钟点仍然交给规则。
  ///
  /// 失败时退回规则结果。
  Future<AiCommand> parseWithNeedle(String text, {DateTime? now}) async {
    final base = now ?? DateTime.now();
    final byRules = AiCommand.parse(text, now: base);

    final ok = await NeedleEngine.instance.init(
      systemPrompt: _needleSystemPrompt(base),
      toolsJson: NeedleEngine.toolsJson,
    );
    if (!ok) return byRules;

    final parsed = await NeedleEngine.instance.complete(text);
    if (parsed == null) return byRules;

    // Needle 返回的是 {"type":"call","function_calls":[{...}]} 这种
    // 结构，也可能直接是 arguments。两种都认。
    Map<String, dynamic>? args;
    final calls = parsed['function_calls'];
    if (calls is List && calls.isNotEmpty) {
      final first = calls.first;
      if (first is Map<String, dynamic>) {
        final a = first['arguments'];
        if (a is Map<String, dynamic>) args = a;
      }
    }
    args ??= parsed;

    final title = (args['title'] as String? ?? '').trim();
    if (title.isEmpty) return byRules;

    // 日期和钟点仍然由规则算——45M 模型做不了日期算术。
    final startAt =
        AiCommand.resolveWhen(text, now: base) ??
        DateTime(base.year, base.month, base.day, 9);

    var endAt = startAt.add(const Duration(hours: 1));
    final modelEnd = _parseTime(args['endTime'] as String?);
    if (modelEnd != null &&
        modelEnd.hour * 60 + modelEnd.minute >
            startAt.hour * 60 + startAt.minute) {
      endAt = DateTime(
        startAt.year,
        startAt.month,
        startAt.day,
        modelEnd.hour,
        modelEnd.minute,
      );
    }

    // 地点：模型没给就用规则兜底，同 [parse]。
    var loc = (args['location'] as String? ?? '').trim();
    if (loc.isEmpty) loc = AiCommand.locationOf(text) ?? '';

    return AiCommand(
      kind: AiKind.createEvent,
      title: '新建日程',
      detail:
          '${_fmtDate(startAt)} ${_two(startAt.hour)}:${_two(startAt.minute)}'
          ' – ${_two(endAt.hour)}:${_two(endAt.minute)}'
          '${loc.isEmpty ? '' : ' @$loc'}\n$title',
      eventTitle: title,
      location: loc.isEmpty ? null : loc,
      remindBeforeMinutes: 15,
      startAt: startAt,
      endAt: endAt,
    );
  }

  /// Needle 的 system prompt。
  ///
  /// 比给 0.5B 的短得多——Needle 靠 grammar 约束输出，不需要长篇
  /// 解释格式；写得越啰嗦反而越容易干扰它的工具选择。
  static String _needleSystemPrompt(DateTime now) {
    const names = ['一', '二', '三', '四', '五', '六', '日'];
    final today =
        '${now.year}-${_two(now.month)}-${_two(now.day)}（周${names[now.weekday - 1]}）';
    return '你是日程助手。今天是 $today，现在 ${_two(now.hour)}:${_two(now.minute)}。'
        '用户描述一件事时，调用 create_event 工具。'
        'title 只写做什么，不要含时间和地点，用简体中文。'
        'startTime 用 24 小时制 HH:mm。';
  }

  static String _fmtDate(DateTime d) {
    const names = ['一', '二', '三', '四', '五', '六', '日'];
    return '${d.month}/${d.day} 周${names[d.weekday - 1]}';
  }

  static DateTime? _parseTime(String? s) {
    if (s == null) return null;
    final m = RegExp(r'(\d{1,2})[:：](\d{2})').firstMatch(s);
    if (m == null) return null;
    final h = int.tryParse(m.group(1)!);
    final mi = int.tryParse(m.group(2)!);
    if (h == null || mi == null || h < 0 || h > 23 || mi < 0 || mi > 59) {
      return null;
    }
    return DateTime(0, 1, 1, h, mi);
  }
}
