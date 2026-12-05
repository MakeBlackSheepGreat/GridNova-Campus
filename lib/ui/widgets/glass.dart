/// 液态玻璃效果。
///
/// 用 BackdropFilter 把下层的背景模糊后透出来，模拟 iOS / macOS 的
/// 半透明材质。关闭时直接返回不透明容器，没有任何性能开销。
///
/// 两个使用场景：
///   - 底栏（NavigationBar 的容器）
///   - 底部弹窗（showModalBottomSheet 的内容容器）
library;

import 'dart:io' show Platform;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';

/// 玻璃容器。
///
/// [enabled] 为 false 时退化成普通不透明容器。
class GlassContainer extends StatelessWidget {
  const GlassContainer({
    super.key,
    required this.child,
    required this.enabled,
    this.blur = 18,
    this.opacity = 0.72,
    this.borderRadius,
    this.border,
  });

  final Widget child;
  final bool enabled;
  final double blur;
  final double opacity;
  final BorderRadius? borderRadius;
  final Border? border;

  /// 桌面平台是否可用 BackdropFilter。
  ///
  /// Windows / Linux 上 BackdropFilter 走的是 CPU 路径，
  /// 每帧要对整个背景做一次高斯模糊。底栏常驻时这个开销
  /// 会累积成持续掉帧，长时间运行后 Impeller 还可能崩。
  ///
  /// 所以桌面端直接降级成「半透明无模糊」——视觉上接近，
  /// 但没有模糊的算力代价。
  static bool get _blurSupported {
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
  }

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.zero;
    // 玻璃底色：用 surface 叠上透明度，让下层模糊透出来
    final tint = AppTheme.surface.withValues(alpha: opacity);

    if (!enabled) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: radius,
          border: border,
        ),
        child: child,
      );
    }

    // 桌面端：只做半透明，不做模糊
    if (!_blurSupported) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: tint,
          borderRadius: radius,
          border: border,
        ),
        child: child,
      );
    }

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tint,
            borderRadius: radius,
            border: border,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// 底部弹窗的玻璃外壳。
///
/// 统一弹窗的圆角、玻璃效果与安全区，避免每个 sheet 各写一套。
class GlassSheet extends StatelessWidget {
  const GlassSheet({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 10, 20, 28),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return GlassContainer(
      enabled: state.glassEffect,
      blur: state.glassBlur,
      opacity: state.glassOpacity,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      child: Padding(padding: padding, child: child),
    );
  }
}
