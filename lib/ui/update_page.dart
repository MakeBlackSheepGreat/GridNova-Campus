/// 检查更新与自动更新页面。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/app_version.dart';
import '../plugins/browser/link_opener.dart';
import '../update/update_controller.dart';
import '../update/update_models.dart';
import '../update/region_resolver.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/settings_kit.dart';
import 'widgets/theme_page_kit.dart';
part 'update_widgets.dart';

/// 打开「检查更新」页。
Future<void> showUpdatePage(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const UpdatePage()));
}

class UpdatePage extends StatelessWidget {
  const UpdatePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ThemePageScaffold(title: '检查更新', body: _UpdateBody());
  }
}

class _UpdateBody extends StatelessWidget {
  const _UpdateBody();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final updates = state.updates;
    final settings = state.settings;
    final preference = UpdateSourcePreference.fromStorage(
      settings.updateSource,
    );
    if (updates == null) {
      return ThemePageListView(
        children: [
          _HeroCard(updates: null, preference: preference),
          const SizedBox(height: 14),
          ThemePageCard(
            padding: const EdgeInsets.all(16),
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '当前运行环境未启用更新服务。请使用正式构建检查新版本。',
                    style: AppTheme.caption.copyWith(
                      fontSize: 12.5,
                      height: 1.45,
                      color: AppTheme.textSecondary.withValues(alpha: 0.78),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => _openSourcePage(context, preference),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: const Text('前往发行版页面'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      );
    }

    return ListenableBuilder(
      listenable: updates,
      builder: (context, _) {
        return ThemePageListView(
          children: [
            _HeroCard(updates: updates, preference: preference),
            const SizedBox(height: 14),
            _buildActionArea(context, state, updates, preference),
            if (updates.latestRelease != null && updates.isUpdateAvailable) ...[
              const ThemePageSectionLabel('更新内容'),
              _NotesCard(release: updates.latestRelease!),
            ],
            const ThemePageSectionLabel('更新偏好'),
            ThemePageCard(
              children: [
                SettingsTile(
                  icon: Icons.autorenew_rounded,
                  title: '启动时自动检查更新',
                  subtitle: updates.device?.isDebug == true
                      ? '开发构建不会自动联网检查；正式构建在解锁后静默检查一次。'
                      : '解锁后延迟 4 秒检查一次，不阻塞启动与课表同步。',
                  trailing: Switch(
                    value: settings.autoCheckUpdates,
                    onChanged: (value) => _savePreference(
                      context,
                      state,
                      autoCheckUpdates: value,
                    ),
                  ),
                ),
                const SettingsDivider(),
                _SourcePicker(
                  value: preference,
                  onSelected: (value) => _selectSource(context, state, value),
                ),
              ],
            ),
            if (updates.decision != null) ...[
              const ThemePageSectionLabel('本次更新源判定'),
              _DecisionCard(decision: updates.decision!),
            ],
            const SizedBox(height: 8),
            const ThemePageNoteCard(
              height: 1.6,
              text:
                  '更新检查只读取 AtomGit / GitHub 上公开的发行版信息，不会上传课表、账号或使用数据。'
                  '自动模式结合系统语言、时区与两个更新源的可达性综合选择；结果不合适时可在上方手动指定。\n\n'
                  'Android 正式版可在应用内下载并交给系统安装程序确认；iOS 为未签名包，桌面端提供对应发行版页面。'
                  '开发构建只检查版本，不会自动下载安装。',
            ),
          ],
        );
      },
    );
  }

  Widget _buildActionArea(
    BuildContext context,
    AppState state,
    AppUpdateController updates,
    UpdateSourcePreference preference,
  ) {
    switch (updates.phase) {
      case UpdatePhase.idle:
        return _ActionButton(
          icon: Icons.search_rounded,
          label: '检查新版本',
          onPressed: () => _check(context, updates, preference),
        );
      case UpdatePhase.checking:
        return const _ActionButton(
          icon: Icons.hourglass_top_rounded,
          label: '正在检查更新…',
          onPressed: null,
          loading: true,
        );
      case UpdatePhase.upToDate:
        return Column(
          children: [
            _StatusBanner(
              icon: Icons.verified_rounded,
              color: AppTheme.success,
              text: '当前已是最新版本 · ${AppVersion.full}',
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _check(context, updates, preference),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('再次检查'),
            ),
          ],
        );
      case UpdatePhase.available:
        final release = updates.latestRelease!;
        return Column(
          children: [
            _StatusBanner(
              icon: Icons.new_releases_rounded,
              color: AppTheme.accent,
              text: '发现新版本 v${release.version}，当前为 ${AppVersion.display}',
            ),
            const SizedBox(height: 12),
            _ActionButton(
              icon: updates.canInstallInApp
                  ? Icons.system_update_alt_rounded
                  : Icons.open_in_new_rounded,
              label: updates.canInstallInApp
                  ? '下载并安装 v${release.version}'
                  : '前往 ${release.source.label} 下载',
              onPressed: () => updates.canInstallInApp
                  ? updates.downloadUpdate()
                  : _openRelease(context, release),
            ),
            if (!updates.canInstallInApp) ...[
              const SizedBox(height: 8),
              Text(
                updates.device?.isDebug == true
                    ? '调试构建的包名/签名与正式包不同，请前往发行版页面下载正式安装包。'
                    : '当前平台由系统或商店管理安装，已在浏览器中打开发行版页面。',
                style: AppTheme.caption.copyWith(
                  fontSize: 12.5,
                  height: 1.45,
                  color: AppTheme.textSecondary.withValues(alpha: 0.78),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        );
      case UpdatePhase.downloading:
        final percent = updates.progress == null
            ? null
            : '${(updates.progress! * 100).round()}%';
        final amount = _formatBytes(updates.receivedBytes);
        final total = updates.totalBytes == null
            ? ''
            : ' / ${_formatBytes(updates.totalBytes!)}';
        return ThemePageCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.downloading_rounded,
                        color: AppTheme.accent,
                        size: 20,
                      ),
                      const SizedBox(width: kIconTextGap),
                      Expanded(
                        child: Text(
                          '正在下载更新${percent == null ? '' : ' · $percent'}',
                          style: AppTheme.body.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LinearProgressIndicator(value: updates.progress),
                  const SizedBox(height: 8),
                  Text(
                    '$amount$total · 下载完成后会校验文件完整性',
                    style: AppTheme.caption.copyWith(
                      fontSize: 12.5,
                      height: 1.45,
                      color: AppTheme.textSecondary.withValues(alpha: 0.78),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      case UpdatePhase.installing:
        return const _ActionButton(
          icon: Icons.hourglass_top_rounded,
          label: '正在打开系统安装程序…',
          onPressed: null,
          loading: true,
        );
      case UpdatePhase.readyToInstall:
        return Column(
          children: [
            _StatusBanner(
              icon: updates.needsInstallPermission
                  ? Icons.admin_panel_settings_outlined
                  : Icons.check_circle_outline_rounded,
              color: updates.needsInstallPermission
                  ? AppTheme.warning
                  : AppTheme.success,
              text:
                  updates.message ??
                  (updates.needsInstallPermission
                      ? '请允许安装未知来源应用，返回后继续安装'
                      : '下载校验完成，可以安装更新'),
            ),
            const SizedBox(height: 12),
            _ActionButton(
              icon: Icons.install_mobile_rounded,
              label: updates.needsInstallPermission ? '继续安装' : '重新打开安装界面',
              onPressed: updates.installDownloaded,
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => _openRelease(context, updates.latestRelease!),
              child: const Text('打开发行版页面'),
            ),
          ],
        );
      case UpdatePhase.error:
        return Column(
          children: [
            _StatusBanner(
              icon: Icons.error_outline_rounded,
              color: AppTheme.danger,
              text: updates.errorMessage ?? '检查更新失败，请稍后重试',
            ),
            const SizedBox(height: 12),
            _ActionButton(
              icon: Icons.refresh_rounded,
              label: '重试',
              onPressed: () => _check(context, updates, preference),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => _openSourcePage(context, preference),
              child: const Text('干脆去发行版页面看看'),
            ),
          ],
        );
    }
  }

  Future<void> _check(
    BuildContext context,
    AppUpdateController updates,
    UpdateSourcePreference preference,
  ) async {
    HapticFeedback.selectionClick();
    await updates.check(preference: preference);
  }

  Future<void> _savePreference(
    BuildContext context,
    AppState state, {
    bool? autoCheckUpdates,
    String? updateSource,
  }) async {
    final ok = await state.updateUpdatePreferences(
      autoCheckUpdates: autoCheckUpdates,
      updateSource: updateSource,
    );
    if (!ok && context.mounted) {
      _toast(context, '保存更新偏好失败，请重试');
    }
  }

  Future<void> _selectSource(
    BuildContext context,
    AppState state,
    UpdateSourcePreference value,
  ) async {
    if (UpdateSourcePreference.fromStorage(state.settings.updateSource) ==
        value) {
      return;
    }
    final updates = state.updates;
    if (updates != null && updates.isBusy) {
      _toast(context, '请等待当前下载或安装操作完成');
      return;
    }
    final ok = await state.updateUpdatePreferences(
      updateSource: value.storageName,
    );
    if (!context.mounted) return;
    if (!ok) {
      _toast(context, '保存更新源偏好失败，请重试');
      return;
    }
    updates?.reset();
  }

  Future<void> _openRelease(BuildContext context, ReleaseInfo release) async {
    await _launch(
      context,
      release.pageUrl,
      fallback: release.source.releasesUrl,
    );
  }

  Future<void> _openSourcePage(
    BuildContext context,
    UpdateSourcePreference preference,
  ) async {
    final source = preference == UpdateSourcePreference.atomgit
        ? UpdateSource.atomgit
        : UpdateSource.github;
    await _launch(
      context,
      Uri.parse(source.releasesUrl),
      fallback: source.releasesUrl,
    );
  }

  Future<void> _launch(
    BuildContext context,
    Uri uri, {
    required String fallback,
  }) async {
    final ok = await BrowserLinkLauncher.open(context, uri);
    if (!ok && context.mounted) _toast(context, '打不开浏览器，地址：$fallback');
  }

  static void _toast(BuildContext context, String message) {
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
      );
  }
}
