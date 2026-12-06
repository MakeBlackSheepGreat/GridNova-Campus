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


import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../ai_command.dart';

/// 底栏中间的 AI 精灵球。
class AiOrb extends StatefulWidget {
  const AiOrb({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  State<AiOrb> createState() => _AiOrbState();
}

class _AiOrbState extends State<AiOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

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
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            final scale = 1.0 + t * 0.06;
            final glow = 0.18 + t * 0.14;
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
                    colors: [
                      AppTheme.accent,
                      AppTheme.accent.withValues(alpha: 0.72),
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
Future<void> showAiOrbSheet(BuildContext context) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => const _AiSheet(),
  );
}

class _AiSheet extends StatefulWidget {
  const _AiSheet();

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
    _speech.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _parse(String text) {
    setState(() => _result = AiCommand.parse(text));
  }

  Future<void> _execute() async {
    final cmd = _result;
    if (cmd == null) return;

    final state = context.read<AppState>();
    final ok = await cmd.execute(state);

    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(ok ? cmd.successText : cmd.failText)));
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
                Icon(Icons.auto_awesome_rounded,
                    size: 18, color: AppTheme.accent),
                const SizedBox(width: 8),
                Text('小格子 AI',
                    style: AppTheme.title.copyWith(fontSize: 15)),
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
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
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

            if (_result != null) ...[
              const SizedBox(height: 14),
              _ResultCard(cmd: _result!, onConfirm: _execute),
            ] else ...[
              const SizedBox(height: 12),
              _Examples(onPick: (t) {
                _controller.text = t;
                _parse(t);
                _focus.requestFocus();
              }),
            ],
          ],
        ),
      ),
    );
  }
}

/// 解析结果卡片。
class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.cmd, required this.onConfirm});

  final AiCommand cmd;
  final VoidCallback onConfirm;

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
            Icon(Icons.help_outline_rounded,
                size: 16, color: AppTheme.warning),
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
              Icon(Icons.event_available_rounded,
                  size: 16, color: AppTheme.accent),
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
          const SizedBox(height: 12),
          Row(
            children: [
              const Spacer(),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('取消'),
              ),
              const SizedBox(width: 6),
              FilledButton(
                onPressed: onConfirm,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 38),
                ),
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

  static const _items = [
    '明天下午三点开班会',
    '下周一上午十点交作业',
    '下次考试是什么时候',
  ];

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
          final color =
              widget.listening ? AppTheme.danger : AppTheme.textSecondary;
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
