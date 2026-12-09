/// AI 精灵球：底栏中间那颗悬浮球。
///
/// ## 为什么是「球」
///
/// 底栏原本 5 格（课表/成绩/考试/综合/设置），考试并进成绩页后腾出
/// 中间一格。放个普通图标就浪费了——这里放一颗会呼吸的球，视觉上
/// 把它和「导航」区分开：它不是一个页面，是一个随时可召唤的能力。
///
/// ## 能力边界
///
/// 只做**结构化数据处理**，不做闲聊：
///   * 新建日历事件（「明天下午三点开会」）
///   * 查最近考试（「下次考试是什么时候」）
///
/// 解析走本地规则 + 可选 Needle 模型；没有模型时降级为正则解析，
/// 保证离线可用。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../ai_command.dart';
import '../../ai/local_model.dart';
import '../ai_engine.dart';

/// 底栏中间的 AI 精灵球。
class AiOrb extends StatefulWidget {
  const AiOrb({super.key, required this.onTap, this.onVoiceResult});

  final VoidCallback onTap;

  /// 长按说话结束后回传识别文字。
  ///
  /// 为空时禁用长按语音（比如设备没有语音识别服务）。
  final ValueChanged<String>? onVoiceResult;

  @override
  State<AiOrb> createState() => _AiOrbState();
}

