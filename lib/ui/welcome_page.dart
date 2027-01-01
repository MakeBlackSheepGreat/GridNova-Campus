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
import 'widgets/theme_page_kit.dart';

class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  /// 正在执行的动作（null = 空闲）。
  ///
  /// 之前是一个公共的 _busy：三个按钮同时被置灰，却一个转圈都没有，
  /// 用户看不出到底点没点上、卡在哪一步。现在按动作区分，只有被点的
  /// 那颗按钮显示进度。
  String? _pending;
  String? _error;

  bool get _busy => _pending != null;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final vs = state.vaultState;

    // 自动重试期间显示进度，失败后必须露出重试和备份恢复入口。
    if (vs == VaultState.locked && state.busy) {
      // 与登录后的页面同一套渐变底和顶栏色：启动等待时不再闪成纯色一屏。
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: const ThemePageBackdrop(
          child: SafeArea(
            child: Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
            ),
          ),
        ),
      );
    }

    final isFirstRun = vs == VaultState.empty;

    return Scaffold(
      // 读 Theme 而不是静态字段：主题切换时 Flutter 会自动重建，
      // 且不影响 Navigator 的路由栈。
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      // 与二级页一致的渐变底（色从当前 colorScheme 派生，随主题切换）。
      // 欢迎页此前是全站唯一的纯色整页，切换浅深色时和后面所有页面断档。
      body: ThemePageBackdrop(
        child: SafeArea(
          child: isFirstRun
              ? _buildFirstRun(context, state)
              : _buildCannotOpen(context, state),
        ),
      ),
    );
  }

  // ── 首次使用 ────────────────────────────────────────────
  /// 首次启动只保留「是什么 + 两条关键说明 + 开始」，不再强制读长文。
  Widget _buildFirstRun(BuildContext context, AppState state) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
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
                // 与二级页顶栏标题同一档（20/w700），之前是 w600。
                style: AppTheme.title.copyWith(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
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
                body: '可直接添加自定义课程；如需扩展能力，可在插件商店安装可选插件。',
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
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                child: _pending == 'create'
                    ? const _ButtonSpinner(onPrimary: true)
                    : const Text('开始使用', style: TextStyle(fontSize: 15)),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: _busy ? null : () => _importBackup(state),
                child: _pending == 'backup'
                    ? const _ButtonSpinner()
                    : const Text('从备份恢复'),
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
              SizedBox(
                width: 64,
                height: 64,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppTheme.warning.withValues(alpha: 0.12),
                    // G20 + 内描边：居中描边在圆角处是半像素，看着发毛。
                    borderRadius: BorderRadius.circular(kCardRadius),
                    border: Border.fromBorderSide(
                      BorderSide(
                        color: AppTheme.warning.withValues(alpha: 0.3),
                        width: 1,
                        strokeAlign: BorderSide.strokeAlignInside,
                      ),
                    ),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.lock_outline_rounded,
                      size: 28,
                      color: AppTheme.warning,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Text(
                '打不开本地数据',
                textAlign: TextAlign.center,
                style: AppTheme.title.copyWith(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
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
                child: _pending == 'backup'
                    ? const _ButtonSpinner(onPrimary: true)
                    : const Text('导入明文备份'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _busy ? null : () => _retry(state),
                child: _pending == 'retry'
                    ? const _ButtonSpinner()
                    : const Text('重新尝试打开'),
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
      _pending = 'create';
      _error = null;
    });
    final ok = await state.createVault();
    if (!mounted) return;
    setState(() {
      _pending = null;
      if (!ok) _error = state.statusMessage ?? '创建失败';
    });
  }

  Future<void> _retry(AppState state) async {
    setState(() => _pending = 'retry');
    await state.openVault();
    if (!mounted) return;
    setState(() => _pending = null);
  }

  Future<void> _importBackup(AppState state) async {
    setState(() => _pending = 'backup');
    try {
      await restoreBackup(context, state);
    } finally {
      if (mounted) setState(() => _pending = null);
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
    setState(() => _pending = 'reset');
    await state.destroyVault();
    if (!mounted) return;
    setState(() => _pending = null);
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
          alignment: Alignment.center,
          // G20：与全站卡片同一圆角。
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(kCardRadius),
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
          SizedBox(
            width: 34,
            height: 34,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                // 34×34 说明图标座属装饰小件：10 圆角。
                borderRadius: BorderRadius.circular(kDecorRadius),
                border: Border.fromBorderSide(
                  BorderSide(
                    color: AppTheme.outline,
                    width: 1,
                    strokeAlign: BorderSide.strokeAlignInside,
                  ),
                ),
              ),
              child: Center(
                child: Icon(icon, size: 16, color: AppTheme.textSecondary),
              ),
            ),
          ),
          const SizedBox(width: kIconTextGap),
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
        borderRadius: BorderRadius.circular(kCardRadius),
        border: Border.fromBorderSide(
          BorderSide(
            color: AppTheme.danger.withValues(alpha: 0.28),
            width: 1,
            strokeAlign: BorderSide.strokeAlignInside,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(Icons.error_outline_rounded, size: 16, color: AppTheme.danger),
          const SizedBox(width: kIconTextGap),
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

/// 按钮内的进度指示：尺寸固定，颜色跟随按钮前景。
///
/// 之前只有「开始使用」一颗按钮有转圈，且写死白色；其余按钮被置灰后
/// 完全没有反馈。现在统一用这一颗，主按钮传 [onPrimary]。
class _ButtonSpinner extends StatelessWidget {
  const _ButtonSpinner({this.onPrimary = false});

  final bool onPrimary;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 18,
      height: 18,
      child: CircularProgressIndicator(
        strokeWidth: 2,
        color: onPrimary ? scheme.onPrimary : scheme.primary,
      ),
    );
  }
}
