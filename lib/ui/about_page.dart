/// 关于二级页：聚合版本、检查更新、自动更新、项目主页、开源许可、作者与社区。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_version.dart';
import '../core/repo_links.dart';
import '../plugins/browser/link_opener.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/oss_credits.dart';
import 'widgets/plugin_slots.dart';

const String _kAuthor = 'LiteBlackSheep';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  Future<void> _openLink(BuildContext context, String url) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final ok = await BrowserLinkLauncher.open(context, Uri.parse(url));
    if (!ok) messenger?.showSnackBar(SnackBar(content: Text('打不开链接：$url')));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final settings = state.settings;
    final updateSubtitle = state.updates?.device?.isDebug == true
        ? '开发构建不会自动联网检查'
        : '启动应用后自动检查新版本';
    return Scaffold(
      appBar: AppBar(title: const Text('关于格新校园'), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
        children: [
          _AboutCard(
            children: [
              _AboutRow(
                title: '版本',
                trailing: Text(AppVersion.full, style: _trailingText(context)),
              ),
              const _AboutDivider(),
              const PluginSettingsEntries(
                section: 'about',
                trailingDivider: true,
              ),
              _AboutSwitchRow(
                title: '自动检查更新',
                subtitle: updateSubtitle,
                value: settings.autoCheckUpdates,
                onChanged: (value) async {
                  final ok = await state.updateUpdatePreferences(
                    autoCheckUpdates: value,
                  );
                  if (!ok && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('更新偏好保存失败，请稍后重试')),
                    );
                  }
                },
              ),
              const _AboutDivider(),
              _AboutRow(
                title: '给格新校园点个 star',
                trailing: const Icon(Icons.open_in_new_rounded, size: 20),
                onTap: () => _openLink(context, RepoLinks.repoUrl()),
              ),
              const _AboutDivider(),
              _AboutRow(
                title: '开源许可',
                trailing: const Icon(Icons.chevron_right_rounded, size: 24),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const OssCreditsPage(),
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 24, 6, 10),
            child: Text(
              '作者与社区',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
          _AboutCard(
            children: [
              const _AboutRow(title: _kAuthor),
              const _AboutDivider(),
              _AboutRow(
                title: '项目主页',
                subtitle: RepoLinks.hostLabel(),
                trailing: const Icon(Icons.open_in_new_rounded, size: 20),
                onTap: () => _openLink(context, RepoLinks.repoUrl()),
              ),
              const _AboutDivider(),
              _AboutRow(
                title: '问题反馈',
                subtitle: '${RepoLinks.hostLabel()} Issues',
                trailing: const Icon(Icons.open_in_new_rounded, size: 20),
                onTap: () => _openLink(context, RepoLinks.issuesUrl()),
              ),
              const _AboutDivider(),
              const _AboutRow(title: '特别鸣谢', subtitle: '年少血热 · 旧梦 · 风吹雨 · 玉'),
            ],
          ),
          const SizedBox(height: 28),
          Center(
            child: Column(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 28,
                  color: AppTheme.textTertiary,
                ),
                const SizedBox(height: 8),
                Text(
                  '万物皆插件，让每张课表都有更多可能。',
                  textAlign: TextAlign.center,
                  style: AppTheme.caption.copyWith(
                    fontSize: 12.5,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '本机累计打开 ${state.openCount} 次 · 完全本地运行 · 免费无广告',
                  textAlign: TextAlign.center,
                  style: AppTheme.caption.copyWith(
                    fontSize: 11,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static TextStyle _trailingText(BuildContext context) =>
      AppTheme.body.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: AppTheme.textSecondary,
      );
}

class _AboutCard extends StatelessWidget {
  const _AboutCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(
        context,
      ).colorScheme.surfaceContainerHigh.withValues(alpha: 0.88),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: AppTheme.outline.withValues(alpha: 0.45)),
      ),
      child: Column(children: children),
    );
  }
}

class _AboutDivider extends StatelessWidget {
  const _AboutDivider();
  @override
  Widget build(BuildContext context) => Divider(
    height: 1,
    indent: 18,
    endIndent: 18,
    color: AppTheme.outline.withValues(alpha: 0.45),
  );
}

class _AboutRow extends StatelessWidget {
  const _AboutRow({
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTheme.body.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textPrimary,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle!,
                    style: AppTheme.caption.copyWith(
                      fontSize: 12.5,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 12),
            IconTheme(
              data: IconThemeData(color: AppTheme.textTertiary),
              child: DefaultTextStyle.merge(
                style: AppTheme.caption.copyWith(color: AppTheme.textSecondary),
                child: trailing!,
              ),
            ),
          ],
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(onTap: onTap, child: content);
  }
}

class _AboutSwitchRow extends StatelessWidget {
  const _AboutSwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 10, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTheme.body.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: AppTheme.caption.copyWith(
                    fontSize: 12.5,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
