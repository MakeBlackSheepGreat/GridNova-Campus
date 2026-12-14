/// 账号与数据源。
///
/// 学校所有系统共用统一身份认证，所以这一页的模型是：
///   **一个校园身份（手机号 + 会话）→ 多个数据源（系统开关）**
///
/// 而不是「每个系统各存一套账号密码」。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import 'state/app_state.dart';
import '../fetch/adapter.dart' show SyncScope;
import 'theme.dart';
import 'widgets/captcha_dialog.dart';
import 'widgets/sync_changes_sheet.dart';

/// 数据源页。
///
/// 作为**设置页的二级页面**使用（Navigator 推入），不再占底部导航。
class SourcesPage extends StatelessWidget {
  const SourcesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 读 Theme 而不是静态字段：主题切换时 Flutter 会自动重建，
      // 且不影响 Navigator 的路由栈。
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('数据源'),
        titleTextStyle: AppTheme.titleLarge.copyWith(fontSize: 19),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: const SourcesBody(),
    );
  }
}

/// 数据源页的主体内容。
class SourcesBody extends StatelessWidget {
  const SourcesBody({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final sources = state.sources;
    final auth = state.campus;
    final lastSuccess = state.lastSuccessfulSyncAt?.toLocal();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        // 网络前提放在最上面：学校的系统全部在内网，
        // 不在校园网又没开 atrust 时，登录和同步都会失败，
        // 而且失败原因看起来像「账号有问题」，很容易让人白折腾。
        const _CampusNetworkNotice(),
        const SizedBox(height: 14),
        _IdentityCard(account: auth, state: state),
        const SizedBox(height: 10),
        Text(
          lastSuccess == null
              ? '暂无成功同步记录'
              : '上次同步成功  ${lastSuccess.toString().substring(0, 16)}',
          style: AppTheme.caption,
        ),
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Row(
            children: [
              Text(
                '数据源',
                style: AppTheme.caption.copyWith(
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                  color: AppTheme.textTertiary,
                ),
              ),
              const Spacer(),
              Text(
                '${sources.where((s) => s.enabled).length} / ${sources.length} 已启用',
                style: AppTheme.caption.copyWith(fontSize: 11),
              ),
            ],
          ),
        ),
        // 主力数据源：新教务 + 实验教务
        for (final kind in const [SourceKind.jwglxt, SourceKind.aexp])
          _SourceCard(
            kind: kind,
            account: sources.where((s) => s.kind == kind).firstOrNull,
          ),

        // 老教务单独一组。
        //
        // 矩阵教务是学校的老系统，只提供部分成绩，接口也不稳定。
        // 和另外两个并列会让人以为同等重要，所以单独分组并标注。
        if (sources.any((s) => s.kind == SourceKind.matrix)) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              Text(
                '旧系统',
                style: AppTheme.caption.copyWith(
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                  color: AppTheme.textTertiary,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 1.5,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.warning.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: AppTheme.warning.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  '不建议使用',
                  style: AppTheme.caption.copyWith(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.warning,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 8),
            child: Text(
              '矩阵教务是老系统，只提供部分成绩，接口也不稳定。'
              '新教务已经覆盖它的功能，除非新教务取不到数据，否则不用开。',
              style: AppTheme.caption.copyWith(
                fontSize: 10.5,
                height: 1.6,
                color: AppTheme.textTertiary,
              ),
            ),
          ),
          _SourceCard(
            kind: SourceKind.matrix,
            account: sources
                .where((s) => s.kind == SourceKind.matrix)
                .firstOrNull,
          ),
        ],
        const SizedBox(height: 16),
        _SyncActions(state: state),
        if (state.lastSync case final outcome?)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.compare_arrows_rounded),
            title: const Text('最近一次同步变更'),
            subtitle: Text(outcome.summary),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => showSyncChangesSheet(context, outcome),
          ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.outline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 14,
                    color: AppTheme.textTertiary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '关于登录',
                    style: AppTheme.caption.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '学校的教务系统、实验系统、一站式大厅都用同一套统一身份认证，'
                '没有各自的账号密码。\n\n'
                '登录一次后得到的会话会加密保存在本机，短时间内访问任何校内系统都不必重复验证。'
                '会话过期时（通常数小时到数天），重新验证一次手机号即可。',
                style: AppTheme.caption.copyWith(height: 1.7, fontSize: 11.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 校园身份卡：登录状态与入口。
/// 校园网 / atrust 提示。
///
/// 学校的教务系统全部部署在内网，公网访问不到。
/// 不在校园网 WiFi 下、又没连 atrust 时，登录会失败、
/// 同步会超时，而报错看起来很像「账号或密码不对」，
/// 用户会反复重试、甚至怀疑账号被锁。所以这里常驻一条醒目提示。
/// 同步动作区：全量 / 轻量两个按钮。
///
/// 首次使用必须全量（否则历史学期没有数据），
/// 之后日常只需轻量（只刷当前学期，请求数少一个数量级）。
class _SyncActions extends StatelessWidget {
  const _SyncActions({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final busy = state.busy || state.syncing;
    final recommendFull = state.recommendedFull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            // 轻量同步：主按钮（日常用）
            Expanded(
              flex: 3,
              child: FilledButton.icon(
                onPressed: busy ? null : () => _run(context, full: false),
                icon: state.syncProgress != null
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('轻量同步'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  textStyle: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            // 全量同步：次要按钮
            Expanded(
              flex: 2,
              child: OutlinedButton.icon(
                onPressed: busy ? null : () => _run(context, full: true),
                icon: const Icon(Icons.cloud_download_outlined, size: 17),
                label: const Text('全量'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  textStyle: const TextStyle(fontSize: 13),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          recommendFull
              ? '首次登录自动全量同步。若未取到数据，可点「全量」重试。'
              : '轻量同步只更新本学期课表、考试和已启用的实验课。成绩可在成绩页下拉刷新。',
          style: AppTheme.caption.copyWith(
            fontSize: 10.5,
            color: recommendFull ? AppTheme.accent : AppTheme.textTertiary,
          ),
        ),
      ],
    );
  }

  Future<void> _run(BuildContext context, {required bool full}) async {
    final outcome = await state.sync(
      scope: full ? SyncScope.full : SyncScope.weekly,
      onCaptcha: (challenge) => showCaptchaDialog(context, challenge),
    );
    if (!context.mounted) return;
    final msg = outcome?.summary ?? state.statusMessage ?? '同步结束';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          action: outcome == null
              ? null
              : SnackBarAction(
                  label: '详情',
                  onPressed: () {
                    if (context.mounted && identical(state.lastSync, outcome)) {
                      showSyncChangesSheet(context, outcome);
                    }
                  },
                ),
        ),
      );
  }
}

class _CampusNetworkNotice extends StatelessWidget {
  const _CampusNetworkNotice();

  @override
  Widget build(BuildContext context) {
    final warn = AppTheme.warning;
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 13),
      decoration: BoxDecoration(
        color: warn.withValues(alpha: AppTheme.isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: warn.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.wifi_tethering_rounded, size: 19, color: warn),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '需要校园网环境',
                  style: AppTheme.body.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: warn,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '登录与同步必须连接 SWUST 校园网 WiFi，'
                  '或先开启 aTrust VPN。'
                  '\n在移动数据 / 校外网络下会提示登录失效或同步超时。',
                  style: AppTheme.caption.copyWith(
                    fontSize: 11.5,
                    height: 1.65,
                    color: AppTheme.textSecondary,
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

class _IdentityCard extends StatelessWidget {
  const _IdentityCard({required this.account, required this.state});

  final CampusAccount account;
  final AppState state;

  bool get _loggedIn => account.hasSession;

  @override
  Widget build(BuildContext context) {
    final expired = state.needsReauthentication;
    final statusColor = expired ? AppTheme.warning : AppTheme.success;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        // 用主题的 hero 渐变，别硬编码深色。
        // 之前这里写死了 0xFF16294A→0xFF121821，浅色主题下就是一块黑板。
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _loggedIn
              ? AppTheme.heroGradient
              : [
                  AppTheme.isDark
                      ? const Color(0xFF1E2028)
                      : const Color(0xFFF3F5F8),
                  AppTheme.isDark
                      ? const Color(0xFF14161C)
                      : const Color(0xFFEBEEF3),
                ],
        ),
        border: Border.all(
          color: _loggedIn ? AppTheme.heroBorder : AppTheme.outline,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: (_loggedIn ? statusColor : AppTheme.textTertiary)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  _loggedIn
                      ? (expired
                            ? Icons.warning_amber_rounded
                            : Icons.verified_user_rounded)
                      : Icons.person_off_outlined,
                  size: 20,
                  color: _loggedIn ? statusColor : AppTheme.textTertiary,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _loggedIn ? _maskPhone(account.phone) : '尚未登录',
                      style: AppTheme.title.copyWith(fontSize: 16.5),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _loggedIn
                          ? '校园统一身份 · ${_ago(account.lastAuthAt)}认证'
                          : '验证手机号后可同步全部教务系统',
                      style: AppTheme.caption.copyWith(
                        fontSize: 11,
                        color: _loggedIn
                            ? AppTheme.onHeroSecondary
                            : AppTheme.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              if (_loggedIn)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    expired ? '需重新验证' : '已登录',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _openLogin(context),
                  icon: Icon(
                    _loggedIn ? Icons.refresh_rounded : Icons.sms_outlined,
                    size: 17,
                  ),
                  label: Text(_loggedIn ? '重新验证' : '手机号登录'),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                ),
              ),
              if (_loggedIn) ...[
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: () => _confirmSignOut(context),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
                  child: const Text('退出'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  static String _maskPhone(String phone) {
    if (phone.length != 11) return phone.isEmpty ? '校园账号' : phone;
    return '${phone.substring(0, 3)}****${phone.substring(7)}';
  }

  static String _ago(DateTime? t) {
    if (t == null) return '尚未';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return '刚刚';
    if (d.inMinutes < 60) return '${d.inMinutes} 分钟前';
    if (d.inHours < 24) return '${d.inHours} 小时前';
    return '${d.inDays} 天前';
  }

  Future<void> _openLogin(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _LoginSheet(),
    );
  }

  Future<void> _confirmSignOut(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('退出统一身份认证？', style: TextStyle(fontSize: 17)),
        content: const Text(
          '会清除本机保存的会话，下次同步前需要重新验证手机号。已同步的课表与成绩不受影响。',
          style: TextStyle(fontSize: 13, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('退出', style: TextStyle(color: AppTheme.danger)),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await context.read<AppState>().signOut();
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('已退出登录')));
      }
    }
  }
}

/// 单个系统卡片：只有开关与地址，没有账号密码。
class _SourceCard extends StatelessWidget {
  const _SourceCard({required this.kind, this.account});

  final SourceKind kind;
  final SourceAccount? account;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final a = account;
    final enabled = a?.enabled ?? false;
    final syncing = a != null && state.syncProgress?.sourceId == a.id;
    final needsLogin = state.campus.hasSession == false;

    final statusColor = switch (a?.status) {
      SyncStatus.success => AppTheme.success,
      SyncStatus.failed => AppTheme.danger,
      SyncStatus.partial => AppTheme.warning,
      SyncStatus.authRequired => AppTheme.warning,
      _ => AppTheme.textTertiary,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: enabled
              ? AppTheme.accent.withValues(alpha: 0.26)
              : AppTheme.outline,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 13, 10, 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _KindIcon(kind: kind, active: enabled),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            kind.label,
                            style: AppTheme.title.copyWith(fontSize: 14.5),
                          ),
                          const SizedBox(width: 7),
                          _StatusDot(
                            color: statusColor,
                            text: a?.status.label ?? '未同步',
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        kind.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.caption.copyWith(
                          fontSize: 10.5,
                          color: AppTheme.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: enabled,
                  activeThumbColor: AppTheme.accent,
                  onChanged: a == null
                      ? null
                      : (v) async {
                          if (v && needsLogin) {
                            await showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) => const _LoginSheet(),
                            );
                            return;
                          }
                          await state.toggleSource(a.id, v);
                        },
                ),
              ],
            ),
            if (syncing) ...[
              const SizedBox(height: 9),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: state.syncProgress?.progress,
                  minHeight: 2.5,
                  backgroundColor: AppTheme.surfaceHigh,
                  color: AppTheme.accent,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                state.syncProgress?.message ?? '',
                style: AppTheme.caption.copyWith(
                  fontSize: 10.5,
                  color: AppTheme.textTertiary,
                ),
              ),
            ] else if (a?.lastError != null && a!.lastError!.isNotEmpty) ...[
              const SizedBox(height: 9),
              Text(
                a.lastError!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.caption.copyWith(
                  fontSize: 10.5,
                  color: AppTheme.danger,
                ),
              ),
            ],
            if (a?.lastSyncAt != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 11,
                    color: AppTheme.textTertiary,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '上次成功 ${_ago(a!.lastSyncAt!)}',
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return '刚刚';
    if (d.inMinutes < 60) return '${d.inMinutes} 分钟前';
    if (d.inHours < 24) return '${d.inHours} 小时前';
    return '${d.inDays} 天前';
  }
}

/// 手机号 + 短信动态码登录。
class _LoginSheet extends StatefulWidget {
  const _LoginSheet();

  @override
  State<_LoginSheet> createState() => _LoginSheetState();
}

class _LoginSheetState extends State<_LoginSheet> {
  final _phone = TextEditingController();
  final _code = TextEditingController();

  bool _sending = false;
  bool _submitting = false;
  int _countdown = 0;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  bool get _phoneValid => RegExp(r'^1[3-9]\d{9}$').hasMatch(_phone.text.trim());

  Future<void> _sendCode() async {
    if (_sending || _countdown > 0) return;
    if (!_phoneValid) {
      setState(() => _error = '请输入正确的 11 位手机号');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
      _info = null;
    });

    final state = context.read<AppState>();
    final result = await state.sendSmsCode(_phone.text.trim());
    if (!mounted) return;

    setState(() {
      _sending = false;
      if (result.ok) {
        _info = result.message ?? '动态码已发送，请查收短信';
        _countdown = 60;
      } else {
        _error = result.message ?? '发送失败';
      }
    });

    if (result.ok) {
      for (var i = 60; i > 0; i--) {
        if (!mounted) return;
        await Future<void>.delayed(const Duration(seconds: 1));
        if (!mounted) return;
        setState(() => _countdown = i - 1);
      }
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_phoneValid) {
      setState(() => _error = '请输入正确的 11 位手机号');
      return;
    }
    if (_code.text.trim().length < 4) {
      setState(() => _error = '请输入短信里的动态码');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final state = context.read<AppState>();
    final result = await state.loginWithSms(
      phone: _phone.text.trim(),
      code: _code.text.trim(),
    );
    if (!mounted) return;

    if (result.ok) {
      final messenger = ScaffoldMessenger.of(context);
      final text = state.statusMessage ?? '登录成功';
      Navigator.of(context).pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
    } else {
      setState(() {
        _submitting = false;
        _error = result.message ?? '登录失败';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final state = context.watch<AppState>();

    return Container(
      margin: EdgeInsets.only(bottom: bottom),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text('统一身份认证', style: AppTheme.title.copyWith(fontSize: 18)),
            const SizedBox(height: 5),
            Text(
              '学校所有教务系统共用这个身份。验证一次手机号，全部系统都能同步。',
              style: AppTheme.caption.copyWith(height: 1.6, fontSize: 11.5),
            ),
            const SizedBox(height: 22),

            Text(
              '手机号',
              style: AppTheme.caption.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppTheme.textTertiary,
              ),
            ),
            const SizedBox(height: 7),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              maxLength: 11,
              enabled: !_submitting,
              style: AppTheme.body.copyWith(fontSize: 16, letterSpacing: 1.5),
              decoration: InputDecoration(
                hintText: '请输入绑定的手机号',
                counterText: '',
                prefixIcon: Icon(
                  Icons.phone_android_rounded,
                  size: 18,
                  color: AppTheme.textTertiary,
                ),
              ),
            ),
            const SizedBox(height: 16),

            Text(
              '短信动态码',
              style: AppTheme.caption.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppTheme.textTertiary,
              ),
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _code,
                    keyboardType: TextInputType.number,
                    maxLength: 8,
                    enabled: !_submitting,
                    style: AppTheme.body.copyWith(
                      fontSize: 16,
                      letterSpacing: 3,
                    ),
                    decoration: InputDecoration(
                      hintText: '6 位动态码',
                      counterText: '',
                      prefixIcon: Icon(
                        Icons.password_rounded,
                        size: 18,
                        color: AppTheme.textTertiary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 116,
                  height: 52,
                  child: OutlinedButton(
                    onPressed: (_sending || _countdown > 0 || _submitting)
                        ? null
                        : _sendCode,
                    style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                    child: _sending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            _countdown > 0 ? '重新发送(${_countdown}s)' : '获取动态码',
                            style: const TextStyle(fontSize: 12),
                          ),
                  ),
                ),
              ],
            ),

            if (_info != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 14,
                    color: AppTheme.success,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      _info!,
                      style: AppTheme.caption.copyWith(
                        color: AppTheme.success,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.danger.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.danger.withValues(alpha: 0.26),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 14,
                      color: AppTheme.danger,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: AppTheme.caption.copyWith(
                          color: AppTheme.danger,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (_submitting && state.syncProgress != null) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: state.syncProgress!.progress > 0
                      ? state.syncProgress!.progress
                      : null,
                  minHeight: 3,
                  backgroundColor: AppTheme.surface,
                  color: AppTheme.accent,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                state.syncProgress!.message,
                style: AppTheme.caption.copyWith(
                  fontSize: 10.5,
                  color: AppTheme.textTertiary,
                ),
              ),
            ],

            const SizedBox(height: 22),
            FilledButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('登录'),
            ),
            const SizedBox(height: 10),
            Text(
              '短信由学校统一身份认证平台下发。动态码有效期通常为 5 分钟。',
              textAlign: TextAlign.center,
              style: AppTheme.caption.copyWith(
                fontSize: 10.5,
                color: AppTheme.textTertiary,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KindIcon extends StatelessWidget {
  const _KindIcon({required this.kind, required this.active});

  final SourceKind kind;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = switch (kind) {
      SourceKind.jwglxt => const Color(0xFF4C8DFF),
      SourceKind.matrix => const Color(0xFF9B6BFF),
      SourceKind.aexp => const Color(0xFF3FCF8E),
    };
    final icon = switch (kind) {
      SourceKind.jwglxt => Icons.school_rounded,
      SourceKind.matrix => Icons.history_edu_rounded,
      SourceKind.aexp => Icons.science_rounded,
    };

    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: color.withValues(alpha: active ? 0.16 : 0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: color.withValues(alpha: active ? 0.34 : 0.14),
        ),
      ),
      child: Icon(
        icon,
        size: 18,
        color: color.withValues(alpha: active ? 1 : 0.5),
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.color, required this.text});

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 9.5,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
