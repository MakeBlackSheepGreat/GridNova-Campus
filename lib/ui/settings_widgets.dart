part of 'settings_page.dart';

// ─────────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // 玻璃模式：整组设置项变成毛玻璃材质。
    return GlassCard(
      radius: 22,
      padding: EdgeInsets.zero,
      child: Column(children: children),
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      indent: 68,
      endIndent: 18,
      color: AppTheme.outline.withValues(alpha: 0.55),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    // 保留给「当前周 / 恢复自动」这类右侧附加控件用；目前没有调用点，
    // 但删掉会让下次要加时又得改一遍组件签名。
    // ignore: unused_element_parameter
    this.trailing,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        // 与 _Divider 的 16 indent 对齐，卡片内所有行共用同一套内边距。
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            SettingsIconBadge(icon: icon, danger: danger),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    // 窄屏 + 大字号时允许标题换行，不截断。
                    softWrap: true,
                    style: AppTheme.body.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      height: 1.35,
                      color: danger ? AppTheme.danger : AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    // 不再限制 2 行：副标题本来就长，限制行数会把关键信息
                    // （绑定方式、同步状态）截掉，反而更难读。
                    softWrap: true,
                    style: AppTheme.caption.copyWith(
                      fontSize: 12.5,
                      height: 1.45,
                      color: AppTheme.textSecondary.withValues(alpha: 0.78),
                    ),
                  ),
                ],
              ),
            ),
            ?trailing,
            if (onTap != null && trailing == null)
              Icon(
                Icons.chevron_right_rounded,
                size: 24,
                color: AppTheme.textTertiary,
              ),
          ],
        ),
      ),
    );
  }
}
