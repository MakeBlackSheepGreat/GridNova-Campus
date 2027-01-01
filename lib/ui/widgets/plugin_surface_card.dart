import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import 'glass.dart';
import 'theme_page_kit.dart';

/// 主题页同款 24 圆角卡片；缺少 AppState Provider 时降级为主题表面。
class PluginSurfaceCard extends StatelessWidget {
  const PluginSurfaceCard({
    super.key,
    this.child,
    this.children = const <Widget>[],
    this.padding = EdgeInsets.zero,
    this.radius = kCardRadius,
    this.color,
  });

  final Widget? child;
  final List<Widget> children;
  final EdgeInsets padding;
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    // 行项水波必须裁在圆角内，否则四角会溢出成方块：
    // 与 ThemePageCard（theme_page_kit.dart）保持同一实现口径。
    final content = Material(
      type: MaterialType.transparency,
      borderRadius: BorderRadius.circular(radius),
      clipBehavior: Clip.antiAlias,
      child: child ?? Column(children: children),
    );
    AppState? state;
    try {
      state = Provider.of<AppState>(context, listen: true);
    } catch (_) {
      state = null;
    }
    if (state != null) {
      return GlassCard(
        radius: radius,
        padding: padding,
        color: color,
        child: content,
      );
    }
    // 没有 AppState 时退回主题卡片的实色外观：底色/描边全部取语义 token，
    // 不再自写 alpha（与 GlassCard 关闭玻璃时的口径一致）。
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base =
        color ??
        (dark ? scheme.surfaceContainerHigh : scheme.surfaceContainerLowest);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: base,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: scheme.outlineVariant,
          strokeAlign: BorderSide.strokeAlignInside,
        ),
      ),
      child: content,
    );
  }
}

/// 提示卡语气：决定底色与前景取哪一组语义色。
enum PluginNoticeTone { neutral, success, error }

/// 语义色提示卡（普通/成功/错误）。
///
/// 之前各页用带 color 的 PluginSurfaceCard 拼提示块，而玻璃特效开启时
/// [GlassCard] 会丢弃 color，错误卡退化成普通卡片；这里把底色画在
/// [Container] 上，玻璃开关两种状态下都保持可辨识，圆角仍是 24。
class PluginNoticeCard extends StatelessWidget {
  const PluginNoticeCard({
    super.key,
    required this.icon,
    required this.child,
    this.tone = PluginNoticeTone.neutral,
    this.padding = const EdgeInsets.all(14),
  });

  final IconData icon;
  final Widget child;
  final PluginNoticeTone tone;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fill = switch (tone) {
      PluginNoticeTone.error => scheme.errorContainer,
      PluginNoticeTone.success => scheme.primaryContainer,
      PluginNoticeTone.neutral => null,
    };
    final foreground = switch (tone) {
      PluginNoticeTone.error => scheme.onErrorContainer,
      PluginNoticeTone.success => scheme.onPrimaryContainer,
      PluginNoticeTone.neutral => scheme.onSurface,
    };
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 20,
          color: fill == null ? scheme.onSurfaceVariant : foreground,
        ),
        const SizedBox(width: kIconTextGap),
        Expanded(
          child: DefaultTextStyle.merge(
            style: TextStyle(color: foreground),
            child: child,
          ),
        ),
      ],
    );
    final fillColor = fill;
    if (fillColor == null) {
      return ThemePageCard(padding: padding, children: [row]);
    }
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: BorderRadius.circular(kCardRadius),
      ),
      child: row,
    );
  }
}
