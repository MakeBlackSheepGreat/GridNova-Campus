part of 'update_page.dart';

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.updates, this.preference});

  final AppUpdateController? updates;
  final UpdateSourcePreference? preference;

  @override
  Widget build(BuildContext context) {
    final current = updates?.latestRelease;
    final available = updates?.isUpdateAvailable == true && current != null;
    final sourceLabel = available
        ? '本次使用 ${current.source.label}'
        : preference == null || preference == UpdateSourcePreference.auto
        ? '更新源：自动选择'
        : '偏好：${preference!.label}';
    return ThemePageCard(
      padding: const EdgeInsets.all(18),
      children: [
        Row(
          children: [
            const SettingsIconBadge(
              icon: Icons.system_update_alt_rounded,
              size: 50,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('格新校园', style: AppTheme.title.copyWith(fontSize: 17)),
                  const SizedBox(height: 4),
                  Text(
                    '当前版本 ${AppVersion.full}',
                    style: AppTheme.caption.copyWith(
                      fontSize: 12.5,
                      height: 1.45,
                      color: AppTheme.textSecondary.withValues(alpha: 0.78),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    sourceLabel,
                    style: AppTheme.caption.copyWith(
                      fontSize: 12.5,
                      height: 1.45,
                      color: AppTheme.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 更新内容：长文本默认折叠，避免内嵌滚动与列表滚动互相抢手势。
class _NotesCard extends StatefulWidget {
  const _NotesCard({required this.release});

  final ReleaseInfo release;

  @override
  State<_NotesCard> createState() => _NotesCardState();
}

class _NotesCardState extends State<_NotesCard> {
  static const int _collapsedLines = 8;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final notes = _plainNotes(widget.release.notes);
    final date = widget.release.publishedAt?.toLocal();
    final meta =
        '${widget.release.tagName}${date == null ? '' : ' · ${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}'} · 来自 ${widget.release.source.label}';
    final toggleable = notes.length > 320;
    return ThemePageCard(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.release.title,
                style: AppTheme.body.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                meta,
                style: AppTheme.caption.copyWith(
                  fontSize: 12.5,
                  height: 1.45,
                  color: AppTheme.textSecondary.withValues(alpha: 0.78),
                ),
              ),
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                SelectableText(
                  notes,
                  maxLines: _expanded ? null : _collapsedLines,
                  style: AppTheme.caption.copyWith(fontSize: 12.5, height: 1.6),
                ),
                if (toggleable)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => setState(() => _expanded = !_expanded),
                      child: Text(_expanded ? '收起' : '展开全文'),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _DecisionCard extends StatelessWidget {
  const _DecisionCard({required this.decision});

  final RegionDecision decision;

  @override
  Widget build(BuildContext context) {
    final reasons = decision.reasons;
    return ThemePageCard(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.travel_explore_rounded,
                    size: 17,
                    color: AppTheme.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${decision.manual ? '手动指定' : '自动判定'}：${decision.source.label}',
                      style: AppTheme.body.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (final reason in reasons)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 7),
                        child: Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            color: AppTheme.textTertiary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          reason,
                          style: AppTheme.caption.copyWith(
                            fontSize: 12.5,
                            height: 1.45,
                            color: AppTheme.textSecondary.withValues(
                              alpha: 0.78,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SourcePicker extends StatelessWidget {
  const _SourcePicker({required this.value, required this.onSelected});

  final UpdateSourcePreference value;
  final ValueChanged<UpdateSourcePreference> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SettingsTile(
          icon: Icons.cloud_sync_outlined,
          title: '更新源',
          subtitle: '自动模式优先把中国网络环境的用户交给 AtomGit；国际网络环境使用 GitHub。切换后请重新检查。',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(70, 8, 16, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in UpdateSourcePreference.values)
                  _selectChip(
                    context,
                    label: item.label,
                    selected: item == value,
                    onTap: () => onSelected(item),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 主操作按钮；[loading] 为真时原位显示进度并禁用点击。
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: loading ? null : onPressed,
        icon: loading
            ? const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              )
            : Icon(icon, size: 19),
        label: Text(label),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kCardRadius),
          ),
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(kCardRadius),
        border: Border.all(
          color: color.withValues(alpha: 0.30),
          strokeAlign: BorderSide.strokeAlignInside,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 19, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: AppTheme.body.copyWith(fontSize: 13, height: 1.55),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return ThemePageCard(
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
                text,
                style: AppTheme.caption.copyWith(
                  fontSize: 12.5,
                  height: 1.6,
                  color: AppTheme.textSecondary.withValues(alpha: 0.78),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 选择器 chip：转发共用实现 [ThemePageSelectChip]（高 kChipHeight、圆角 kDecorRadius、
/// 文字双轴居中、左右 14 / 上下 8）。保留这个薄封装是为了不动调用点。
Widget _selectChip(
  BuildContext context, {
  required String label,
  required bool selected,
  required VoidCallback onTap,
}) => ThemePageSelectChip(label: label, selected: selected, onTap: onTap);

String _plainNotes(String raw) {
  return raw
      .replaceAll(RegExp(r'<!--[\s\S]*?-->'), '')
      .replaceAll(RegExp(r'^#{1,6}\s*', multiLine: true), '')
      .replaceAll('**', '')
      .replaceAll('`', '')
      .trim();
}

String _formatBytes(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '$bytes B';
}
