/// 动效设置二级页。
///
/// ## 为什么动效归外观
///
/// 判断标准只有一条：**关掉它，功能还在不在？**
///
/// | 设置项 | 关掉之后 | 归类 |
/// |---|---|---|
/// | 动画速度 | 还能点，只是切换快慢变了 | 外观 |
/// | 页面转场 | 还能跳转，只是没有过渡动画 | 外观 |
/// | 边界回弹 | 还能滑，只是滑到头不弹 | 外观 |
/// | 预测性返回 | 还能返回，只是没有跟手预览 | 外观 |
/// | 长按菜单 | 长按**没反应了** | 交互 |
/// | 下拉刷新 | 下拉**不同步了** | 交互 |
///
/// 左边那半是「看起来什么样」，右边那半是「做了这个动作会发生什么」。
/// 动效属于前者——这也是用户反馈「动效不也是外显的效果吗」的依据。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'state/app_state.dart';
import 'theme.dart';

/// 打开动效设置页。
Future<void> showMotionPage(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const MotionPage()));
}

class MotionPage extends StatelessWidget {
  const MotionPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('动效'),
        titleTextStyle: AppTheme.titleLarge.copyWith(fontSize: 19),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: const _MotionBody(),
    );
  }
}

class _MotionBody extends StatelessWidget {
  const _MotionBody();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final upd = s.updateInteraction;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 14),
          child: Text(
            '界面的运动方式。这些开关不影响功能是否可用，只影响看起来的节奏与手感。',
            style: AppTheme.caption.copyWith(
              fontSize: 11,
              height: 1.65,
              color: AppTheme.textTertiary,
            ),
          ),
        ),

        // ── 节奏 ──
        const _Label('节奏'),
        _Card(
          children: [
            _Slider(
              icon: Icons.timer_outlined,
              title: '动画速度',
              desc: '100% 为标准，调低更快',
              value: s.animationSpeed,
              min: 0.5,
              max: 2.0,
              divisions: 15,
              display: '${(s.animationSpeed * 100).toStringAsFixed(0)}%',
              onChanged: (v) => upd(animationSpeed: v),
            ),
            const _Divider(),
            _Segmented(
              icon: Icons.animation_rounded,
              title: '页面转场',
              value: s.pageTransition,
              options: const [
                (key: 'slide', label: '滑动'),
                (key: 'fade', label: '淡入'),
                (key: 'scale', label: '缩放'),
                (key: 'none', label: '无'),
              ],
              onSelect: (v) => upd(pageTransition: v),
            ),
          ],
        ),

        // ── 反馈 ──
        const SizedBox(height: 20),
        const _Label('反馈'),
        _Card(
          children: [
            _Switch(
              icon: Icons.ads_click_rounded,
              title: '边界回弹',
              desc:
                  '滑到头时轻微回弹，提示已经到底。'
                  '关掉后仍能正常滑动，只是没有回弹动画。',
              value: s.bounceEffect,
              onChanged: (v) => upd(bounceEffect: v),
            ),
            const _Divider(),
            _Switch(
              icon: Icons.swipe_right_alt_rounded,
              title: '预测性返回',
              desc:
                  '返回时显示跟手的预览动画（Android 13+）。'
                  '关掉后返回照常可用；个别机型上与侧滑冲突时可以关掉。',
              value: s.predictiveBack,
              onChanged: (v) => s.setPredictiveBack(v),
            ),
          ],
        ),

        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.outline),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 15,
                color: AppTheme.textTertiary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '动画速度调到 50% 以下时，部分机型的过场会显得生硬；'
                  '如果开启「无障碍 → 移除动画」，系统设置会覆盖这里的值。',
                  style: AppTheme.caption.copyWith(
                    fontSize: 11,
                    height: 1.6,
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

// ── 复用组件（各设置页私有是既有约定）───────────────

class _Label extends StatelessWidget {
  const _Label(this.text);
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
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(children: children),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 0.5,
      indent: 48,
      endIndent: 16,
      color: AppTheme.outline,
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch({
    required this.icon,
    required this.title,
    required this.desc,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String desc;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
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
                  desc,
                  style: AppTheme.caption.copyWith(
                    fontSize: 10.5,
                    height: 1.5,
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

class _Slider extends StatelessWidget {
  const _Slider({
    required this.icon,
    required this.title,
    required this.desc,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.display,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String desc;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String display;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
                      desc,
                      style: AppTheme.caption.copyWith(
                        fontSize: 10.5,
                        height: 1.5,
                        color: AppTheme.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                display,
                style: AppTheme.caption.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.accent,
                ),
              ),
            ],
          ),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({
    required this.icon,
    required this.title,
    required this.value,
    required this.options,
    required this.onSelect,
  });

  final IconData icon;
  final String title;
  final String value;
  final List<({String key, String label})> options;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
      child: Row(
        children: [
          Icon(icon, size: 19, color: AppTheme.textSecondary),
          const SizedBox(width: 13),
          Expanded(
            child: Text(title, style: AppTheme.body.copyWith(fontSize: 14)),
          ),
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppTheme.outline),
            ),
            child: Row(
              children: [
                for (final o in options)
                  GestureDetector(
                    onTap: () => onSelect(o.key),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: value == o.key
                            ? AppTheme.accent
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        o.label,
                        style: AppTheme.caption.copyWith(
                          fontSize: 11.5,
                          fontWeight: value == o.key
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: value == o.key
                              ? Colors.white
                              : AppTheme.textSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
