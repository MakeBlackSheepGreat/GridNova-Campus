/// 内置浏览器设置：用户可选择普通链接默认用内置或外部浏览器。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../ui/state/app_state.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/settings_kit.dart';
import '../../ui/widgets/theme_page_kit.dart';

class BrowserSettingsPage extends StatelessWidget {
  const BrowserSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final mode = state.browserOpenMode;
    Future<void> setMode(String value) async {
      final ok = await state.setBrowserOpenMode(value);
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('浏览器设置保存失败，请稍后重试')));
      }
    }

    return ThemePageScaffold(
      title: '浏览器',
      body: ThemePageListView(
        children: [
          const ThemePageSectionLabel('打开方式'),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
            child: Text(
              '选择点击仓库、发行版、开源许可等链接时的默认打开方式。内置浏览器页面右上角仍可随时切换到外部浏览器。',
              style: AppTheme.caption.copyWith(
                height: 1.5,
                color: AppTheme.textSecondary.withValues(alpha: 0.78),
              ),
            ),
          ),
          ThemePageCard(
            children: [
              SettingsTile(
                icon: Icons.app_shortcut_rounded,
                title: '内置浏览器（默认）',
                subtitle: '在应用内打开链接；右上角按钮可切换到外部浏览器。',
                onTap: () => setMode('builtIn'),
                trailing: _ModeMark(selected: mode == 'builtIn'),
              ),
              const SettingsDivider(),
              SettingsTile(
                icon: Icons.public_rounded,
                title: '外部浏览器',
                subtitle: '普通链接默认交给系统浏览器；标记为优先内置的链接仍可使用内置浏览器。',
                onTap: () => setMode('external'),
                trailing: _ModeMark(selected: mode == 'external'),
              ),
            ],
          ),
          const ThemePageSectionLabel('当前默认'),
          ThemePageCard(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  Icon(Icons.public_rounded, size: 20, color: AppTheme.accent),
                  const SizedBox(width: kIconTextGap),
                  Expanded(
                    child: Text(
                      '当前默认：${mode == 'external' ? '外部浏览器' : '内置浏览器'}',
                      style: AppTheme.body.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 12, 6, 0),
            child: Text(
              'Android / iOS / macOS 使用系统 WebView；其他平台当前显示内置浏览器降级页并提供外部打开。',
              style: AppTheme.caption.copyWith(
                fontSize: 12.5,
                height: 1.55,
                color: AppTheme.textSecondary.withValues(alpha: 0.78),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 单选项右侧的选中标记；颜色取语义色，避免自绘写死值。
class _ModeMark extends StatelessWidget {
  const _ModeMark({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Icon(
      selected
          ? Icons.radio_button_checked_rounded
          : Icons.radio_button_unchecked_rounded,
      size: 22,
      color: selected ? scheme.primary : scheme.onSurfaceVariant,
    );
  }
}
