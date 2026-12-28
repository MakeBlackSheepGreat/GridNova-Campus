/// 玻璃质感设置二级页。
///
/// 行项统一走 [SettingsTile]，预览块收进 [ThemePageCard]，与其余二级页
/// 保持同一套卡片与间距。顶栏「恢复默认」回到 [AppSettings] 出厂值。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/glass.dart';
import 'widgets/settings_kit.dart';
import 'widgets/theme_page_kit.dart';

part 'glass_page_widgets.dart';

/// 打开玻璃质感设置页。
Future<void> showGlassPage(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const GlassPage()));
}

class GlassPage extends StatelessWidget {
  const GlassPage({super.key});

  /// 恢复 [AppSettings] 中的出厂玻璃参数。
  Future<void> _restoreDefaults(BuildContext context, AppState state) async {
    await state.updateInteraction(
      glassEffect: false,
      glassBlur: 20.0,
      glassOpacity: 0.78,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('已恢复玻璃默认值')));
  }

  @override
  Widget build(BuildContext context) {
    return ThemePageScaffold(
      title: '玻璃质感',
      actions: [
        TextButton(
          onPressed: () => _restoreDefaults(context, context.read<AppState>()),
          child: const Text('恢复默认'),
        ),
      ],
      body: const _GlassBody(),
    );
  }
}

class _GlassBody extends StatelessWidget {
  const _GlassBody();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return ThemePageListView(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
          child: Text(
            '底栏与弹窗使用的毛玻璃材质。边缘高光模拟玻璃厚度，'
            '桌面端自动降级为半透明。',
            style: AppTheme.caption.copyWith(
              fontSize: 12.5,
              height: 1.45,
              color: AppTheme.textSecondary.withValues(alpha: 0.78),
            ),
          ),
        ),

        // 实时预览
        if (state.glassEffect) ...[
          const ThemePageSectionLabel('预览'),
          const _GlassPreview(),
        ],

        const ThemePageSectionLabel('材质'),
        ThemePageCard(
          children: [
            SettingsTile(
              icon: Icons.blur_on_rounded,
              title: '液态玻璃',
              subtitle: '底栏与弹窗使用毛玻璃背景',
              trailing: Switch(
                value: state.glassEffect,
                onChanged: (v) => state.updateInteraction(glassEffect: v),
              ),
            ),
            if (state.glassEffect) ...[
              const SettingsDivider(),
              _sliderRow(
                icon: Icons.blur_linear_rounded,
                title: '模糊强度',
                subtitle: '数值越大越朦胧',
                display: state.glassBlur.toStringAsFixed(0),
                value: state.glassBlur,
                min: 4,
                max: 40,
                divisions: 18,
                onChanged: (v) => state.updateInteraction(glassBlur: v),
              ),
              const SettingsDivider(),
              _sliderRow(
                icon: Icons.opacity_rounded,
                title: '不透明度',
                subtitle: '越低越透，能看见更多背景',
                display: '${(state.glassOpacity * 100).toStringAsFixed(0)}%',
                value: state.glassOpacity,
                min: 0.3,
                max: 1.0,
                divisions: 14,
                onChanged: (v) => state.updateInteraction(glassOpacity: v),
              ),
            ],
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
                    '玻璃效果依赖设备的实时模糊能力，低端机上可能掉帧；'
                    '桌面端默认降级为半透明，不启用实时模糊。',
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
