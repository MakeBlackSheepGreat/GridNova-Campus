/// 外观与交互大插件：主题、动效、液态玻璃、全局字号。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../ui/glass_page.dart';
import '../../ui/interaction_page.dart';
import '../../ui/motion_page.dart';
import '../../ui/state/app_state.dart';
import '../../ui/theme_page.dart';
import '../../ui/widgets/settings_kit.dart';
import '../plugin_kernel.dart';
import '../ui_contracts.dart';

String _themeLabel(String mode) => switch (mode) {
  'light' => '浅色',
  'dark' => '深色',
  _ => '跟随系统',
};

String _transitionLabel(String key) => switch (key) {
  'fade' => '淡入',
  'scale' => '缩放',
  'none' => '无转场',
  _ => '滑动',
};

/// 由生产插件树安装外观条目，页面本身不再引用外观插件内部实现。
void installAppearancePlugin(PluginInstaller i) {
  switch (i.pluginId) {
    case 'appearance.theme':
      _installTheme(i);
    case 'appearance.glass':
      _installGlass(i);
    case 'appearance.motion':
      _installMotion(i);
    case 'appearance.fontScale':
      _installFontScale(i);
    case 'appearance.interaction':
      _installInteraction(i);
    default:
      return;
  }
}

void _installTheme(PluginInstaller i) {
  i.contribute(
    Slots.settingsEntry,
    SettingsEntryContribution(
      id: 'appearance.theme',
      section: 'appearance',
      order: 10,
      builder: (context) {
        final state = context.read<AppState>();
        return SettingsTile(
          icon: Icons.brightness_6_outlined,
          title: '主题',
          subtitle: '${state.md3Theme.label} · ${_themeLabel(state.themeMode)}',
          onTap: () => showThemePage(context),
        );
      },
    ),
  );
}

void _installGlass(PluginInstaller i) {
  i.contribute(
    Slots.settingsEntry,
    SettingsEntryContribution(
      id: 'appearance.glass',
      section: 'appearance',
      order: 20,
      builder: (context) {
        final state = context.read<AppState>();
        return SettingsTile(
          icon: Icons.blur_on_rounded,
          title: '玻璃质感',
          subtitle: state.glassEffect
              ? '液态玻璃 · 模糊 ${state.glassBlur.toStringAsFixed(0)}'
                    ' · 不透明 ${(state.glassOpacity * 100).toStringAsFixed(0)}%'
              : '已关闭 · 使用实色底',
          onTap: () => showGlassPage(context),
        );
      },
    ),
  );
}

void _installMotion(PluginInstaller i) {
  i.contribute(
    Slots.settingsEntry,
    SettingsEntryContribution(
      id: 'appearance.motion',
      section: 'appearance',
      order: 30,
      builder: (context) {
        final state = context.read<AppState>();
        return SettingsTile(
          icon: Icons.animation_rounded,
          title: '动效',
          subtitle:
              '${_transitionLabel(state.pageTransition)} · '
              '速度 ${(state.animationSpeed * 100).toStringAsFixed(0)}%',
          onTap: () => showMotionPage(context),
        );
      },
    ),
  );
}

void _installFontScale(PluginInstaller i) {
  i.contribute(
    Slots.settingsEntry,
    SettingsEntryContribution(
      id: 'appearance.fontScale',
      section: 'appearance',
      order: 40,
      builder: (context) {
        final state = context.read<AppState>();
        return SettingsFontScaleRow(
          value: state.fontScale,
          onChanged: (value) => state.updateAppearance(fontScale: value),
        );
      },
    ),
  );
}

void _installInteraction(PluginInstaller i) {
  i.contribute(
    Slots.settingsEntry,
    SettingsEntryContribution(
      id: 'appearance.interaction',
      section: 'appearance',
      order: 50,
      builder: (context) {
        final state = context.read<AppState>();
        return SettingsTile(
          icon: Icons.touch_app_outlined,
          title: '手势与触感',
          subtitle: '长按菜单 · 下拉刷新${state.hapticFeedback ? ' · 震动' : ''}',
          onTap: () => showInteractionPage(context),
        );
      },
    ),
  );
}
