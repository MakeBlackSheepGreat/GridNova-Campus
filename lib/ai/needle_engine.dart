/// Needle 2 的 Dart 侧封装。
///
/// ## 它和另外两个模型不一样
///
/// FunctionGemma 和 Qwen 走 GGUF + llama.cpp，五端通吃，模型要下载。
/// Needle 走的是**自带引擎 + 静态库**：
///
///   * 模型烤在二进制里（13.1 MB 的 .cact），不需要下载；
///   * 只有 arm64 的 .a，所以**只有 Android 能用**；
///   * 输出受 grammar 约束，天然是合法 JSON，不会像 0.5B 那样吐出
///     「好的，请问谁想查询哪一天呢？」。
///
/// 调用链：Dart → MethodChannel → NeedleChannel.kt → needle_jni.so
/// → libneedle.a。多一层转发是因为静态库没有可 dlopen 的路径。
library;

import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class NeedleEngine {
  NeedleEngine._();

  static final NeedleEngine instance = NeedleEngine._();

  static const _channel = MethodChannel('cn.gridnova.campus/needle');

  bool _loaded = false;
  bool _broken = false;

  /// 当前平台能不能用。
  ///
  /// 只有 Android arm64 有对应的静态库。其他平台直接返回 false，
  /// 让 UI 把这一项置灰，而不是让用户点了之后才报错。
  bool get isSupported {
    if (kIsWeb) return false;
    if (!Platform.isAndroid) return false;
    // 32 位安卓没有 .a，只能跑 arm64。
    return true;
  }

  /// 已经加载进内存。
  bool get isLoaded => _loaded;

  /// 加载模型。失败返回 false，不抛。
  Future<bool> ensureLoaded() async {
    if (_loaded) return true;
    if (_broken || !isSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('load') ?? false;
      _loaded = ok;
      if (!ok) _broken = true;
      return ok;
    } catch (e) {
      debugPrint('[needle] 加载失败：$e');
      _broken = true;
      return false;
    }
  }

  /// 初始化会话：给出 system prompt 和工具 schema。
  ///
  /// Needle 靠**读工具描述**来决定调哪个、怎么填参数，所以 toolsJson
  /// 写得越清楚效果越好。这里只声明一个 create_event 工具。
  Future<bool> init({
    required String systemPrompt,
    required String toolsJson,
  }) async {
    if (!await ensureLoaded()) return false;
    try {
      return await _channel.invokeMethod<bool>('init', {
            'systemPrompt': systemPrompt,
            'toolsJson': toolsJson,
          }) ??
          false;
    } catch (e) {
      debugPrint('[needle] init 失败：$e');
      return false;
    }
  }

  /// 推理一次，返回模型吐的原始 JSON 字符串。
  ///
  /// 每次调用前都 reset——实测不 reset 的话，模型会把**前面几次的
  /// function_calls 累积着一起返回**：
  ///
  ///   第 1 次问「dinner at cafeteria」
  ///   第 3 次问「study at library」→ 返回两个 call，前一个是上一轮的
  ///
  /// 这是 Needle 的会话语义：它记住整段对话，适合多轮 agent，
  /// 但我们这里是「一句话 → 一条日程」的单轮场景，必须清干净。
  Future<Map<String, dynamic>?> complete(
    String input, {
    int maxTokens = 256,
  }) async {
    if (!await ensureLoaded()) return null;
    await reset();
    try {
      final raw = await _channel.invokeMethod<String>('complete', {
        'input': input,
        'maxTokens': maxTokens,
      });
      if (raw == null || raw.isEmpty) return null;
      debugPrint('[needle] 原文：${raw.replaceAll('\n', ' ')}');
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      return null;
    } catch (e) {
      debugPrint('[needle] 推理失败：$e');
      return null;
    }
  }

  /// 清掉会话状态。
  Future<void> reset() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('reset');
    } catch (_) {}
  }

  /// 声明给 Needle 的工具 schema。
  ///
  /// Needle 的 grammar 会把这个 schema 编译成字节级约束，所以模型
  /// **不可能**吐出不符合结构的输出——这是它比 0.5B 稳的根本原因。
  static String get toolsJson => jsonEncode([
    {
      'name': 'create_event',
      'description':
          'Create a calendar event from what the user said. '
          'Use this whenever the user mentions doing something at a time.',
      'parameters': {
        'type': 'object',
        'properties': {
          'title': {
            'type': 'string',
            'description':
                'What to do, in Simplified Chinese. '
                'Do not include time or place.',
          },
          'startTime': {
            'type': 'string',
            'description': 'Start time as HH:mm in 24-hour form.',
          },
          'endTime': {
            'type': 'string',
            'description': 'End time as HH:mm. Defaults to one hour later.',
          },
          'location': {
            'type': 'string',
            'description': 'Where it happens. Empty string if not mentioned.',
          },
        },
        'required': ['title'],
      },
    },
  ]);
}
