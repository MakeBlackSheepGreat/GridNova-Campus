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
import 'widgets/settings_kit.dart';
import 'widgets/theme_page_kit.dart';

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
    return ThemePageScaffold(
      title: '关于格新校园',
      body: ThemePageListView(
        children: [
          const ThemePageSectionLabel('关于'),
          ThemePageCard(
            children: [
              SettingsTile(
                icon: Icons.info_outline_rounded,
                title: '版本',
                subtitle: AppVersion.full,
              ),
              const SettingsDivider(),
              const PluginSettingsEntries(
                section: 'about',
                trailingDivider: true,
              ),
              SettingsTile(
                icon: Icons.autorenew_rounded,
                title: '自动检查更新',
                subtitle: updateSubtitle,
                trailing: Switch.adaptive(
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
              ),
              const SettingsDivider(),
              SettingsTile(
                icon: Icons.star_outline_rounded,
                title: '给格新校园点个 star',
                subtitle: RepoLinks.hostLabel(),
                trailing: const _OpenInNewIcon(),
                onTap: () => _openLink(context, RepoLinks.repoUrl()),
              ),
              const SettingsDivider(),
              SettingsTile(
                icon: Icons.description_outlined,
                title: '开源许可',
                subtitle: '第三方依赖与许可证清单',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const OssCreditsPage(),
                  ),
                ),
              ),
            ],
          ),
          const ThemePageSectionLabel('作者与社区'),
          ThemePageCard(
            children: [
              SettingsTile(
                icon: Icons.person_outline_rounded,
                title: '作者',
                subtitle: _kAuthor,
              ),
              const SettingsDivider(),
              SettingsTile(
                icon: Icons.link_rounded,
                title: '项目主页',
                subtitle: RepoLinks.hostLabel(),
                trailing: const _OpenInNewIcon(),
                onTap: () => _openLink(context, RepoLinks.repoUrl()),
              ),
              const SettingsDivider(),
              SettingsTile(
                icon: Icons.bug_report_outlined,
                title: '问题反馈',
                subtitle: '${RepoLinks.hostLabel()} Issues',
                trailing: const _OpenInNewIcon(),
                onTap: () => _openLink(context, RepoLinks.issuesUrl()),
              ),
              const SettingsDivider(),
              const SettingsTile(
                icon: Icons.volunteer_activism_outlined,
                title: '特别鸣谢',
                subtitle: '年少血热 · 旧梦 · 风吹雨 · 玉',
              ),
            ],
          ),
          const SizedBox(height: 22),
          ThemePageCard(
            padding: const EdgeInsets.all(16),
            children: [
              Column(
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
                      height: 1.45,
                      color: AppTheme.textSecondary.withValues(alpha: 0.78),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '本机累计打开 ${state.openCount} 次 · 完全本地运行 · 免费无广告',
                    textAlign: TextAlign.center,
                    style: AppTheme.caption.copyWith(
                      fontSize: 12.5,
                      height: 1.45,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 外链行右侧的统一图标，避免每行各写一份尺寸与颜色。
class _OpenInNewIcon extends StatelessWidget {
  const _OpenInNewIcon();

  @override
  Widget build(BuildContext context) =>
      Icon(Icons.open_in_new_rounded, size: 20, color: AppTheme.textTertiary);
}
