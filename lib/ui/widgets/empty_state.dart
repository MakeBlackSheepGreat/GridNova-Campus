/// 通用空状态 / 引导页。
library;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'theme_page_kit.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.secondaryLabel,
    this.onSecondary,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        // HomePage uses a floating tab bar. Reserve extra scroll extent so the
        // last action can be brought fully above it, especially in landscape
        // or with system text scaling enabled.
        padding: const EdgeInsets.fromLTRB(36, 32, 36, 112),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 图标板：G20 + 一层装饰（底部描边压内侧）+ 图标严格居中。
            // 之前 22 圆角配居中描边，圆角处就是一道半像素毛边——用户说的
            // 「图标圆角有锯齿」正是这里。
            SizedBox(
              width: 72,
              height: 72,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(kCardRadius),
                  border: Border.fromBorderSide(
                    BorderSide(
                      color: AppTheme.outline,
                      width: 1,
                      strokeAlign: BorderSide.strokeAlignInside,
                    ),
                  ),
                ),
                child: Center(
                  child: Icon(icon, size: 32, color: AppTheme.textTertiary),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              title,
              style: AppTheme.title.copyWith(fontSize: 18),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTheme.caption.copyWith(height: 1.7),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 28),
              SizedBox(
                width: 220,
                child: FilledButton(
                  onPressed: onAction,
                  child: Text(actionLabel!),
                ),
              ),
              if (secondaryLabel != null) ...[
                const SizedBox(height: 12),
                TextButton(
                  onPressed: onSecondary,
                  child: Text(secondaryLabel!),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// 小节标题。
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    // 统一转发主题页同款分组标题：色源改为 colorScheme.onSurfaceVariant，
    // trailing 间距固定 12，避免这里用 Spacer、主题页用 Expanded 的两套布局。
    return ThemePageSectionLabel(text, trailing: trailing);
  }
}

/// 信息行。
class InfoRow extends StatelessWidget {
  const InfoRow({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.valueColor,
    this.dense = false,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData? icon;
  final Color? valueColor;
  final bool dense;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // 水波圆角取同心内圆角（SheetInfoBlock 内缩 14），不再是随手写的 6。
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(concentricRadius(14)),
      child: Padding(
        // 上下等距：之前 5/8 会让行看起来偏上或偏下。
        padding: EdgeInsets.symmetric(vertical: dense ? 6 : 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: AppTheme.textTertiary),
              const SizedBox(width: 10),
            ],
            SizedBox(
              width: 78,
              child: Text(
                label,
                style: AppTheme.caption.copyWith(color: AppTheme.textTertiary),
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: AppTheme.body.copyWith(
                  fontSize: 13.5,
                  color: valueColor ?? AppTheme.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
