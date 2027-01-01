/// 手势与触感设置（二级页）。
///
/// 行项统一走 [SettingsTile]，与设置页其它分组保持同一套图标座、字号与
/// 分隔线缩进。顶栏「恢复默认」回到 [AppSettings] 的出厂值。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'state/app_state.dart';
import 'widgets/settings_kit.dart';
import 'widgets/theme_page_kit.dart';

Future<void> showInteractionPage(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const InteractionPage()));
}

class InteractionPage extends StatelessWidget {
  const InteractionPage({super.key});

  /// 恢复 [AppSettings] 中的出厂手势与触感参数。
  Future<void> _restoreDefaults(BuildContext context, AppState state) async {
    await state.updateInteraction(
      longPressMenu: true,
      pullToRefresh: true,
      immersiveOnTap: false,
      swipeThreshold: 200.0,
      hapticFeedback: true,
      hapticIntensity: 0.5,
      showScrollIndicator: true,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('已恢复手势与触感默认值')));
  }

  @override
  Widget build(BuildContext context) {
    return ThemePageScaffold(
      title: '手势与触感',
      actions: [
        TextButton(
          onPressed: () => _restoreDefaults(context, context.read<AppState>()),
          child: const Text('恢复默认'),
        ),
      ],
      body: const _Body(),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final upd = s.updateInteraction;

    return ThemePageListView(
      children: [
        // ── 手势 ──
        const ThemePageSectionLabel('手势'),
        ThemePageCard(
          children: [
            SettingsTile(
              icon: Icons.touch_app_rounded,
              title: '长按快捷菜单',
              subtitle: '长按课程格直接弹出操作菜单，省一次点击',
              trailing: Switch(
                value: s.longPressMenu,
                onChanged: (v) => upd(longPressMenu: v),
              ),
            ),
            const SettingsDivider(),
            SettingsTile(
              icon: Icons.refresh_rounded,
              title: '下拉刷新',
              subtitle: '在页面顶部下拉触发同步',
              trailing: Switch(
                value: s.pullToRefresh,
                onChanged: (v) => upd(pullToRefresh: v),
              ),
            ),
            const SettingsDivider(),
            SettingsTile(
              icon: Icons.fullscreen_rounded,
              title: '点空白处沉浸',
              subtitle:
                  '在课表空白处点一下，隐藏状态栏、顶栏和底栏，'
                  '课表占满整屏；再点一下恢复。',
              trailing: Switch(
                value: s.immersiveOnTap,
                onChanged: (v) => upd(immersiveOnTap: v),
              ),
            ),
            const SettingsDivider(),
            SettingsSliderRow(
              icon: Icons.speed_rounded,
              title: '横滑切换阈值',
              subtitle: '滑动多快才翻页，调高更不容易误触',
              display: '${s.swipeThreshold.toStringAsFixed(0)} dp',
              value: s.swipeThreshold,
              min: 80,
              max: 600,
              divisions: 26,
              onChanged: (v) => upd(swipeThreshold: v),
            ),
          ],
        ),

        // ── 触感 ──
        const ThemePageSectionLabel('触感'),
        ThemePageCard(
          children: [
            SettingsTile(
              icon: Icons.vibration_rounded,
              title: '震动反馈',
              subtitle: '操作时给轻微触感，关掉更省电',
              trailing: Switch(
                value: s.hapticFeedback,
                onChanged: (v) => upd(hapticFeedback: v),
              ),
            ),
            if (s.hapticFeedback) ...[
              const SettingsDivider(),
              SettingsSliderRow(
                icon: Icons.graphic_eq_rounded,
                title: '震动强度',
                subtitle: '无级调节，0% 最轻、100% 最强',
                display: '${(s.hapticIntensity * 100).toStringAsFixed(0)}%',
                value: s.hapticIntensity,
                min: 0,
                max: 1,
                divisions: 20,
                onChanged: (v) => upd(hapticIntensity: v),
              ),
            ],
          ],
        ),

        // ── 其他 ──
        const ThemePageSectionLabel('其他'),
        ThemePageCard(
          children: [
            SettingsTile(
              icon: Icons.linear_scale_rounded,
              title: '显示滚动条',
              subtitle: '长列表右侧显示位置指示',
              trailing: Switch(
                value: s.showScrollIndicator,
                onChanged: (v) => upd(showScrollIndicator: v),
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),
        const ThemePageNoteCard(
          text:
              '震动强度依赖设备能力，部分机型不支持调节。'
              '玻璃效果已移到「外观 → 玻璃质感」。',
        ),
      ],
    );
  }
}
