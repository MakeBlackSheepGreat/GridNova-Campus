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

  @override
  void dispose() {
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
