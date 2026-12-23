/// 通用空状态 / 引导页。
library;

import 'package:flutter/material.dart';

import '../theme.dart';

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
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppTheme.outline),
              ),
              child: Icon(icon, size: 32, color: AppTheme.textTertiary),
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 24, 6, 12),
      child: Row(
        children: [
          Text(
            text,
            style: AppTheme.caption.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.1,
              color: AppTheme.textSecondary.withValues(alpha: 0.78),
            ),
          ),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: dense ? 5 : 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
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
