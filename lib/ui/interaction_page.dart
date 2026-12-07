/// 交互设置（二级页）。
///
/// 手势、震动、动效、玻璃质感——凡是「用起来的手感」都归这里，
/// 与「主题」（管颜色）分开。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/glass.dart';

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
      // 读 Theme 而不是静态字段：主题切换时 Flutter 会自动重建，
      // 且不影响 Navigator 的路由栈。
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('交互'),
        titleTextStyle: AppTheme.titleLarge.copyWith(fontSize: 19),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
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

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        // ── 手势 ──
        const _Label('手势'),
        _Card(children: [
          _Switch(
            icon: Icons.swipe_right_alt_rounded,
            title: '预测性返回手势',
            desc: '返回时显示跟手的预览动画（Android 13+）。'
                '个别机型上与侧滑冲突时可以关掉。',
            value: s.predictiveBack,
            onChanged: (v) => s.setPredictiveBack(v),
          ),
          _Divider(),
          _Switch(
            icon: Icons.ads_click_rounded,
            title: '边界回弹',
            desc: '滑到头时轻微回弹，提示已经到底',
            value: s.bounceEffect,
            onChanged: (v) => upd(bounceEffect: v),
          ),
          _Divider(),
          _Switch(
            icon: Icons.touch_app_rounded,
            title: '长按快捷菜单',
            desc: '长按课程格直接弹出操作菜单，省一次点击',
            value: s.longPressMenu,
            onChanged: (v) => upd(longPressMenu: v),
          ),
          _Divider(),
          _Switch(
            icon: Icons.refresh_rounded,
            title: '下拉刷新',
            desc: '在页面顶部下拉触发同步',
            value: s.pullToRefresh,
            onChanged: (v) => upd(pullToRefresh: v),
          ),
          _Divider(),
          _Switch(
            icon: Icons.fullscreen_rounded,
            title: '点空白处沉浸',
            desc: '在课表空白处点一下，隐藏状态栏、顶栏和底栏，'
                '课表占满整屏；再点一下恢复。',
            value: s.immersiveOnTap,
            onChanged: (v) => upd(immersiveOnTap: v),
          ),
          _Divider(),
          _Slider(
            icon: Icons.speed_rounded,
            title: '横滑切换阈值',
            desc: '滑动多快才翻页，调高更不容易误触',
            value: s.swipeThreshold,
            min: 80,
            max: 600,
            divisions: 26,
            display: s.swipeThreshold.toStringAsFixed(0),
            onChanged: (v) => upd(swipeThreshold: v),
          ),
        ]),

        // ── 触感 ──
        const SizedBox(height: 20),
        const _Label('触感'),
        _Card(children: [
          _Switch(
            icon: Icons.vibration_rounded,
            title: '震动反馈',
            desc: '操作时给轻微触感，关掉更省电',
            value: s.hapticFeedback,
            onChanged: (v) => upd(hapticFeedback: v),
          ),
          if (s.hapticFeedback) ...[
            _Divider(),
            _Slider(
              icon: Icons.graphic_eq_rounded,
              title: '震动强度',
              desc: '无级调节，0% 最轻、100% 最强',
              value: s.hapticIntensity,
              min: 0,
              max: 1,
              divisions: 20,
              display: '${(s.hapticIntensity * 100).toStringAsFixed(0)}%',
              onChanged: (v) => upd(hapticIntensity: v),
            ),
          ],
        ]),

        // ── 动效 ──
        const SizedBox(height: 20),
        const _Label('动效'),
        _Card(children: [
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
          _Divider(),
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
        ]),

        // ── 玻璃质感 ──
        const SizedBox(height: 22),
        const _Label('玻璃质感'),
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 10),
          child: Text(
            '底栏与弹窗的毛玻璃材质。边缘高光模拟玻璃厚度，'
            '桌面端自动降级为半透明。',
            style: AppTheme.caption.copyWith(
              fontSize: 10.5,
              height: 1.6,
              color: AppTheme.textTertiary,
            ),
          ),
        ),
        // 实时预览：在渐变背景上放一块玻璃，直接看效果
        if (s.glassEffect) ...[
          const _GlassPreview(),
          const SizedBox(height: 12),
        ],
        _Card(children: [
          _Switch(
            icon: Icons.blur_on_rounded,
            title: '液态玻璃',
            desc: '底栏与弹窗使用毛玻璃背景',
            value: s.glassEffect,
            onChanged: (v) => upd(glassEffect: v),
          ),
          if (s.glassEffect) ...[
            Divider(
                height: 1,
                thickness: 0.5,
                indent: 48,
                endIndent: 16,
                color: AppTheme.outline),
            _Slider(
              icon: Icons.blur_linear_rounded,
              title: '模糊强度',
              desc: '数值越大越朦胧',
              value: s.glassBlur,
              min: 4,
              max: 40,
              divisions: 18,
              display: s.glassBlur.toStringAsFixed(0),
              onChanged: (v) => upd(glassBlur: v),
            ),
            Divider(
                height: 1,
                thickness: 0.5,
                indent: 48,
                endIndent: 16,
                color: AppTheme.outline),
            _Slider(
              icon: Icons.opacity_rounded,
              title: '玻璃透明度',
              desc: '越低越透',
              value: s.glassOpacity,
              min: 0.3,
              max: 1.0,
              divisions: 14,
              display: '${(s.glassOpacity * 100).toStringAsFixed(0)}%',
              onChanged: (v) => upd(glassOpacity: v),
            ),
          ],
        ]),

        // ── 其他 ──
        const SizedBox(height: 20),
        const _Label('其他'),
        _Card(children: [
          _Switch(
            icon: Icons.linear_scale_rounded,
            title: '显示滚动条',
            desc: '长列表右侧显示位置指示',
            value: s.showScrollIndicator,
            onChanged: (v) => upd(showScrollIndicator: v),
          ),
        ]),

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
              Icon(Icons.info_outline_rounded,
                  size: 15, color: AppTheme.textTertiary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '震动与玻璃效果依赖设备能力。'
                  '部分机型不支持可调节震动强度，玻璃效果在低端机上可能掉帧。',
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

// ── 复用组件 ────────────────────────────────────────────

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
                          horizontal: 9, vertical: 6),
                      decoration: BoxDecoration(
                        color: value == o.key
                            ? AppTheme.accent
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        o.label,
                        style: TextStyle(
                          fontSize: 11,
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

/// 玻璃效果预览。
///
/// 用彩色圆点做背景，上面盖一块玻璃——能直观看出模糊强度和透明度。
class _GlassPreview extends StatelessWidget {
  const _GlassPreview();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: 96,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 背景：几个彩色圆点，用来体现模糊
            DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainer,
              ),
              child: CustomPaint(painter: _DotBgPainter()),
            ),
            // 玻璃层
            Positioned(
              left: 14,
              right: 14,
              top: 14,
              bottom: 14,
              child: GlassContainer(
                enabled: true,
                blur: state.glassBlur,
                opacity: state.glassOpacity,
                borderRadius: BorderRadius.circular(12),
                child: Center(
                  child: Text(
                    '玻璃预览',
                    style: AppTheme.caption.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DotBgPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final dots = [
      (0.15, 0.3, 22.0, AppTheme.accent),
      (0.42, 0.72, 18.0, AppTheme.success),
      (0.68, 0.28, 24.0, AppTheme.warning),
      (0.88, 0.66, 16.0, AppTheme.danger),
    ];
    for (final (dx, dy, r, c) in dots) {
      canvas.drawCircle(
        Offset(size.width * dx, size.height * dy),
        r,
        Paint()..color = c.withValues(alpha: 0.75),
      );
    }
  }

  @override
  bool shouldRepaint(_DotBgPainter old) => false;
}
