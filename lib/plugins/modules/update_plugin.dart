/// 应用更新大插件：在关于卡片中贡献更新状态入口。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_version.dart';
import '../../ui/state/app_state.dart';
import '../../ui/theme.dart';
import '../../ui/update_page.dart';
import '../../ui/widgets/settings_kit.dart';
import '../../update/update_controller.dart';
import '../../update/update_models.dart';
import '../contracts/update_contracts.dart';
import '../plugin_kernel.dart';
import '../ui_contracts.dart';

void installUpdatePlugin(PluginInstaller i) {
  i.contribute(
    Slots.settingsEntry,
    SettingsEntryContribution(
      id: 'update.entry',
      section: 'about',
      order: 10,
      builder: (_) => const UpdateSettingsEntry(),
    ),
  );
  i.registerCommand<Object?, bool>(
    UpdatePluginContract.autoCheckAllowed,
    (_) => i.option('autoCheck'),
  );
}

/// 「检查更新」入口：实时反映检查、下载和安装状态。
class UpdateSettingsEntry extends StatelessWidget {
  const UpdateSettingsEntry({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    final updates = state.updates;
    Widget buildTile(AppUpdateController? current) {
      final available = current?.isUpdateAvailable == true;
      return SettingsTile(
        icon: Icons.system_update_alt_rounded,
        title: available ? '发现新版本' : '检查更新',
        subtitle: _subtitle(state, current),
        trailing: available
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'NEW',
                  style: AppTheme.caption.copyWith(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.accent,
                  ),
                ),
              )
            : null,
        onTap: () => showUpdatePage(context),
      );
    }

    if (updates == null) return buildTile(null);
    return ListenableBuilder(
      listenable: updates,
      builder: (context, _) => buildTile(updates),
    );
  }

  String _subtitle(AppState state, AppUpdateController? updates) {
    if (updates == null) return '当前 ${AppVersion.display} · 检查新版本';
    final preference = UpdateSourcePreference.fromStorage(
      state.settings.updateSource,
    );
    switch (updates.phase) {
      case UpdatePhase.idle:
        return preference == UpdateSourcePreference.auto
            ? '当前 ${AppVersion.display} · 自动选择更新源'
            : '当前 ${AppVersion.display} · ${preference.label}';
      case UpdatePhase.checking:
        return '正在检查新版本…';
      case UpdatePhase.upToDate:
        return '当前已是最新版本 · ${AppVersion.display}';
      case UpdatePhase.available:
        final release = updates.latestRelease;
        return release == null
            ? '发现新版本 · 点按查看'
            : 'v${release.version} 可用 · 来自 ${release.source.label}';
      case UpdatePhase.downloading:
        final progress = updates.progress;
        return progress == null
            ? '正在下载新版本…'
            : '正在下载新版本 ${(progress * 100).round()}%';
      case UpdatePhase.readyToInstall:
        return updates.needsInstallPermission ? '需要允许安装未知应用' : '更新已下载，等待安装';
      case UpdatePhase.installing:
        return '正在打开系统安装程序…';
      case UpdatePhase.error:
        return '检查或安装失败 · 点按查看';
    }
  }
}
