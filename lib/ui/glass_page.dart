/// 玻璃质感设置二级页。
///
/// ## 为什么单独一页
///
/// 玻璃效果是**外观**——它决定界面看起来什么样，不是「点一下会发生什么」。
/// 之前放在「设置 → 外观 → 手势与动效」里，找的时候先要猜它归哪类，
/// 猜错就得点进去再退出来。
///
/// 但直接塞进「外观」一级卡片也不合适：一张卡里三项设置（开关 +
/// 两根滑杆）加一块实时预览，会把主设置页撑得很长。所以做成二级页，
/// 和「主题」并列——两者都在决定视觉，都值得独立空间。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/glass.dart';

/// 打开玻璃质感设置页。
Future<void> showGlassPage(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const GlassPage()));
}

class GlassPage extends StatelessWidget {
  const GlassPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('玻璃质感'),
        titleTextStyle: AppTheme.titleLarge.copyWith(fontSize: 19),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: const _GlassBody(),
    );
  }
}

class _GlassBody extends StatelessWidget {
  const _GlassBody();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 12),
          child: Text(
            '底栏与弹窗使用的毛玻璃材质。边缘高光模拟玻璃厚度，'
            '桌面端自动降级为半透明。',
            style: AppTheme.caption.copyWith(
              fontSize: 11,
              height: 1.65,
              color: AppTheme.textTertiary,
            ),
          ),
        ),

        // 实时预览
        if (state.glassEffect) ...[
          const _GlassPreview(),
          const SizedBox(height: 14),
        ],

        _Card(
          children: [
            _Switch(
              icon: Icons.blur_on_rounded,
              title: '液态玻璃',
              desc: '底栏与弹窗使用毛玻璃背景',
              value: state.glassEffect,
              onChanged: (v) => state.updateInteraction(glassEffect: v),
            ),
            if (state.glassEffect) ...[
              const _Divider(),
              _Slider(
                icon: Icons.blur_linear_rounded,
                title: '模糊强度',
                desc: '数值越大越朦胧',
                value: state.glassBlur,
                min: 4,
                max: 40,
                divisions: 18,
                display: state.glassBlur.toStringAsFixed(0),
                onChanged: (v) => state.updateInteraction(glassBlur: v),
              ),
              const _Divider(),
              _Slider(
                icon: Icons.opacity_rounded,
                title: '不透明度',
                desc: '越低越透，能看见更多背景',
                value: state.glassOpacity,
                min: 0.3,
                max: 1.0,
                divisions: 14,
                display: '${(state.glassOpacity * 100).toStringAsFixed(0)}%',
                onChanged: (v) => state.updateInteraction(glassOpacity: v),
              ),
            ],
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
                  '玻璃效果依赖设备的实时模糊能力，低端机上可能掉帧；'
                  '桌面端默认降级为半透明，不启用实时模糊。',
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

/// 玻璃效果预览。
///
/// 背景用**柔和光斑 + 网格**，不是硬边圆点：
///
///   * 硬边圆点看不出模糊强度——边缘本来就是硬的，调 0 和调 40 几乎一样；
///   * 网格线在模糊后会从清晰变发虚，这才是判断模糊强弱的标尺；
///   * 上一版四个半径 16~24px 的实心圆挤在一起，右上和右下糊成一团。
class _GlassPreview extends StatelessWidget {
  const _GlassPreview();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: 104,
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainer,
              ),
              child: CustomPaint(painter: _PreviewBgPainter()),
            ),
            Positioned(
              left: 16,
              right: 16,
              top: 16,
              bottom: 16,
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

class _PreviewBgPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // 网格：22px 一格。作为「模糊到什么程度」的参照物。
    final grid = Paint()
      ..color = AppTheme.textPrimary.withValues(alpha: 0.09)
      ..strokeWidth = 1;
    const step = 22.0;
    for (var x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    // 光斑：半径 34~46，径向渐变从实色淡出到透明。
    //
    // 位置刻意错开四个象限的边角，避免上一版那种「右上橙 + 右下粉
    // 挤在一起」的糊团。半径放大后单个光斑就占掉大半预览区，
    // 玻璃盖上去才有东西可透。
    final blobs = <(double, double, double, Color)>[
      (0.08, 0.30, 44.0, AppTheme.accent),
      (0.36, 0.88, 38.0, AppTheme.success),
      (0.64, 0.14, 40.0, AppTheme.warning),
      (0.94, 0.80, 46.0, AppTheme.danger),
    ];
    for (final (dx, dy, r, c) in blobs) {
      final center = Offset(size.width * dx, size.height * dy);
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [c.withValues(alpha: 0.52), c.withValues(alpha: 0.0)],
          ).createShader(Rect.fromCircle(center: center, radius: r)),
      );
    }
  }

  @override
  bool shouldRepaint(_PreviewBgPainter old) => false;
}

// ── 复用组件（与设置页同款，各页私有是既有约定）─────────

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
