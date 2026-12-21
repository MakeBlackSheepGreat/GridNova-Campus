/// 设置页：学期锚点、显示偏好、安全与备份。
library;

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../debug/debug_page.dart';
import '../plugins/app_plugins.dart';
import '../mcp/mcp_host.dart';
import 'mcp_page.dart';
import '../debug/debug_recorder.dart';
import '../data/vault.dart';
import 'glass_page.dart';
import 'motion_page.dart';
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
import 'widgets/restore_backup.dart';
import 'widgets/oss_credits.dart';
import 'widgets/timetable_transfer.dart';
import 'widgets/about_dialog.dart';
import 'widgets/empty_state.dart';
import 'plan_page.dart';
import 'update_page.dart';
import '../update/update_controller.dart';
import '../update/update_models.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    context.select(
      (AppState s) => (
        s.settings,
        s.profile,
        s.pdfPlan,
        s.pdfPlanIssue,
        s.campus.phone,
        s.isAuthenticated,
        s.needsReauthentication,
        s.lastSuccessfulSyncAt,
        s.openCount,
      ),
    );
    final settings = state.repository?.document.settings ?? const AppSettings();

    return ListView(
      // 顶部要避开悬浮的玻璃顶栏（extendBodyBehindAppBar 让 body 从
      // 屏幕最顶上开始），底部要避开浮动底栏。
      padding: EdgeInsets.fromLTRB(
        Breakpoint.of(context).pagePadding,
        topBarInset(context) + 8,
        Breakpoint.of(context).pagePadding,
        bottomNavPadding(context),
      ),
      children: [
        // 数据源入口放在最上面：它是配置类操作的第一步，
        // 外显姓名与上次同步时间，不用点进去就能确认状态。
        //
        // 注意不能放进下面的 profile 判空块——那是学籍信息，
        // 首次使用还没同步过时为空，账号入口会跟着消失。
        const SectionLabel('账号与同步'),
        // 账号入口和下面的学籍信息属于同一件事（「我」是谁），
        // 共用一个卡片、用内部的分隔线切开。之前是两张独立卡片且中间
        // 没有间距，滚动时看着像两块贴在一起的砖。
        _Card(
          children: [
            _Tile(
              icon: Icons.hub_outlined,
              title: state.needsReauthentication
                  ? '需重新验证手机号'
                  : state.profile.name?.isNotEmpty == true
                  ? state.profile.name!
                  : (state.isAuthenticated ? '已登录' : '未登录'),
              subtitle: _syncSubtitle(state),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SourcesPage()),
              ),
            ),

            // 学业信息
            if (!state.profile.isEmpty) ...[
              _Divider(),
              Padding(
                // 和 _Tile / _Divider 用同一套 16 的左右内边距；
                // 之前 InfoRow 直接贴着卡片边缘，字看起来是「挤」出去的。
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (state.profile.name != null)
                      InfoRow(label: '姓名', value: state.profile.name!),
                    if (state.profile.studentNo != null)
                      InfoRow(label: '学号', value: state.profile.studentNo!),
                    if (state.profile.college != null)
                      InfoRow(label: '学院', value: state.profile.college!),
                    if (state.profile.major != null)
                      InfoRow(label: '专业', value: state.profile.major!),
                    if (state.profile.className != null)
                      InfoRow(label: '班级', value: state.profile.className!),
                  ],
                ),
              ),
            ],
          ],
        ),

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
            // 玻璃质感与动效都属于「看起来什么样」，归外观。
            //
            // 判断标准：关掉之后功能还在不在。玻璃关掉 → 底栏变实色，
            // 还能用；动效关掉 → 还能跳转，只是没有过渡动画。
            // 反过来，长按菜单关掉 → 长按没反应，那才是交互。
            //
            // 之前这些全堆在「交互 → 手势与动效」里，但那个页面根本
            // 不改手势，分类名和内容对不上。
            _Tile(
              icon: Icons.blur_on_rounded,
              title: '玻璃质感',
              subtitle: state.glassEffect
                  ? '液态玻璃 · 模糊 ${state.glassBlur.toStringAsFixed(0)}'
                        ' · 不透明 ${(state.glassOpacity * 100).toStringAsFixed(0)}%'
                  : '已关闭 · 使用实色底',
              onTap: () => showGlassPage(context),
            ),
            _Divider(),
            _Tile(
              icon: Icons.animation_rounded,
              title: '动效',
              subtitle:
                  '${_transitionLabel(state.pageTransition)} · '
                  '速度 ${(state.animationSpeed * 100).toStringAsFixed(0)}%',
              onTap: () => showMotionPage(context),
            ),
            _Divider(),
            _FontScaleRow(
              value: settings.fontScale,
              onChanged: (v) => state.updateAppearance(fontScale: v),
            ),

            // ── 交互：手势、点击响应、动效 ────────────────────
            _Divider(),
            _Tile(
              icon: Icons.touch_app_outlined,
              // 动效和玻璃搬走之后，这页只剩手势行为和触感。
              // 叫「交互」太泛，又和外面的分组名撞；「手势与触感」
              // 才是它真正管的东西。
              title: '手势与触感',
              subtitle: '长按菜单 · 下拉刷新${state.hapticFeedback ? ' · 震动' : ''}',
              onTap: () => showInteractionPage(context),
            ),
            // 沉浸开关只在「交互」二级页里，这里不重复放。
            //
            // 之前这里和 interaction_page 各有一个同名开关，两个都能改
            // 同一个值——用户看到两个「点空白处沉浸」，不知道哪个是准的。
            // 二级页里那个信息更全（有说明文字、和长按菜单/下拉刷新同在
            // 手势分组下），留那个。
          ],
        ),

        // ── 学业 ──────────────────────────────────────────
        //
        // 培养方案单独放一页：课程表按学期铺开，几十门课，塞进设置页会
        // 把这一屏撑爆。这里只放入口，显示专业名和课程数。
        const SectionLabel('课表与通知'),
        // 培养方案和提醒同属这一组，共用一张卡片：之前两张卡上下紧贴，
        // 还各自带一组内边距，看起来像被压扁的双层抽屉。
        _Card(
          children: [
            _Tile(
              icon: Icons.menu_book_outlined,
              title: '培养方案',
              subtitle: _planSubtitle(state),
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute<void>(builder: (_) => const PlanPage())),
            ),

            // ── 通知 ──────────────────────────────────────────
            _Divider(),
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
        const SectionLabel('扩展功能'),
        _Card(
          children: [
            _Tile(
              icon: Icons.auto_awesome_rounded,
              title: 'AI 工具',
              subtitle: state.showAiOrb ? '规则解析 · 悬浮球已开' : '规则解析 · 悬浮球已关',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const AiSettingsPage()),
              ),
            ),
            _Divider(),
            _Tile(
              icon: Icons.hub_outlined,
              title: 'MCP 服务',
              subtitle: McpHost.instance.isRunning
                  ? '运行中 · 外部 AI 可读写日程'
                  : '把日程能力外接给其他 AI 应用',
              onTap: () => showMcpPage(context),
            ),
          ],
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
        if (kDebugMode && fetchCaptureEnabled) ...[
          const SectionLabel('调试工具'),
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
        const SectionLabel('关于与反馈'),
        _Card(
          children: [
            _UpdateSettingsTile(state: state),
            _Divider(),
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
              subtitle: '国内访问：atomgit.com/MakeBlackSheepGreat/GridNova-Campus',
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
              subtitle: '在 AtomGit Issues 报告问题或提出建议',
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

  /// 数据源入口的副标题：手机号 + 上次同步时间。
  String _syncSubtitle(AppState state) {
    final phone = state.campus.phone;
    final masked = phone.length >= 7
        ? '${phone.substring(0, 3)}****${phone.substring(phone.length - 4)}'
        : phone;

    final d = state.lastSuccessfulSyncAt;
    if (d == null) return masked.isEmpty ? '暂无成功同步记录' : '$masked · 暂无成功同步记录';
    final diff = DateTime.now().difference(d);
    final ago = diff.inMinutes < 1
        ? '刚刚'
        : diff.inHours < 1
        ? '${diff.inMinutes} 分钟前'
        : diff.inDays < 1
        ? '${diff.inHours} 小时前'
        : '${diff.inDays} 天前';
    return '${masked.isEmpty ? '' : '$masked · '}上次同步成功 $ago';
  }

  String _planSubtitle(AppState state) {
    final plan = state.pdfPlan;
    if (plan == null) return state.pdfPlanIssue ?? '全量同步时从教务系统获取 PDF';
    return '${plan.major} · 教务 PDF · ${plan.allCourses.length} 条课程记录';
  }

  String _themeLabel(String mode) => switch (mode) {
    'light' => '浅色',
    'dark' => '深色',
    _ => '跟随系统',
  };

  /// 页面转场的中文名，用于「动效」条目的副标题。
  String _transitionLabel(String key) => switch (key) {
    'fade' => '淡入',
    'scale' => '缩放',
    'none' => '无转场',
    _ => '滑动',
  };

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
      _toast(context, imported ? '迁移数据已恢复，请重新登录同步教务' : '恢复失败，本机数据保持不变');
    }
  }

  /// 国内访问跳转 AtomGit 仓库（求 Star）。
  static const String _repoUrl =
      'https://atomgit.com/MakeBlackSheepGreat/GridNova-Campus';

  /// 打开 AtomGit 仓库。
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

  Future<void> _openFeedback(BuildContext context) async {
    const url = 'https://atomgit.com/MakeBlackSheepGreat/GridNova-Campus/issues';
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

/// 「检查更新」入口：实时反映检查、下载和安装状态。
class _UpdateSettingsTile extends StatelessWidget {
  const _UpdateSettingsTile({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final updates = state.updates;
    Widget buildTile(AppUpdateController? current) {
      final available = current?.isUpdateAvailable == true;
      return _Tile(
        icon: Icons.system_update_alt_rounded,
        title: available ? '发现新版本' : '检查更新',
        subtitle: _subtitle(current),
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

  String _subtitle(AppUpdateController? updates) {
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

/// 全局字号滑块。
///
/// 标签行用 Expanded 包住文字：窄屏把系统字号调大之后，
/// 固定的 Spacer 布局会把百分比挤出屏幕，改成可换行的弹性布局。
class _FontScaleRow extends StatelessWidget {
  const _FontScaleRow({required this.value, required this.onChanged});

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.format_size_rounded,
                size: 19,
                color: AppTheme.textSecondary,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  '全局字号',
                  softWrap: true,
                  style: AppTheme.body.copyWith(fontSize: 14, height: 1.35),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${(value * 100).round()}%',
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
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              value: value.clamp(0.85, 1.30),
              min: 0.85,
              max: 1.30,
              divisions: 9,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}
