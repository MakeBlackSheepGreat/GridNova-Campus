/// MCP 设置页：把日程能力外接给应用外的 AI。
///
/// 这一页要回答用户三个问题：怎么开、填什么地址、安全吗。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../mcp/mcp_host.dart';
import 'breakpoints.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/settings_kit.dart';
import 'widgets/theme_page_kit.dart';

Future<void> showMcpPage(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const McpPage()));
}

class McpPage extends StatefulWidget {
  const McpPage({super.key});

  @override
  State<McpPage> createState() => _McpPageState();
}

class _McpPageState extends State<McpPage> {
  bool _busy = false;

  Future<void> _toggle(AppState state, bool on) async {
    setState(() => _busy = true);
    if (on) {
      final s = state.settings;
      final session = await state.startMcp(port: s.mcpPort, lan: s.mcpAllowLan);
      if (session == null && mounted) {
        _toast(context, McpHost.instance.error ?? '启动失败');
      }
    } else {
      await state.stopMcp();
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _setLan(AppState state, bool value) async {
    final wasRunning = McpHost.instance.isRunning;
    await state.updateInteraction(mcpAllowLan: value);
    if (wasRunning) {
      await state.stopMcp();
      await state.startMcp(port: state.settings.mcpPort, lan: value);
    }
    if (mounted) setState(() {});
  }

  static void _toast(BuildContext context, String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _copy(BuildContext context, String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) _toast(context, '已复制$label');
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final settings = state.settings;
    final host = McpHost.instance;
    final session = host.session;
    final running = host.isRunning;

    return ThemePageScaffold(
      title: 'MCP 服务',
      body: ContentClamp(
        padding: EdgeInsets.zero,
        maxWidth: 760,
        child: ThemePageListView(
          children: [
            const ThemePageSectionLabel('服务'),
            ThemePageCard(
              children: [
                SettingsTile(
                  icon: running ? Icons.hub_rounded : Icons.hub_outlined,
                  title: '开启 MCP 服务',
                  subtitle: running
                      ? '正在运行，外部 AI 可以连了'
                      : '让 Claude Desktop、Cursor 等应用读写这里的日程',
                  trailing: Switch(
                    value: running,
                    onChanged: _busy ? null : (v) => _toggle(state, v),
                  ),
                ),
              ],
            ),

            if (host.status == McpStatus.failed) ...[
              const SizedBox(height: 12),
              _ErrorBox(message: host.error ?? '未知错误'),
            ],

            if (running && session != null) ...[
              const ThemePageSectionLabel('连接信息'),
              _ConnectionCard(
                session: session,
                onCopy: (t, l) => _copy(context, t, l),
              ),
              const ThemePageSectionLabel('客户端配置'),
              _ConfigCard(
                session: session,
                onCopy: (t, l) => _copy(context, t, l),
              ),
            ],

            const ThemePageSectionLabel('提供的能力'),
            _ToolCard(),

            const ThemePageSectionLabel('访问范围'),
            ThemePageCard(
              children: [
                SettingsTile(
                  icon: settings.mcpAllowLan
                      ? Icons.wifi_rounded
                      : Icons.phonelink_lock_rounded,
                  title: '允许局域网访问',
                  subtitle: settings.mcpAllowLan
                      ? '同一 Wi-Fi 下的设备可以连，需要令牌'
                      : '只允许本机访问（127.0.0.1），最安全',
                  trailing: Switch(
                    value: settings.mcpAllowLan,
                    onChanged: _busy ? null : (v) => _setLan(state, v),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 18),
            _SafetyNote(),
          ],
        ),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppTheme.danger.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(kCardRadius),
      border: Border.all(
        color: AppTheme.danger.withValues(alpha: 0.3),
        strokeAlign: BorderSide.strokeAlignInside,
      ),
    ),
    child: Text(
      message,
      style: AppTheme.caption.copyWith(
        fontSize: 12.5,
        height: 1.45,
        color: AppTheme.danger,
      ),
    ),
  );
}

class _ConnectionCard extends StatelessWidget {
  const _ConnectionCard({required this.session, required this.onCopy});

  final McpSession session;
  final void Function(String, String) onCopy;

  @override
  Widget build(BuildContext context) {
    return ThemePageCard(
      padding: const EdgeInsets.all(16),
      children: [
        _Field(
          label: '端点地址',
          value: session.uri,
          onCopy: () => onCopy(session.uri, '地址'),
        ),
        if (session.token.isNotEmpty) ...[
          const SizedBox(height: 12),
          _Field(
            label: '访问令牌',
            value: session.token,
            onCopy: () => onCopy(session.token, '令牌'),
            warn: true,
          ),
        ],
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.value,
    required this.onCopy,
    this.warn = false,
  });

  final String label;
  final String value;
  final VoidCallback onCopy;

  /// 令牌这类敏感值用不一样的色，提醒用户别随手发给别人。
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: AppTheme.caption.copyWith(
                fontSize: 12.5,
                height: 1.45,
                color: AppTheme.textSecondary.withValues(alpha: 0.78),
              ),
            ),
            const Spacer(),
            InkWell(
              onTap: onCopy,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.copy_rounded, size: 12, color: AppTheme.accent),
                    const SizedBox(width: kIconTextGapTight),
                    Text(
                      '复制',
                      style: AppTheme.caption.copyWith(
                        fontSize: 12,
                        color: AppTheme.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest,
            // 值框属于装饰小件档（≤ 48 高），走 kDecorRadius。
            borderRadius: BorderRadius.circular(kDecorRadius),
          ),
          child: SelectableText(
            value,
            style: AppTheme.body.copyWith(
              fontSize: 12,
              height: 1.4,
              color: warn ? AppTheme.warning : AppTheme.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _ConfigCard extends StatelessWidget {
  const _ConfigCard({required this.session, required this.onCopy});

  final McpSession session;
  final void Function(String, String) onCopy;

  /// Claude Desktop 用的 JSON 片段。
  String get _json {
    final headers = session.token.isEmpty
        ? ''
        : ',\n      "headers": {"Authorization": "Bearer ${session.token}"}';
    return '{\n  "mcpServers": {\n    "gridnova": {\n'
        '      "url": "${session.uri}"$headers\n    }\n  }\n}';
  }

  @override
  Widget build(BuildContext context) {
    return ThemePageCard(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '把下面这段贴进 Claude Desktop 的 claude_desktop_config.json，'
          '或者 Cursor / 其他客户端的 MCP 配置里。',
          style: AppTheme.caption.copyWith(
            fontSize: 12.5,
            height: 1.45,
            color: AppTheme.textSecondary.withValues(alpha: 0.78),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(kDecorRadius),
          ),
          child: SelectableText(
            _json,
            style: AppTheme.caption.copyWith(
              fontSize: 12,
              height: 1.55,
              color: AppTheme.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => onCopy(_json, '配置'),
            icon: const Icon(Icons.copy_rounded, size: 15),
            label: const Text('复制配置', style: TextStyle(fontSize: 12.5)),
            style: TextButton.styleFrom(minimumSize: const Size(0, 32)),
          ),
        ),
      ],
    );
  }
}

class _ToolCard extends StatelessWidget {
  static const _tools = [
    ('calendar_list', '列出日程', '按时间范围查，不传就是最近 30 天'),
    ('calendar_create', '新建日程', '标题 + 开始时间，可带地点和提醒'),
    ('calendar_update', '修改日程', '按 id 改，只动传进来的字段'),
    ('calendar_delete', '删除日程', '按 id 删'),
    ('calendar_free_slots', '查空闲时段', '那天空着的时间，已扣掉课程'),
  ];

  @override
  Widget build(BuildContext context) {
    return ThemePageCard(
      padding: const EdgeInsets.all(16),
      children: [
        for (var i = 0; i < _tools.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(kDecorRadius),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Center(
                    child: MediaQuery.withNoTextScaling(
                      child: Text(
                        _tools[i].$1,
                        maxLines: 1,
                        style: AppTheme.caption.copyWith(
                          fontSize: 12,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.accent,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _tools[i].$2,
                      style: AppTheme.body.copyWith(fontSize: 12.5),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      _tools[i].$3,
                      style: AppTheme.caption.copyWith(
                        fontSize: 12.5,
                        height: 1.45,
                        color: AppTheme.textSecondary.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _SafetyNote extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ThemePageCard(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              Icons.lock_outline_rounded,
              size: 16,
              color: AppTheme.textSecondary,
            ),
            const SizedBox(width: kIconTextGap),
            Expanded(
              child: Text(
                '默认只监听 127.0.0.1，只有本机的应用能连。打开局域网后需要令牌，'
                '令牌每次开启重新生成，关掉服务就失效。',
                style: AppTheme.caption.copyWith(
                  fontSize: 12.5,
                  height: 1.45,
                  color: AppTheme.textSecondary.withValues(alpha: 0.78),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
