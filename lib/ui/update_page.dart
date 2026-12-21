/// 检查更新与自动更新页面。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_version.dart';
import '../update/update_controller.dart';
import '../update/update_models.dart';
import '../update/region_resolver.dart';
import 'state/app_state.dart';
import 'theme.dart';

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
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('检查更新'),
        titleTextStyle: AppTheme.titleLarge.copyWith(fontSize: 19),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: const _UpdateBody(),
    );
  }
}

class _UpdateBody extends StatelessWidget {
  const _UpdateBody();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final updates = state.updates;
    if (updates == null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          _HeroCard(updates: null),
          const SizedBox(height: 16),
          Text(
            '当前运行环境未启用更新服务。请使用正式构建检查新版本。',
            style: AppTheme.caption.copyWith(fontSize: 12, height: 1.6),
          ),
        ],
      );
    }
    final settings = state.settings;
    final preference = UpdateSourcePreference.fromStorage(
      settings.updateSource,
    );

    return ListenableBuilder(
      listenable: updates,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            _HeroCard(updates: updates, preference: preference),
            const SizedBox(height: 14),
            _buildActionArea(context, state, updates, preference),
            if (updates.latestRelease != null && updates.isUpdateAvailable) ...[
              const SizedBox(height: 20),
              const _Label('更新内容'),
              _NotesCard(release: updates.latestRelease!),
            ],
            const SizedBox(height: 20),
            const _Label('更新偏好'),
            _Card(
              children: [
                _SwitchRow(
                  icon: Icons.autorenew_rounded,
                  title: '启动时自动检查更新',
                  desc: updates.device?.isDebug == true
                      ? '开发构建不会自动联网检查；正式构建在解锁后静默检查一次。'
                      : '解锁后延迟 4 秒检查一次，不阻塞启动与课表同步。',
                  value: settings.autoCheckUpdates,
                  onChanged: (value) =>
                      _savePreference(context, state, autoCheckUpdates: value),
                ),
                const _Divider(),
                _SourcePicker(
                  value: preference,
                  onSelected: (value) => _selectSource(context, state, value),
                ),
              ],
            ),
            if (updates.decision != null) ...[
              const SizedBox(height: 20),
              const _Label('本次更新源判定'),
              _DecisionCard(decision: updates.decision!),
            ],
            const SizedBox(height: 20),
            _NoticeCard(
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
        return const _BusyButton(label: '正在检查更新…');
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
                style: AppTheme.caption.copyWith(fontSize: 11, height: 1.55),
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
        return _Card(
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
                      const SizedBox(width: 10),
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
                    style: AppTheme.caption.copyWith(fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        );
      case UpdatePhase.installing:
        return const _BusyButton(label: '正在打开系统安装程序…');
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
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) _toast(context, '打不开浏览器，地址：$fallback');
    } catch (_) {
      if (context.mounted) _toast(context, '打不开浏览器，地址：$fallback');
    }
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
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.accent.withValues(alpha: 0.26)),
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: AppTheme.accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(
              Icons.system_update_alt_rounded,
              color: AppTheme.accent,
              size: 26,
            ),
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
                  style: AppTheme.caption.copyWith(fontSize: 12),
                ),
                const SizedBox(height: 6),
                Text(
                  sourceLabel,
                  style: AppTheme.caption.copyWith(
                    fontSize: 11,
                    color: AppTheme.accent,
                    fontWeight: FontWeight.w600,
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

class _NotesCard extends StatelessWidget {
  const _NotesCard({required this.release});

  final ReleaseInfo release;

  @override
  Widget build(BuildContext context) {
    final notes = _plainNotes(release.notes);
    final date = release.publishedAt?.toLocal();
    return _Card(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                release.title,
                style: AppTheme.body.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                '${release.tagName}${date == null ? '' : ' · ${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}'} · 来自 ${release.source.label}',
                style: AppTheme.caption.copyWith(fontSize: 10.5),
              ),
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 300),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      notes,
                      style: AppTheme.caption.copyWith(
                        fontSize: 11.5,
                        height: 1.65,
                      ),
                    ),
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
    return _Card(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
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
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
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
                        padding: const EdgeInsets.only(top: 6),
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
                            fontSize: 11,
                            height: 1.55,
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.cloud_sync_outlined,
                size: 19,
                color: AppTheme.textSecondary,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Text('更新源', style: AppTheme.body.copyWith(fontSize: 14)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 32),
            child: Text(
              '自动模式优先把中国网络环境的用户交给 AtomGit；国际网络环境使用 GitHub。切换后请重新检查。',
              style: AppTheme.caption.copyWith(fontSize: 10.5, height: 1.5),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(left: 32),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in UpdateSourcePreference.values)
                  ChoiceChip(
                    label: Text(
                      item.label,
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: item == value,
                    onSelected: (_) => onSelected(item),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 19),
        label: Text(label),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

class _BusyButton extends StatelessWidget {
  const _BusyButton({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: null,
        icon: const SizedBox(
          width: 17,
          height: 17,
          child: CircularProgressIndicator(strokeWidth: 2.2),
        ),
        label: Text(label),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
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
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
    return Container(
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
              text,
              style: AppTheme.caption.copyWith(
                fontSize: 11,
                height: 1.6,
                color: AppTheme.textTertiary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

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

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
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
