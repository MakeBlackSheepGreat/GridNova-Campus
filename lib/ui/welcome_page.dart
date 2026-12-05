/// 首次启动引导 / 打不开时的处置页。
///
/// 这个应用不需要密码：数据密钥托管在系统密钥库里，启动即可读。
/// 所以这一页不是"解锁"，而是：
///   * 第一次用 → 说明数据绑定在本机，然后开始；
///   * 打不开 → 说清是哪种情况（换机 / 损坏 / 有空备份），给出对应出路。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/vault.dart';
import 'state/app_state.dart';
import 'theme.dart';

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

    // 三种状态分开处理，不能简单用「不是 empty 就是打不开」。
    //
    // locked 不是错误：设备绑定模式下它只是「密钥还没从密钥库读出来」，
    // _Root 会自动重开。之前把 locked 也归进「打不开」分支，
    // 于是启动瞬间会闪一下错误页——用户看到的就是
    // 「打开应用的一瞬间出现打不开本地数据」。
    if (vs == VaultState.locked) {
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
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: isFirstRun
                  ? _buildFirstRun(context, state)
                  : _buildCannotOpen(context, state),
            ),
          ),
        ),
      ),
    );
  }

  // ── 首次使用 ────────────────────────────────────────────
  Widget _buildFirstRun(BuildContext context, AppState state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Logo(),
        const SizedBox(height: 36),
        Text('开始使用', textAlign: TextAlign.center, style: AppTheme.titleLarge.copyWith(fontSize: 26)),
        const SizedBox(height: 22),
        const _Point(
          icon: Icons.phonelink_lock_rounded,
          title: '不需要密码',
          body: '数据密钥由本机系统密钥库托管，打开应用即可使用。',
        ),
        const _Point(
          icon: Icons.block_rounded,
          title: '拷走也解不开',
          body: '数据文件被复制到其他设备后无法解密——密钥只存在于这台设备的系统密钥库里。',
        ),
        const _Point(
          icon: Icons.warning_amber_rounded,
          title: '请自己留一份备份',
          body: '换手机、恢复出厂或卸载重装后，本机密钥会消失，届时需要用它恢复。',
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          _ErrorBox(message: _error!),
        ],
        const SizedBox(height: 28),
        FilledButton(
          onPressed: _busy ? null : () => _create(state),
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Text('创建本地数据'),
        ),
        const SizedBox(height: 18),
        const _CryptoNote(),
      ],
    );
  }

  // ── 打不开 ─────────────────────────────────────────────
  Widget _buildCannotOpen(BuildContext context, AppState state) {
    final message = state.statusMessage ?? '数据无法打开';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: 64,
          height: 64,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppTheme.warning.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppTheme.warning.withValues(alpha: 0.3)),
          ),
          child: Icon(Icons.lock_outline_rounded, size: 28, color: AppTheme.warning),
        ),
        const SizedBox(height: 22),
        Text('打不开本地数据', textAlign: TextAlign.center, style: AppTheme.title.copyWith(fontSize: 19)),
        const SizedBox(height: 12),
        Text(
          message,
          textAlign: TextAlign.center,
          style: AppTheme.caption.copyWith(height: 1.7, color: AppTheme.warning),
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
          child: Text('清除本地数据，重新开始', style: TextStyle(color: AppTheme.danger, fontSize: 13)),
        ),
      ],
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
    final dir = state.dataDir;
    if (dir == null) return;
    final files = <File>[];
    try {
      for (final e in dir.listSync()) {
        if (e is File && (e.path.endsWith('.json') || e.path.endsWith('.bak.json'))) {
          files.add(e);
        }
      }
    } catch (_) {}

    if (files.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('数据目录下没有找到 .json 备份文件')));
      }
      return;
    }

    final chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        constraints: const BoxConstraints(maxHeight: 400),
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

    if (chosen == null || !mounted) return;
    setState(() => _busy = true);
    final ok = await state.importBackup(chosen);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('导入失败：文件格式不正确')));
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
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('取消')),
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
          child: const Icon(Icons.grid_view_rounded, color: Colors.white, size: 30),
        ),
        const SizedBox(height: 16),
        Text(
          'SWUST BLACK',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: 3.2,
            color: AppTheme.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '西南科技大学 · 本地校园管理中心',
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
                Text(title, style: AppTheme.body.copyWith(fontSize: 13.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(body, style: AppTheme.caption.copyWith(height: 1.6, fontSize: 11.5)),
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
            child: Text(message, style: AppTheme.caption.copyWith(color: AppTheme.danger, height: 1.4)),
          ),
        ],
      ),
    );
  }
}

class _CryptoNote extends StatelessWidget {
  const _CryptoNote();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.shield_outlined, size: 13, color: AppTheme.textTertiary),
            const SizedBox(width: 6),
            Text(
              'AES-256-GCM · 密钥由系统密钥库托管',
              style: AppTheme.caption.copyWith(color: AppTheme.textTertiary, fontSize: 11),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '无云端 · 无遥测 · 数据只在本机',
          style: AppTheme.caption.copyWith(color: AppTheme.textTertiary, fontSize: 11),
        ),
      ],
    );
  }
}
