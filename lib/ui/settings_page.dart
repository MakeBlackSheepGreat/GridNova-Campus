/// 设置页：学期锚点、显示偏好、安全与备份。
library;

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'state/app_state.dart';
import 'breakpoints.dart';
import '../core/app_version.dart';
import '../core/repo_links.dart';
import 'agent_workbench_page.dart';
import 'plugin_manager_page.dart';
import 'plugin_store_page.dart';
import 'theme.dart';
import 'widgets/glass.dart';
import 'widgets/plugin_slots.dart';
import 'widgets/restore_backup.dart';
import 'widgets/oss_credits.dart';
import 'widgets/timetable_transfer.dart';
import 'widgets/about_dialog.dart';
import 'widgets/empty_state.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    context.select((AppState s) => (s.settings, s.profile, s.openCount));
    return ListView(
      // 顶部要避开悬浮的玻璃顶栏（extendBodyBehindAppBar 让 body 从
      // 屏幕最顶上开始），底部要避开浮动底栏。
      padding: EdgeInsets.fromLTRB(
        Breakpoint.of(context).pagePadding,
        topBarInset(context) + 2,
        Breakpoint.of(context).pagePadding,
        bottomNavPadding(context),
      ),
      children: [
        const SectionLabel('插件'),
        _Card(
          children: [
            _Tile(
              icon: Icons.storefront_outlined,
              title: '插件商店',
              subtitle: '浏览可选第三方插件 · 功能、权限与隐私声明',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const PluginStorePage(),
                ),
              ),
            ),
            _Divider(),
            _Tile(
              icon: Icons.extension_outlined,
              title: '插件管理',
              subtitle: '查看并启停已接入的内置模块与设置入口',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const PluginManagerPage(),
                ),
              ),
            ),
          ],
        ),

        const SectionLabel('AI 助手'),
        _Card(
          children: [
            _Tile(
              icon: Icons.auto_awesome_outlined,
              title: 'AI 助手（实验）',
              subtitle: 'BYOK 模型 · 受控校园动作与声明式插件创作',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AgentWorkbenchPage(),
                ),
              ),
            ),
          ],
        ),

        // 默认纯核心只展示通用个人能力；扩展入口由第三方插件提供。

        // 学期配置（当前学期/开学日期/总周数/当前周）已移到
        // 课表页设置里——它直接决定课表怎么排，和课表是一体的。

        // ── 外观：只放「看起来什么样」────────────────────
        //
        // 之前这一张卡片塞了六项：主题、交互、AI 工具、点空白处沉浸、
        // 通知、全局字号。后四项跟「外观」没关系，混在一起导致找一个
        // 开关得先猜它归哪类。
        //
        // 现在按性质拆开：外观只管视觉，交互/通知/AI 各归各位。
        //
        // 分组名下面的所有条目共用一个卡片（用分隔线切开）。之前「全局字号」
        // 和「手势与触感」是两张卡片、中间没有间距，贴成一条缝。
        const SectionLabel('外观与交互'),
        _Card(children: [const PluginSettingsEntries(section: 'appearance')]),

        // ── 学习组织：提醒入口由插件贡献 ──
        const SectionLabel('课表与通知'),
        _Card(
          children: [const PluginSettingsEntries(section: 'studyOrganizer')],
        ),

        // 安全
        const SectionLabel('数据管理'),
        _Card(
          children: [
            _Tile(
              icon: Icons.swap_horiz_rounded,
              title: '课表导入与导出',
              subtitle: '与系统日历交换 .ics 文件',
              onTap: () => showTimetableTransfer(context),
            ),
            _Divider(),
            // 「自动锁定」已删除。
            //
            // 本应用没有主密码：密钥由系统密钥库托管，lock() 之后
            // 会立刻自动 openVault() 解开。用户感知不到，却白做一次
            // PBKDF2 + AES 解密。留着只会让人以为「有保护」。
            _Tile(
              icon: Icons.key_outlined,
              title: '数据密钥',
              subtitle: '由系统密钥库托管，与这台设备绑定，无法导出',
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
              icon: Icons.enhanced_encryption_outlined,
              title: '加密跨设备迁移',
              subtitle: '口令保护迁移包，不包含登录会话',
              onTap: () => _showMigrationMenu(context, state),
            ),
            _Divider(),
            _Tile(
              icon: Icons.restore_rounded,
              title: '从备份恢复',
              subtitle: '导入后用本机密钥重新加密',
              onTap: () => restoreBackup(context, state),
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

        // 调试（仅 debug 版；抓取信息由插件开关控制，默认隐藏）
        // 完整设置分组由插件贡献，宿主不判断具体业务 id。
        const PluginSettingsSections(),

        // 关于
        const SectionLabel('关于与反馈'),
        _Card(
          children: [
            const PluginSettingsEntries(
              section: 'about',
              trailingDivider: true,
            ),
            _Tile(
              icon: Icons.info_outline_rounded,
              title: '格新校园',
              subtitle: '${AppVersion.display} · 完全本地运行 · 免费无广告',
              onTap: () => _showAbout(context),
            ),
            _Divider(),
            _Tile(
              icon: Icons.code_rounded,
              title: '开源项目',
              subtitle: '自动选择：国内 AtomGit · 国际 GitHub',
              onTap: () => _openRepo(context),
            ),
            _Divider(),
            _Tile(
              icon: Icons.favorite_rounded,
              title: '开源鸣谢',
              subtitle: '感谢所有开源项目与贡献者（点按查看链接）',
              onTap: () => showOssCreditsDialog(context),
            ),
            _Divider(),
            _Tile(
              icon: Icons.feedback_outlined,
              title: '问题反馈',
              subtitle: '自动选择 AtomGit / GitHub Issues 反馈问题',
              onTap: () => _openFeedback(context),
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
              subtitle: '年少血热 · 旧梦 · 风吹雨 · 玉',
            ),
          ],
        ),
        const SizedBox(height: 18),
        Center(
          child: Text(
            '本机累计打开 ${state.openCount} 次',
            style: AppTheme.caption.copyWith(color: AppTheme.textTertiary),
          ),
        ),
      ],
    );
  }

  Future<void> _exportBackup(BuildContext context, AppState state) async {
    final text = state.exportBackupText();
    if (text == null) {
      if (context.mounted) _toast(context, '保险库未解锁，无法导出');
      return;
    }

    final stamp = DateTime.now()
        .toIso8601String()
        .substring(0, 19)
        .replaceAll(':', '-');
    final name = 'gridnova-campus-backup-$stamp.json';

    // 必须走 SAF。
    //
    // 之前是写进 state.dataDir —— Android 上是
    // /data/data/cn.gridnova.campus/files/，用户既看不到也拷不出来，
    // 「导出」等于没有导出。和 .ics 导出用的是同一套 FilePicker。
    final saved = await FilePicker.saveFile(
      fileName: name,
      bytes: utf8.encode(text),
      mimeType: 'application/json',
      dialogTitle: '保存备份',
    );
    if (saved == null) return;
    if (context.mounted) {
      _toast(context, '已导出 $name');
    }
  }

  Future<void> _showMigrationMenu(BuildContext context, AppState state) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.lock_outline),
              title: const Text('创建加密迁移包'),
              onTap: () => Navigator.pop(context, 'export'),
            ),
            ListTile(
              leading: const Icon(Icons.lock_open_outlined),
              title: const Text('恢复加密迁移包'),
              onTap: () => Navigator.pop(context, 'import'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    if (action == 'export') await _exportMigration(context, state);
    if (action == 'import' && context.mounted) {
      await _importMigration(context, state);
    }
  }

  Future<String?> _migrationPassword(
    BuildContext context, {
    required bool confirm,
  }) async {
    final password = TextEditingController();
    final repeated = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(confirm ? '设置迁移口令' : '输入迁移口令'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: password,
              obscureText: true,
              decoration: const InputDecoration(labelText: '至少 12 个字符'),
            ),
            if (confirm)
              TextField(
                controller: repeated,
                obscureText: true,
                decoration: const InputDecoration(labelText: '再次输入口令'),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final value = password.text;
              if (value.length < 12 || (confirm && value != repeated.text)) {
                _toast(
                  context,
                  value.length < 12 ? '迁移口令至少需要 12 个字符' : '两次输入的口令不一致',
                );
                return;
              }
              Navigator.pop(context, value);
            },
            child: const Text('继续'),
          ),
        ],
      ),
    );
    password.dispose();
    repeated.dispose();
    return result;
  }

  Future<void> _exportMigration(BuildContext context, AppState state) async {
    final password = await _migrationPassword(context, confirm: true);
    if (password == null || !context.mounted) return;
    final bytes = await state.exportMigrationBytes(password);
    if (!context.mounted) return;
    if (bytes == null) {
      _toast(context, '无法读取保险库');
      return;
    }
    final stamp = DateTime.now()
        .toIso8601String()
        .substring(0, 19)
        .replaceAll(':', '-');
    final name = 'gridnova-campus-migration-$stamp.sblk';
    final path = await FilePicker.saveFile(
      fileName: name,
      bytes: bytes,
      mimeType: 'application/octet-stream',
      dialogTitle: '保存加密迁移包',
    );
    if (path != null && context.mounted) _toast(context, '已保存加密迁移包 $name');
  }

  Future<void> _importMigration(BuildContext context, AppState state) async {
    final selected = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['sblk'],
    );
    if (selected.isEmpty || !context.mounted) return;
    final bytes = await selected.single.readAsBytes();
    if (!context.mounted) return;
    if (bytes.isEmpty) {
      _toast(context, '读取迁移包失败');
      return;
    }
    if (!context.mounted) return;
    final password = await _migrationPassword(context, confirm: false);
    if (password == null || !context.mounted) return;
    final preview = await state.previewMigrationBytes(bytes, password);
    if (!context.mounted) return;
    if (preview == null) {
      _toast(context, '口令错误、文件损坏或迁移包格式不受支持');
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认恢复迁移数据'),
        content: Text(
          '将覆盖本机课表与学业数据。迁移包不含登录凭据，当前设备账号会保留。'
          '\n${preview.semesters.length} 个学期 · ${preview.courses.length} 门课程 · '
          '${preview.grades.length} 条成绩 · ${preview.exams.length} 场考试 · '
          '${preview.calendarEvents.length} 条日程',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认覆盖'),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    final imported = await state.importMigrationBytes(bytes, password);
    if (context.mounted) {
      _toast(context, imported ? '迁移数据已恢复' : '恢复失败，本机数据保持不变');
    }
  }

  /// 打开仓库（求 Star）。国内环境自动跳 AtomGit，国际环境跳 GitHub。
  Future<void> _openRepo(BuildContext context) async {
    final url = RepoLinks.repoUrl();
    try {
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && context.mounted) _toast(context, '打不开浏览器，仓库地址：$url');
    } catch (_) {
      if (context.mounted) _toast(context, '仓库地址：$url');
    }
  }

  Future<void> _openFeedback(BuildContext context) async {
    final url = RepoLinks.issuesUrl();
    try {
      final opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && context.mounted) _toast(context, '无法打开反馈页面：$url');
    } catch (_) {
      if (context.mounted) _toast(context, '反馈页面：$url');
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
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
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
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
      );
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
    return Divider(
      height: 1,
      indent: 16,
      endIndent: 16,
      color: AppTheme.outline,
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
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: danger ? AppTheme.danger : AppTheme.textSecondary,
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    // 窄屏 + 大字号时允许标题换行，不截断。
                    softWrap: true,
                    style: AppTheme.body.copyWith(
                      fontSize: 14,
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
                      fontSize: 10.5,
                      height: 1.45,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            ?trailing,
            if (onTap != null && trailing == null)
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppTheme.textTertiary,
              ),
          ],
        ),
      ),
    );
  }
}
