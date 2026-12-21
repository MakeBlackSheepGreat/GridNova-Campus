/// 首次启动引导 / 打不开时的处置页。
///
/// 这个应用不需要密码：数据密钥托管在系统密钥库里，启动即可读。
/// 所以这一页不是"解锁"，而是：
///   * 第一次用 → 一句话说清是什么，两条关键说明（无需登录也能用、数据只存本机），
///     点「开始使用」直接进入自定义课表；
///   * 打不开 → 说清是哪种情况（换机 / 损坏 / 有空备份），给出对应出路。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/vault.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/restore_backup.dart';

class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  bool _busy = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final vs = state.vaultState;

    // 自动重试期间显示进度，失败后必须露出重试和备份恢复入口。
    if (vs == VaultState.locked && state.busy) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: const Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
        ),
      );
    }

    final isFirstRun = vs == VaultState.empty;

    return Scaffold(
      // 读 Theme 而不是静态字段：主题切换时 Flutter 会自动重建，
      // 且不影响 Navigator 的路由栈。
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: isFirstRun
            ? _buildFirstRun(context, state)
            : _buildCannotOpen(context, state),
      ),
    );
  }

  // ── 首次使用 ────────────────────────────────────────────
  /// 首次启动只保留「是什么 + 两条关键说明 + 开始」，不再强制读长文。
  Widget _buildFirstRun(BuildContext context, AppState state) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 36, 28, 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Logo(),
              const SizedBox(height: 28),
              Text(
                '欢迎使用格新校园',
                textAlign: TextAlign.center,
                style: AppTheme.title.copyWith(fontSize: 20),
              ),
              const SizedBox(height: 8),
              Text(
                '课表、成绩、考试与日程，本机离线管理。',
                textAlign: TextAlign.center,
                style: AppTheme.caption.copyWith(fontSize: 12.5),
              ),
              const SizedBox(height: 30),
              const _Point(
                icon: Icons.edit_calendar_outlined,
                title: '无需登录也能用',
                body: '可直接添加自定义课程；登录教务账号后可自动同步。',
              ),
              const _Point(
                icon: Icons.phonelink_lock_rounded,
                title: '数据只存本机',
                body: '密钥由系统密钥库托管，换机或卸载前请用备份恢复。',
              ),
              const SizedBox(height: 8),
              if (_error != null) ...[
                _ErrorBox(message: _error!),
                const SizedBox(height: 12),
              ],
              FilledButton(
                onPressed: _busy ? null : () => _create(state),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                ),
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('开始使用', style: TextStyle(fontSize: 15)),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: _busy ? null : () => _importBackup(state),
                child: const Text('从备份恢复'),
              ),
              const SizedBox(height: 6),
              Text(
                'AES-256-GCM 加密 · 无云端 · 无遥测',
                textAlign: TextAlign.center,
                style: AppTheme.caption.copyWith(
                  fontSize: 11,
                  color: AppTheme.textTertiary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  // ── 打不开 ─────────────────────────────────────────────
  Widget _buildCannotOpen(BuildContext context, AppState state) {
    final message = state.statusMessage ?? '数据无法打开';

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppTheme.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: AppTheme.warning.withValues(alpha: 0.3),
                  ),
                ),
                child: Icon(
                  Icons.lock_outline_rounded,
                  size: 28,
                  color: AppTheme.warning,
                ),
              ),
              const SizedBox(height: 22),
              Text(
                '打不开本地数据',
                textAlign: TextAlign.center,
                style: AppTheme.title.copyWith(fontSize: 19),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: AppTheme.caption.copyWith(
                  height: 1.7,
                  color: AppTheme.warning,
                ),
              ),
              const SizedBox(height: 22),
              Text(
                '数据密钥只保存在这台设备的系统密钥库里。以下情况会导致密钥不匹配：\n\n'
                '· 换了手机，或把 App 数据拷到了另一台设备\n'
                '· 恢复出厂设置、卸载重装后系统密钥被清除\n'
                '· 保险库文件被外部修改',
                style: AppTheme.caption.copyWith(height: 1.8),
              ),
              const SizedBox(height: 26),
              FilledButton(
                onPressed: _busy ? null : () => _importBackup(state),
                child: const Text('导入明文备份'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _busy ? null : () => _retry(state),
                child: const Text('重新尝试打开'),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: _busy ? null : () => _reset(state),
                child: Text(
                  '清除本地数据，重新开始',
                  style: TextStyle(color: AppTheme.danger, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── 动作 ───────────────────────────────────────────────

  Future<void> _create(AppState state) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await state.createVault();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!ok) _error = state.statusMessage ?? '创建失败';
    });
  }

  Future<void> _retry(AppState state) async {
    setState(() => _busy = true);
    await state.openVault();
    if (!mounted) return;
    setState(() => _busy = false);
  }

  Future<void> _importBackup(AppState state) async {
    setState(() => _busy = true);
    try {
      await restoreBackup(context, state);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset(AppState state) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清除本地数据？', style: TextStyle(fontSize: 17)),
        content: const Text(
          '会删除本机的保险库文件与设备密钥。如果之前导出过明文备份，可以用它恢复。',
          style: TextStyle(fontSize: 13, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('清除', style: TextStyle(color: AppTheme.danger)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await state.destroyVault();
    if (!mounted) return;
    setState(() => _busy = false);
  }
}

// ── 组件 ────────────────────────────────────────────────

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF2C5CFF), Color(0xFF1B3BB8)],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF2C5CFF).withValues(alpha: 0.35),
                blurRadius: 28,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: const Icon(
            Icons.grid_view_rounded,
            color: Colors.white,
            size: 30,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'GRIDNOVA CAMPUS',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: 3.2,
            color: AppTheme.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '本地校园管理中心',
          style: AppTheme.caption.copyWith(color: AppTheme.textTertiary),
        ),
      ],
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppTheme.outline),
            ),
            child: Icon(icon, size: 16, color: AppTheme.textSecondary),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTheme.body.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: AppTheme.caption.copyWith(height: 1.6, fontSize: 11.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.danger.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.danger.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, size: 16, color: AppTheme.danger),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: AppTheme.caption.copyWith(
                color: AppTheme.danger,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

