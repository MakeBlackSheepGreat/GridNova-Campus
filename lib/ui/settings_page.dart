/// 设置页：学期锚点、显示偏好、安全与备份。
library;

import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../debug/debug_page.dart';
import '../debug/debug_recorder.dart';
import '../data/vault.dart';
import 'state/app_state.dart';
import 'sources_page.dart';
import 'ai_settings_page.dart';
import 'interaction_page.dart';
import 'notification_page.dart';
import 'theme_page.dart';
import 'breakpoints.dart';
import '../core/app_version.dart';
import 'theme.dart';
import 'widgets/glass.dart';
import 'widgets/about_dialog.dart';
import 'widgets/empty_state.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final settings = state.repository?.document.settings ?? const AppSettings();

    return ListView(
      // 底部要避开浮动底栏。
      padding: EdgeInsets.fromLTRB(Breakpoint.of(context).pagePadding, 8,
          Breakpoint.of(context).pagePadding, bottomNavPadding(context)),
      children: [
        // 数据源入口放在最上面：它是配置类操作的第一步，
        // 外显姓名与上次同步时间，不用点进去就能确认状态。
        //
        // 注意不能放进下面的 profile 判空块——那是学籍信息，
        // 首次使用还没同步过时为空，账号入口会跟着消失。
        const SectionLabel('账号'),
        _Card(
          children: [
            _Tile(
              icon: Icons.hub_outlined,
              title: state.profile.name?.isNotEmpty == true
                  ? state.profile.name!
                  : (state.isAuthenticated ? '已登录' : '未登录'),
              subtitle: _syncSubtitle(state),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SourcesPage()),
              ),
            ),
          ],
        ),

        // 学业信息
        if (!state.profile.isEmpty) ...[
          const SectionLabel('学籍'),
          _Card(
            children: [
              if (state.profile.name != null) InfoRow(label: '姓名', value: state.profile.name!),
              if (state.profile.studentNo != null) InfoRow(label: '学号', value: state.profile.studentNo!),
              if (state.profile.college != null) InfoRow(label: '学院', value: state.profile.college!),
              if (state.profile.major != null) InfoRow(label: '专业', value: state.profile.major!),
              if (state.profile.className != null) InfoRow(label: '班级', value: state.profile.className!),
            ],
          ),
        ],

        // 学期配置（当前学期/开学日期/总周数/当前周）已移到
        // 课表页设置里——它直接决定课表怎么排，和课表是一体的。

        // ── 外观：只放「看起来什么样」────────────────────
        //
        // 之前这一张卡片塞了六项：主题、交互、AI 工具、点空白处沉浸、
        // 通知、全局字号。后四项跟「外观」没关系，混在一起导致找一个
        // 开关得先猜它归哪类。
        //
        // 现在按性质拆开：外观只管视觉，交互/通知/AI 各归各位。
        const SectionLabel('外观'),
        _Card(
          children: [
            _Tile(
              icon: Icons.brightness_6_outlined,
              title: '主题',
              subtitle:
                  '${state.md3Theme.label} · ${_themeLabel(state.themeMode)}',
              onTap: () => showThemePage(context),
            ),
            _Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.format_size_rounded,
                          size: 19, color: AppTheme.textSecondary),
                      const SizedBox(width: 14),
                      Text('全局字号', style: AppTheme.body.copyWith(fontSize: 14)),
                      const Spacer(),
                      Text(
                        '${(settings.fontScale * 100).round()}%',
                        style: AppTheme.body.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.accent,
                        ),
                      ),
                    ],
                  ),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 7),
                      overlayShape:
                          const RoundSliderOverlayShape(overlayRadius: 14),
                    ),
                    child: Slider(
                      value: settings.fontScale.clamp(0.85, 1.30),
                      min: 0.85,
                      max: 1.30,
                      divisions: 9,
                      onChanged: (v) =>
                          state.updateAppearance(fontScale: v),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        // ── 交互：手势、点击响应、动效 ────────────────────
        const SectionLabel('交互'),
        _Card(
          children: [
            _Tile(
              icon: Icons.touch_app_outlined,
              title: '手势与动效',
              subtitle: state.predictiveBack ? '预测性返回 · 开' : '预测性返回 · 关',
              onTap: () => showInteractionPage(context),
            ),
            _Divider(),
            // 沉浸开关放在交互而不是外观：它改的是「点一下会发生什么」，
            // 不是「看起来什么样」。之前塞在外观卡片里，用户按视觉找
            // 根本找不到。
            _SwitchTile(
              icon: Icons.fullscreen_rounded,
              title: '点空白处沉浸',
              subtitle: state.immersiveOnTap
                  ? '课表空白处点一下，隐藏状态栏、顶栏和底栏'
                  : '关闭时不响应空白处点击',
              value: state.immersiveOnTap,
              onChanged: (v) => state.updateInteraction(immersiveOnTap: v),
            ),
          ],
        ),

        // ── 通知 ──────────────────────────────────────────
        const SectionLabel('通知'),
        _Card(
          children: [
            _Tile(
              icon: Icons.notifications_none_rounded,
              title: '提醒',
              subtitle: state.notificationsEnabled
                  ? '上课提醒 · 提前 ${state.notifyBeforeMinutes} 分钟'
                  : '未开启',
              onTap: () => showNotificationPage(context),
            ),
          ],
        ),

        // ── AI ────────────────────────────────────────────
        const SectionLabel('AI'),
        _Card(
          children: [
            _Tile(
              icon: Icons.auto_awesome_rounded,
              title: 'AI 工具',
              subtitle: state.aiEngine == 'needle'
                  ? 'Needle 模型'
                  : '规则解析 · 长按语音${state.longPressVoice ? '开' : '关'}',
              onTap: () => showAiSettingsPage(context),
            ),
          ],
        ),

        // 安全
        const SectionLabel('安全'),
        _Card(
          children: [
            _Tile(
              icon: Icons.lock_clock_outlined,
              title: '自动锁定',
              subtitle: settings.autoLockMinutes <= 0
                  ? '不自动锁定'
                  : '无操作 ${settings.autoLockMinutes} 分钟后锁定',
              onTap: () => _pickAutoLock(context, state, settings),
            ),
            _Divider(),
            _Tile(
              icon: Icons.key_outlined,
              title: '数据密钥',
              subtitle: '由系统密钥库托管，与这台设备绑定，无需输入密码',
              onTap: null,
            ),
            _Divider(),
            _Tile(
              icon: Icons.save_alt_rounded,
              title: '导出备份',
              subtitle: '导出为明文 JSON，请自己妥善保管',
              onTap: () => _exportBackup(context, state),
            ),
            _Divider(),
            _Tile(
              icon: Icons.restore_rounded,
              title: '从备份恢复',
              subtitle: '导入后用本机密钥重新加密',
              onTap: () => _importBackup(context, state),
            ),
            _Divider(),
            _Tile(
              icon: Icons.delete_forever_outlined,
              title: '销毁本地数据',
              subtitle: '删除保险库文件，此操作不可撤销',
              danger: true,
              onTap: () => _destroy(context, state),
            ),
          ],
        ),

        // 调试（仅 debug 版）
        if (kDebugMode) ...[
          const SectionLabel('调试'),
          _Card(
            children: [
              _Tile(
                icon: Icons.bug_report_outlined,
                title: '调试面板',
                subtitle: '导出抓取快照与会话，供 adb 拉取分析',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const DebugPage()),
                ),
              ),
              _Divider(),
              _Tile(
                icon: Icons.folder_open_rounded,
                title: '调试目录',
                subtitle: DebugRecorder.directory?.path ?? '未初始化',
                onTap: null,
              ),
            ],
          ),
        ],
        // 关于
        const SectionLabel('关于'),
        _Card(
          children: [
            _Tile(
              icon: Icons.info_outline_rounded,
              title: '西科小格子',
              subtitle: '${AppVersion.display} · 完全本地运行 · 免费无广告',
              onTap: () => _showAbout(context),
            ),
            _Divider(),
            _Tile(
              icon: Icons.code_rounded,
              title: '开源项目',
              subtitle: 'github.com/MakeBlackSheepGreat/SWUST-Black',
              onTap: () => _openRepo(context),
            ),
            _Divider(),
            _Tile(
              icon: Icons.star_outline_rounded,
              title: '给个 Star',
              subtitle: '觉得有用的话，点颗星是最好的鼓励',
              onTap: () => _openRepo(context),
            ),
            _Divider(),
            _Tile(
              icon: Icons.person_outline_rounded,
              title: '作者',
              subtitle: 'LiteBlackSheep',
            ),
            _Divider(),
            _Tile(
              icon: Icons.favorite_outline_rounded,
              title: '鸣谢',
              subtitle: '年少血热 · 旧梦 · 风吹雨',
            ),
          ],
        ),
      ],
    );
  }

  static   

  

  

  /// 数据源入口的副标题：手机号 + 上次同步时间。
  String _syncSubtitle(AppState state) {
    final phone = state.campus.phone;
    final masked = phone.length >= 7
        ? '${phone.substring(0, 3)}****${phone.substring(phone.length - 4)}'
        : phone;

    final times = state.sources
        .map((s) => s.lastSyncAt)
        .whereType<DateTime>()
        .toList();
    if (times.isEmpty) return '$masked · 尚未同步';
    times.sort((a, b) => b.compareTo(a));
    final d = times.first;
    final diff = DateTime.now().difference(d);
    final ago = diff.inMinutes < 1
        ? '刚刚'
        : diff.inHours < 1
            ? '${diff.inMinutes} 分钟前'
            : diff.inDays < 1
                ? '${diff.inHours} 小时前'
                : '${diff.inDays} 天前';
    return '$masked · 上次同步 $ago';
  }
  /// 明暗模式的中文名。
  String _themeLabel(String mode) => switch (mode) {
        'light' => '浅色',
        'dark' => '深色',
        _ => '跟随系统',
      };

  Future<void> _pickAutoLock(BuildContext context, AppState state, AppSettings settings) async {
    final value = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in const [(0, '不自动锁定'), (1, '1 分钟'), (5, '5 分钟'), (10, '10 分钟'), (30, '30 分钟')])
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                selected: settings.autoLockMinutes == entry.$1,
                title: Text(entry.$2, style: AppTheme.body.copyWith(fontSize: 14)),
                trailing: settings.autoLockMinutes == entry.$1
                    ? Icon(Icons.check_rounded, size: 18, color: AppTheme.accent)
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(entry.$1),
              ),
          ],
        ),
      ),
    );
    if (value == null) return;
    await state.updateSettings(settings.copyWith(autoLockMinutes: value));
  }

  Future<void> _exportBackup(BuildContext context, AppState state) async {
    final dir = state.dataDir;
    if (dir == null) return;
    final stamp = DateTime.now().toIso8601String().substring(0, 19).replaceAll(':', '-');
    final path = '${dir.path}${Platform.pathSeparator}swust-black-backup-$stamp.json';
    final ok = await state.exportBackup(path);
    if (context.mounted) {
      _toast(context, ok ? '已导出到 $path' : '导出失败');
    }
  }

  Future<void> _importBackup(BuildContext context, AppState state) async {
    final dir = state.dataDir;
    if (dir == null) return;
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'))
        .toList();

    if (files.isEmpty || !context.mounted) {
      _toast(context, '该目录下没有找到 .sbk 备份文件');
      return;
    }

    final chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        constraints: const BoxConstraints(maxHeight: 380),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 10),
              child: Text('选择备份文件', style: AppTheme.title.copyWith(fontSize: 16)),
            ),
            ...files.map((f) => ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  leading: const Icon(Icons.description_outlined, size: 18),
                  title: Text(
                    f.uri.pathSegments.last,
                    style: AppTheme.body.copyWith(fontSize: 12.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(f.path),
                )),
          ],
        ),
      ),
    );

    if (chosen == null || !context.mounted) return;
    final done = await state.importBackup(chosen);
    if (context.mounted) {
      _toast(context, done ? '已导入，请用对应主密码解锁' : '导入失败：文件不是有效保险库');
    }
  }

  static const String _repoUrl = 'https://github.com/MakeBlackSheepGreat/SWUST-Black';

  /// 打开 GitHub 仓库（求 Star）。
  Future<void> _openRepo(BuildContext context) async {
    final uri = Uri.parse(_repoUrl);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        _toast(context, '打不开浏览器，仓库地址：$_repoUrl');
      }
    } catch (_) {
      if (context.mounted) _toast(context, '仓库地址：$_repoUrl');
    }
  }

  /// 显示完整说明。首次启动也会强制弹这个。
  void _showAbout(BuildContext context) => showAboutDialog2(context);
  Future<void> _destroy(BuildContext context, AppState state) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('销毁本地数据？', style: TextStyle(fontSize: 17)),
        content: const Text(
          '这会删除保险库文件及其备份，所有课表、成绩与账号配置都会消失，无法恢复。',
          style: TextStyle(fontSize: 13, height: 1.6),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('确认销毁', style: TextStyle(color: AppTheme.danger)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await state.destroyVault();
      if (context.mounted) {
        _toast(context, '本地数据已销毁');
      }
    }
  }

  static void _toast(BuildContext context, String message) {
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 3)));
  }
}

// ─────────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // 玻璃模式：整组设置项变成毛玻璃材质。
    return GlassCard(
      radius: 16,
      padding: EdgeInsets.zero,
      child: Column(children: children),
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Divider(height: 1, indent: 16, endIndent: 16, color: AppTheme.outline);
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
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
        child: Row(
          children: [
            Icon(icon, size: 18, color: danger ? AppTheme.danger : AppTheme.textSecondary),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTheme.body.copyWith(
                      fontSize: 14,
                      color: danger ? AppTheme.danger : AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTheme.caption.copyWith(fontSize: 10.5, color: AppTheme.textTertiary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            ?trailing,
            if (onTap != null && trailing == null)
              Icon(Icons.chevron_right_rounded, size: 18, color: AppTheme.textTertiary),
          ],
        ),
      ),
    );
  }
}

/// 带开关的设置行。
class _SwitchTile extends StatelessWidget {
  const _SwitchTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppTheme.textSecondary),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTheme.body.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTheme.caption.copyWith(
                      fontSize: 11,
                      height: 1.4,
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
      ),
    );
  }
}
