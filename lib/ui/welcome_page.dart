/// 首次启动引导 / 打不开时的处置页。
///
/// 这个应用不需要密码：数据密钥托管在系统密钥库里，启动即可读。
/// 所以这一页不是"解锁"，而是：
///   * 第一次用 → 完整说明数据模型，读到底才能开始；
///   * 打不开 → 说清是哪种情况（换机 / 损坏 / 有空备份），给出对应出路。
///
/// ## 为什么说明放在页面里而不是弹窗
///
/// 之前是「页面 + 首次启动强制阅读弹窗」两处，用户要点两次、
/// 内容还有重叠。现在合并成一页：说明在页面里滚完才能创建，
/// 之后不再弹窗。
///
/// 强制读到底不是为了刁难——这份说明里写了「数据只在本机、
/// 换设备解不开」这类会直接影响数据安全的事实，用户得真的看到。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/vault.dart';
import 'state/app_state.dart';
import 'theme.dart';

/// 欢迎页里「读到底」的容差像素。
const double _kBottomTolerance = 32;

class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  bool _busy = false;
  String? _error;

  /// 是否已经读到说明底部。内容不足一屏时首帧就置 true。
  bool _readToBottom = false;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_checkBottom);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkBottom());
  }

  @override
  void dispose() {
    _scroll.removeListener(_checkBottom);
    _scroll.dispose();
    super.dispose();
  }

  void _checkBottom() {
    if (!mounted) return;
    if (!_scroll.hasClients) {
      // 还没挂上滚动视图（比如打不开分支），视为已读
      if (!_readToBottom) setState(() => _readToBottom = true);
      return;
    }
    final pos = _scroll.position;
    // maxScrollExtent 为 0 说明内容不足一屏，直接算读完
    final atBottom =
        pos.maxScrollExtent <= 0 ||
        pos.pixels >= pos.maxScrollExtent - _kBottomTolerance;
    if (atBottom && !_readToBottom) {
      setState(() => _readToBottom = true);
    }
  }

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
        child: isFirstRun
            ? _buildFirstRun(context, state)
            : _buildCannotOpen(context, state),
      ),
    );
  }

  // ── 首次使用 ────────────────────────────────────────────
  Widget _buildFirstRun(BuildContext context, AppState state) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(28, 32, 28, 8),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Logo(),
                    const SizedBox(height: 30),

                    // ── 顶部提示：说明这是必读的 ──
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.warning.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: AppTheme.warning.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 15,
                            color: AppTheme.warning,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              '开始前请读完这份说明，它关系到你的数据安全',
                              style: AppTheme.caption.copyWith(
                                fontSize: 11.5,
                                height: 1.5,
                                color: AppTheme.warning,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),

                    // ── 三个关键点（图标 + 一句话）──
                    const _Point(
                      icon: Icons.phonelink_lock_rounded,
                      title: '不需要密码',
                      body: '数据密钥由本机系统密钥库托管，打开应用即可使用。',
                    ),
                    const _Point(
                      icon: Icons.block_rounded,
                      title: '拷走也解不开',
                      body:
                          '数据文件被复制到其他设备后无法解密——'
                          '密钥只存在于这台设备的系统密钥库里。',
                    ),
                    const _Point(
                      icon: Icons.warning_amber_rounded,
                      title: '请自己留一份备份',
                      body:
                          '换手机、恢复出厂或卸载重装后，本机密钥会消失，'
                          '届时需要用它恢复。',
                    ),

                    const SizedBox(height: 10),
                    Divider(color: AppTheme.outline, height: 1),
                    const SizedBox(height: 22),

                    // ── 详细说明（原弹窗内容）──
                    const _Section(
                      title: '这是什么',
                      body:
                          '面向西南科技大学的本地校园数据管理工具。以课表为中心，'
                          '同时整理成绩、考试与实验安排。',
                    ),
                    const _Section(
                      title: '数据在哪',
                      body:
                          '全部存在你的手机里。不上传、不同步云端、不采集任何使用数据。'
                          '抓取时直连学校系统，不经过任何第三方服务器。',
                    ),
                    const _Section(
                      title: '密钥与备份',
                      body:
                          '数据用 AES-256-GCM 加密，密钥托管在系统密钥库。'
                          '打开应用不需要密码，但把数据文件拷到别的设备也解不开。\n\n'
                          '代价是：换手机、恢复出厂、卸载重装后，数据就打不开了。'
                          '请定期用「导出备份」留一份。',
                    ),
                    const _Section(
                      title: '数据不是实时的',
                      body:
                          '内容来自你上次点同步时的抓取结果。教务系统改了之后，'
                          '需要再同步一次才会更新。以教务系统原始页面为准。',
                    ),
                    const _Section(
                      title: '免费与开源',
                      body:
                          '完全免费，无广告、无内购、无会员。\n\n'
                          '源码以 MIT 协议开源，欢迎查看、审计、改进。',
                    ),
                    const _Section(
                      title: '免责',
                      body:
                          '本项目与西南科技大学官方无关，未获授权，也不代表校方立场。'
                          '抓取的是你自己账号本来就能看到的数据，不绕过任何权限控制。\n\n'
                          '使用前请自行确认是否符合学校的信息系统使用规定。',
                    ),

                    const SizedBox(height: 4),
                    const _CryptoNote(),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ),
        ),

        // ── 底部固定操作区 ──
        Container(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 20),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            border: Border(
              top: BorderSide(color: AppTheme.outline, width: 0.5),
            ),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) ...[
                    _ErrorBox(message: _error!),
                    const SizedBox(height: 12),
                  ],
                  if (!_readToBottom) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.arrow_downward_rounded,
                          size: 13,
                          color: AppTheme.textTertiary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '请向下滑动读完说明',
                          style: AppTheme.caption.copyWith(
                            fontSize: 11,
                            color: AppTheme.textTertiary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
                  FilledButton(
                    onPressed: (_busy || !_readToBottom)
                        ? null
                        : () => _create(state),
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
                        : Text(
                            _readToBottom ? '我已读完，创建本地数据' : '请先读完说明',
                            style: const TextStyle(fontSize: 14),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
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
    final dir = state.dataDir;
    if (dir == null) return;
    final files = <File>[];
    try {
      for (final e in dir.listSync()) {
        if (e is File &&
            (e.path.endsWith('.json') || e.path.endsWith('.bak.json'))) {
          files.add(e);
        }
      }
    } catch (_) {
      // 最佳努力：欢迎页的探测失败不阻塞进入，忽略。
    }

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
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 10),
              child: Text(
                '选择备份文件',
                style: AppTheme.title.copyWith(fontSize: 16),
              ),
            ),
            ...files.map(
              (f) => ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                leading: const Icon(Icons.description_outlined, size: 18),
                title: Text(
                  f.uri.pathSegments.last,
                  style: AppTheme.body.copyWith(fontSize: 12.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Navigator.of(sheetContext).pop(f.path),
              ),
            ),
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

/// 详细说明里的一段（原「关于」弹窗的内容）。
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTheme.body.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.accent,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: AppTheme.caption.copyWith(height: 1.75, fontSize: 12),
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
              style: AppTheme.caption.copyWith(
                color: AppTheme.textTertiary,
                fontSize: 11,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '无云端 · 无遥测 · 数据只在本机',
          style: AppTheme.caption.copyWith(
            color: AppTheme.textTertiary,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}