class _AiOrbState extends State<AiOrb> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  // ── 长按语音 ──
  final _speech = SpeechToText();
  bool _listening = false;
  bool _speechReady = false;
  String _heard = '';
  OverlayEntry? _overlay;

  @override
  void initState() {
    super.initState();
    // 慢速呼吸：2.4 秒一个来回。太快会分心，太慢看不出在动。
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _removeOverlay();
    _speech.cancel();
    _c.dispose();
    super.dispose();
  }

  void _removeOverlay() {
    _overlay?.remove();
    _overlay = null;
  }

  /// 长按开始：启动识别并弹一个「正在听」浮层。
  Future<void> _startVoice() async {
    if (widget.onVoiceResult == null) return;
    // 设置里关掉了长按语音就什么都不做
    if (!context.read<AppState>().longPressVoice) return;
    if (_listening) return;

    if (!_speechReady) {
      try {
        _speechReady = await _speech.initialize(
          onError: (e) {
            if (mounted) _stopVoice(cancel: true);
          },
          onStatus: (s) {
            if (s == 'done' || s == 'notListening') {
              if (mounted && _listening) _stopVoice();
            }
          },
        );
      } catch (_) {
        _speechReady = false;
      }
    }

    if (!_speechReady) {
      // 设备没有语音服务：直接给个提示，别让长按看起来没反应。
      _showOverlay('这台设备没有语音识别服务');
      await Future<void>.delayed(const Duration(milliseconds: 1400));
      _removeOverlay();
      return;
    }

    _heard = '';
    setState(() => _listening = true);
    _showOverlay('正在听…');

    await _speech.listen(
      onResult: (r) {
        if (!mounted) return;
        _heard = r.recognizedWords;
        _updateOverlay(_heard.isEmpty ? '正在听…' : _heard);
      },
      listenOptions: SpeechListenOptions(
        localeId: 'zh_CN',
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
      ),
    );
  }

  /// 长按结束：停止识别，把文字交给上层。
  Future<void> _stopVoice({bool cancel = false}) async {
    if (!_listening && _overlay == null) return;
    setState(() => _listening = false);
    await _speech.stop();
    _removeOverlay();
    if (cancel) return;
    final text = _heard.trim();
    if (text.isNotEmpty) widget.onVoiceResult?.call(text);
  }

  void _showOverlay(String text) {
    _removeOverlay();
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final origin = box.localToGlobal(Offset.zero);
    _overlay = OverlayEntry(
      builder: (_) => Positioned(
        left: 24,
        right: 24,
        top: origin.dy - 72,
        child: IgnorePointer(
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              decoration: BoxDecoration(
                color: AppTheme.accent,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context).insert(_overlay!);
  }

  void _updateOverlay(String text) {
    _removeOverlay();
    _showOverlay(text);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      // 长按说话：按住开始听，松开发送。
      //
      // 用 onLongPressStart/End 而不是 onLongPress——后者只在长按
      // 达成的瞬间触发一次，感知不到手指抬起。
      onLongPressStart: (_) => _startVoice(),
      onLongPressEnd: (_) => _stopVoice(),
      onLongPressCancel: _removeOverlay,
      behavior: HitTestBehavior.opaque,
      child: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            // 聆听时球明显放大一圈，配合红色调，一眼看出在录音。
            final scale = _listening ? 1.18 : 1.0 + t * 0.06;
            final glow = _listening ? 0.42 : 0.18 + t * 0.14;
            return Transform.scale(
              scale: scale,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    // 聆听时转红：光靠放大不够，颜色变化才是
                    // 「正在录音」最直接的信号。
                    colors: [
                      _listening ? AppTheme.danger : AppTheme.accent,
                      (_listening ? AppTheme.danger : AppTheme.accent)
                          .withValues(alpha: 0.72),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.accent.withValues(alpha: glow),
                      blurRadius: 12 + t * 6,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  size: 19,
                  color: Colors.white,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 打开 AI 面板。
Future<void> showAiOrbSheet(BuildContext context, {String? initialText}) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => _AiSheet(initialText: initialText),
  );
}

class _AiSheet extends StatefulWidget {
  const _AiSheet({this.initialText});

  /// 预填内容：长按语音球说完话后，把识别结果直接带进来。
  final String? initialText;

  @override
  State<_AiSheet> createState() => _AiSheetState();
}

class _AiSheetState extends State<_AiSheet> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  /// 解析结果。null 表示还没输入。
  AiCommand? _result;

  // ── 语音 ──
  //
  // 用系统语音识别（Android SpeechRecognizer / iOS Speech），
  // 识别在设备上完成，音频不出设备——和「纯本地」的定位一致。
  final _speech = SpeechToText();
  bool _listening = false;
  bool _speechReady = false;
  String _speechError = '';

  @override
  void initState() {
    super.initState();
    final pre = widget.initialText;
    if (pre != null && pre.trim().isNotEmpty) {
      _controller.text = pre;
      // 直接解析，用户进来就看到结果卡，省一次点击。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _parse(pre);
      });
    }
    // 面板一打开就同步模型。
    //
    // 两件事：① 把用户选的模型交给引擎（可能和上次加载的不同）；
    // ② 刷新可用性，之前只在设置页检查，切完引擎回面板 isReady 还是旧值。
    final picked = modelById(context.read<AppState>().aiModelId);
    AiEngines.local.refresh(picked);
    // Needle 的模型烤在 so 里，也要试加载一次。
    AiEngines.needle.refreshAndCheck();
    _initSpeech();
  }

  Future<void> _initSpeech() async {
    try {
      final ok = await _speech.initialize(
        onError: (e) {
          if (!mounted) return;
          setState(() {
            _listening = false;
            _speechError = _friendlySpeechError(e.errorMsg);
          });
        },
        onStatus: (s) {
          if (!mounted) return;
          if (s == 'done' || s == 'notListening') {
            setState(() => _listening = false);
          }
        },
      );
      if (!mounted) return;
      setState(() => _speechReady = ok);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _speechReady = false;
        _speechError = '这台设备没有语音识别服务，用键盘输入吧';
      });
    }
    // initialize 返回 false 但没有回调错误：同样是设备不支持。
    if (mounted && !_speechReady && _speechError.isEmpty) {
      setState(() => _speechError = '这台设备没有语音识别服务，用键盘输入吧');
    }
  }

  /// 把系统错误码翻成人话。
  String _friendlySpeechError(String raw) {
    if (raw.contains('permission')) return '没有麦克风权限';
    if (raw.contains('no_match')) return '没听清，再说一次';
    if (raw.contains('network')) return '语音识别需要联网';
    if (raw.contains('busy')) return '识别忙，稍后再试';
    return '识别失败';
  }

  Future<void> _toggleListen() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }

    // 首次可能还没拿到权限，再试一次初始化。
    if (!_speechReady) {
      await _initSpeech();
      if (!_speechReady) {
        if (mounted) {
          setState(() => _speechError = '语音不可用，检查一下麦克风权限');
        }
        return;
      }
    }

    setState(() {
      _listening = true;
      _speechError = '';
    });

    await _speech.listen(
      onResult: (r) {
        if (!mounted) return;
        _controller.text = r.recognizedWords;
        // 边听边解析：用户说完之前就能看到结果预览。
        _parse(r.recognizedWords);
        if (r.finalResult) setState(() => _listening = false);
      },
      listenOptions: SpeechListenOptions(
        localeId: 'zh_CN',
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
      ),
    );
  }

  @override
  void dispose() {
    // 面板关掉时还有一次推理在路上，别让它回来时对已销毁的 State
    // 调 setState。
    _debounce?.cancel();
    _parseToken++;
    _speech.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// 解析输入。
  ///
  /// 规则先出结果，保证打字时有即时反馈；**但只要模型可用就一定再跑一次**，
  /// 用模型结果覆盖。
  ///
  /// 之前写的是「规则能解析出时间就不烧推理」，直接 return。问题是规则
  /// 对「明天下午去抽个签」这种句子不是失败，而是**自信地给出半个答案**：
  /// 时间定在明天 09:00，标题变成「去抽个签」——下午这个信息没了，也不问。
  /// 用户选了本地模型却看不到任何 LLM 的痕迹，就是因为被这行短路挡住了。
  void _parse(String text) {
    var quick = AiCommand.parse(text);

    // 规则只认得日期没认出钟点时，别硬塞一个下午两点——问一句。
    //
    // 「明天下午去抽个签」：日期清楚了，但下午一点到五点都是「下午」。
    // 以前 _parseDateTime 直接返回 14:00，用户既没得选，也不知道是系统
    // 替他猜的，建出来才发现时间不对。
    if (quick.kind == AiKind.createEvent &&
        quick.startAt != null &&
        AiCommand.hasVagueTime(text)) {
      final t = AiCommand.resolveDay(text) ?? DateTime.now();
      quick = AiCommand(
        kind: AiKind.clarify,
        title: '还差一点信息',
        detail: '这句话只说了时段，没说几点',
        clarifyQuestion: '${t.month} 月 ${t.day} 日哪天几点？'.replaceFirst('哪天', ''),
        clarifyOptions: AiCommand.timeOptionsFor(text),
      );
    }

    setState(() {
      _result = quick;
      _thinking = false;
    });

    // 用 byName 而不是 resolve。
    //
    // resolve 会在「本地模型未就绪」时静默回落到规则引擎——而 _ready
    // 是 LocalLlmEngine 的缓存字段，初始 false，只有设置页调过 refresh()
    // 才会变成 true。应用一重启它就又回到 false，于是用户明明选了本地
    // 模型，面板却在跑规则，而且**没有任何提示**。
    //
    // byName 只按名字取引擎，不做可用性判断。真要是模型没下载或加载
    // 失败，LlmEngine.parse 内部的 _tryLoad 会兜底返回规则结果。
    // 只有「模型类」引擎才需要异步补一次推理；规则引擎是同步的。
    final kind = AiEngines.byName(_engineName).kind;
    if (kind != AiEngineKind.local && kind != AiEngineKind.needle) return;

    // 打字过程中不调模型：0.5B 一次推理要几秒，每敲一个字都跑会把
    // 面板卡死。停下来 600ms 再算一次。
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      final token = ++_parseToken;
      setState(() => _thinking = true);
      AiEngines.byName(_engineName)
          .parse(text)
          .then((cmd) {
            if (!mounted || token != _parseToken) return;
            if (_controller.text.trim() != text.trim()) return;

            // 模型说「信息不够」，但原话里其实已经给了钟点，就别听它的。
            //
            // 0.5B 的能力边界：用户点了 15:00 之后输入变成
            // 「明天下午去抽个签 15:00」，它照样回 ask——没认出 15:00。
            // 这种「有没有钟点」的判断是确定性的，规则比模型可靠，
            // 所以由规则一票否决，避免用户点完选项又被问一遍。
            if (cmd.kind == AiKind.clarify && !AiCommand.hasVagueTime(text)) {
              setState(() => _thinking = false);
              return;
            }

            setState(() {
              _result = cmd;
              _thinking = false;
            });
          })
          .catchError((_) {
            // 模型出错保持规则结果，但要把「思考中」关掉，否则一直转圈。
            if (mounted) setState(() => _thinking = false);
          });
    });
  }

  /// 模型是否正在推理。
  bool _thinking = false;

  Timer? _debounce;

  /// 丢弃过期模型结果的序号。
  int _parseToken = 0;

  /// 当前选中的引擎名。
  String get _engineName => context.read<AppState>().aiEngine;

  Future<void> _execute() async {
    final cmd = _result;
    if (cmd == null) return;

    final state = context.read<AppState>();
    final ok = await cmd.execute(state);

    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(ok ? cmd.successText : cmd.failText)),
      );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 拖动条
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 18,
                  color: AppTheme.accent,
                ),
                const SizedBox(width: 8),
                Text('小格子 AI', style: AppTheme.title.copyWith(fontSize: 15)),
                const Spacer(),
                Text(
                  '本地运行 · 不上传',
                  style: AppTheme.caption.copyWith(
                    fontSize: 9.5,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            TextField(
              controller: _controller,
              focusNode: _focus,
              autofocus: true,
              onChanged: _parse,
              onSubmitted: (_) => _execute(),
              style: AppTheme.body.copyWith(fontSize: 14),
              decoration: InputDecoration(
                hintText: '试试「明天下午三点开班会」',
                hintStyle: AppTheme.caption.copyWith(
                  fontSize: 13,
                  color: AppTheme.textTertiary,
                ),
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceContainer,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppTheme.outline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppTheme.outline),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppTheme.accent),
                ),
                // 语音输入：点一下开始听，再点停止。
                suffixIcon: _MicButton(
                  listening: _listening,
                  onTap: _toggleListen,
                ),
              ),
            ),

            // 语音状态
            if (_listening)
              Padding(
                padding: const EdgeInsets.only(top: 8, left: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 11,
                      height: 11,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.6,
                        color: AppTheme.accent,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      '正在听…',
                      style: AppTheme.caption.copyWith(
                        fontSize: 10.5,
                        color: AppTheme.accent,
                      ),
                    ),
                  ],
                ),
              )
            else if (_speechError.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8, left: 4),
                child: Text(
                  _speechError,
                  style: AppTheme.caption.copyWith(
                    fontSize: 10.5,
                    color: AppTheme.warning,
                  ),
                ),
              ),

            // 模型在推理时给一条明确的进度提示。
            //
            // 0.5B 在这台机器上一次要几秒，之前没有任何反馈——用户以为
            // 已经出结果了，其实屏幕上还是规则给的半个答案，几秒后才悄悄
            // 变。没有进度提示，用户根本不会注意到它变过。
            if (_thinking) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.6,
                      color: AppTheme.accent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '本地模型正在理解…',
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ],
            if (_result != null) ...[
              const SizedBox(height: 14),
              _ResultCard(
                cmd: _result!,
                onConfirm: _execute,
                onPickOption: (opt) {
                  // 把答案接回原话后面重新解析：「明天下午去抽个签」+「15:00」
                  // → 「明天下午去抽个签 15:00」，这时钟点明确了，不再追问。
                  final merged = '${_controller.text.trim()} $opt';
                  _controller.text = merged;
                  _controller.selection = TextSelection.collapsed(
                    offset: merged.length,
                  );
                  _parse(merged);
                },
              ),
            ] else ...[
              const SizedBox(height: 12),
              _Examples(
                onPick: (t) {
                  _controller.text = t;
                  _parse(t);
                  _focus.requestFocus();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 解析结果卡片。
class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.cmd,
    required this.onConfirm,
    this.onPickOption,
  });

  final AiCommand cmd;
  final VoidCallback onConfirm;

  /// 追问时的选项点击：把选项拼回输入框再解析一次。
  final void Function(String option)? onPickOption;

  @override
  Widget build(BuildContext context) {
    if (cmd.kind == AiKind.unknown) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.warning.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.warning.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(Icons.help_outline_rounded, size: 16, color: AppTheme.warning),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                cmd.hint,
                style: AppTheme.caption.copyWith(
                  fontSize: 11.5,
                  height: 1.5,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.event_available_rounded,
                size: 16,
                color: AppTheme.accent,
              ),
              const SizedBox(width: 8),
              Text(
                cmd.title,
                style: AppTheme.body.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            cmd.detail,
            style: AppTheme.caption.copyWith(
              fontSize: 11.5,
              height: 1.6,
              color: AppTheme.textSecondary,
            ),
          ),
          // 追问的选项：点一下就补进原话重新解析。
          if (cmd.kind == AiKind.clarify && cmd.clarifyOptions.isNotEmpty) ...[
            const SizedBox(height: 10),
            // 用 OutlinedButton 而不是 ActionChip：后者在真机上点击区域
            // 小得离谱，手指按上去经常没反应（实测三轮都没触发）。
            // 这里显式给一个 44×38 的最小尺寸，符合触摸目标规范。
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final o in cmd.clarifyOptions)
                  OutlinedButton(
                    onPressed: () => onPickOption?.call(o),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(64, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      visualDensity: VisualDensity.standard,
                      side: BorderSide(color: AppTheme.outline),
                      foregroundColor: AppTheme.accent,
                    ),
                    child: Text(o, style: const TextStyle(fontSize: 12.5)),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              const Spacer(),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('取消'),
              ),
              const SizedBox(width: 6),
              // 追问状态下没有可确认的内容，把按钮藏起来，避免点了一个
              // 什么都不会发生的按钮。
              if (cmd.kind != AiKind.clarify)
                FilledButton(
                  onPressed: onConfirm,
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 38)),
                  child: const Text('确认'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 示例提示。
class _Examples extends StatelessWidget {
  const _Examples({required this.onPick});

  final ValueChanged<String> onPick;

  static const _items = ['明天下午三点开班会', '下周一上午十点交作业', '下次考试是什么时候'];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 7,
      runSpacing: 7,
      children: [
        for (final t in _items)
          GestureDetector(
            onTap: () => onPick(t),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.outline),
              ),
              child: Text(
                t,
                style: AppTheme.caption.copyWith(
                  fontSize: 11,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 麦克风按钮。
///
/// 聆听时变红并轻微脉动——不用文字也能看出「正在录音」。
class _MicButton extends StatefulWidget {
  const _MicButton({required this.listening, required this.onTap});

  final bool listening;
  final VoidCallback onTap;

  @override
  State<_MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<_MicButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.listening) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _MicButton old) {
    super.didUpdateWidget(old);
    if (widget.listening && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!widget.listening && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final color = widget.listening
              ? AppTheme.danger
              : AppTheme.textSecondary;
          return Container(
            margin: const EdgeInsets.only(right: 6),
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.listening
                  ? AppTheme.danger.withValues(alpha: 0.10 + t * 0.12)
                  : Colors.transparent,
            ),
            child: Icon(
              widget.listening ? Icons.stop_rounded : Icons.mic_none_rounded,
              size: 19,
              color: color,
            ),
          );
        },
      ),
    );
  }
}
