/// 交互设置（二级页）。
///
/// 手势、动效这类「用起来的手感」设置放这里，
/// 与「主题」分开——主题管颜色，交互管行为。
///
/// 后续要加的开关（震动反馈、滑动阈值、动画时长等）都归这一页。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'state/app_state.dart';
import 'theme.dart';

/// 打开交互设置页。
Future<void> showInteractionPage(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const InteractionPage()),
  );
}

class InteractionPage extends StatelessWidget {
  const InteractionPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        title: const Text('交互'),
        titleTextStyle: AppTheme.titleLarge.copyWith(fontSize: 19),
        backgroundColor: AppTheme.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: const _InteractionBody(),
    );
  }
}

class _InteractionBody extends StatelessWidget {
  const _InteractionBody();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        const _SectionLabel('返回手势'),
        _Card(
          children: [
            _SwitchEntry(
              icon: Icons.swipe_right_alt_rounded,
              title: '预测性返回手势',
              subtitle: '返回时显示跟手的预览动画（Android 13+）。'
                  '个别机型上与侧滑冲突时可以关掉。',
              value: state.predictiveBack,
              onChanged: (v) => state.setPredictiveBack(v),
            ),
          ],
        ),

        const SizedBox(height: 20),
        const _SectionLabel('说明'),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.outline),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded,
                  size: 15, color: AppTheme.textTertiary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '关闭预测性返回后，页面切换改用淡入上移的过渡，'
                  '不再跟随手指。如果侧滑返回经常误触或卡顿，可以关掉试试。',
                  style: AppTheme.caption.copyWith(
                    fontSize: 11,
                    height: 1.65,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        text,
        style: AppTheme.caption.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
          color: AppTheme.textTertiary,
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(children: children),
    );
  }
}

class _SwitchEntry extends StatelessWidget {
  const _SwitchEntry({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: Row(
        children: [
          Icon(icon, size: 19, color: AppTheme.textSecondary),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTheme.body.copyWith(fontSize: 14)),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: AppTheme.caption.copyWith(
                    fontSize: 10.5,
                    height: 1.55,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
