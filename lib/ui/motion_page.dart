/// 动效设置二级页。
///
/// 行项统一走 [SettingsTile]，滑块行复用同一套行结构，避免各页再各自
/// 手写字号与图标间距。顶栏「恢复默认」回到 [AppSettings] 的出厂值。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/settings_kit.dart';
import 'widgets/theme_page_kit.dart';

part 'motion_page_widgets.dart';

/// 打开动效设置页。
Future<void> showMotionPage(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const MotionPage()));
}

class MotionPage extends StatelessWidget {
  const MotionPage({super.key});

  /// 恢复 [AppSettings] 中的出厂动效参数。
  Future<void> _restoreDefaults(BuildContext context, AppState state) async {
    await state.updateInteraction(
      animationSpeed: 1.0,
      pageTransition: 'slide',
      bounceEffect: true,
    );
    await state.setPredictiveBack(true);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('已恢复动效默认值')));
  }

  @override
  Widget build(BuildContext context) {
    return ThemePageScaffold(
      title: '动效',
      actions: [
        TextButton(
          onPressed: () => _restoreDefaults(context, context.read<AppState>()),
          child: const Text('恢复默认'),
        ),
      ],
      body: const _MotionBody(),
    );
  }
}

class _MotionBody extends StatelessWidget {
  const _MotionBody();

  static const List<({String key, String label})> _transitionOptions = [
    (key: 'slide', label: '滑动'),
    (key: 'fade', label: '淡入'),
    (key: 'scale', label: '缩放'),
    (key: 'none', label: '无'),
  ];

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final upd = s.updateInteraction;

    return ThemePageListView(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
          child: Text(
            '界面的运动方式。这些开关不影响功能是否可用，只影响看起来的节奏与手感。',
            style: AppTheme.caption.copyWith(
              fontSize: 12.5,
              height: 1.45,
              color: AppTheme.textSecondary.withValues(alpha: 0.78),
            ),
          ),
        ),

        // ── 节奏 ──
        const ThemePageSectionLabel('节奏'),
        ThemePageCard(
          children: [
            _sliderRow(
              icon: Icons.timer_outlined,
              title: '动画速度',
              subtitle: '100% 为标准，调低更快',
              display: '${(s.animationSpeed * 100).toStringAsFixed(0)}%',
              value: s.animationSpeed,
              min: 0.5,
              max: 2.0,
              divisions: 15,
              onChanged: (v) => upd(animationSpeed: v),
            ),
            const SettingsDivider(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SettingsTile(
                    icon: Icons.animation_rounded,
                    title: '页面转场',
                    subtitle: '切换页面时的过渡动画',
                    padding: EdgeInsets.zero,
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final option in _transitionOptions)
                          ChoiceChip(
                            label: Text(
                              option.label,
                              style: const TextStyle(fontSize: 12),
                            ),
                            selected: s.pageTransition == option.key,
                            onSelected: (_) => upd(pageTransition: option.key),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        // ── 反馈 ──
        const ThemePageSectionLabel('反馈'),
        ThemePageCard(
          children: [
            SettingsTile(
              icon: Icons.ads_click_rounded,
              title: '边界回弹',
              subtitle:
                  '滑到头时轻微回弹，提示已经到底。'
                  '关掉后仍能正常滑动，只是没有回弹动画。',
              trailing: Switch(
                value: s.bounceEffect,
                onChanged: (v) => upd(bounceEffect: v),
              ),
            ),
            const SettingsDivider(),
            SettingsTile(
              icon: Icons.swipe_right_alt_rounded,
              title: '预测性返回',
              subtitle:
                  '返回时显示跟手的预览动画（Android 13+）。'
                  '关掉后返回照常可用；个别机型上与侧滑冲突时可以关掉。',
              trailing: Switch(
                value: s.predictiveBack,
                onChanged: (v) => s.setPredictiveBack(v),
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),
        ThemePageCard(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '动画速度调到 50% 以下时，部分机型的过场会显得生硬；'
                    '如果开启「无障碍 → 移除动画」，系统设置会覆盖这里的值。',
                    style: AppTheme.caption.copyWith(
                      fontSize: 12.5,
                      height: 1.45,
                      color: AppTheme.textSecondary.withValues(alpha: 0.78),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
