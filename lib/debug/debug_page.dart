/// 真机调试面板（**仅 debug 版可见**）。
///
/// 作用：在手机上跑真实登录后，把会话与抓取快照落到外部目录，
/// 开发者用 `adb pull` 取回即可离线分析页面结构。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../net/session.dart';
import '../ui/state/app_state.dart';
import '../ui/theme.dart';
import 'debug_recorder.dart';

class DebugPage extends StatefulWidget {
  const DebugPage({super.key});

  @override
  State<DebugPage> createState() => _DebugPageState();
}

class _DebugPageState extends State<DebugPage> {
  double _megabytes = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final mb = await DebugRecorder.totalMegabytes();
    if (mounted) setState(() => _megabytes = mb);
  }

  Future<void> _dumpSession() async {
    final state = context.read<AppState>();
    final cookies = state.campus.cookies;
    if (cookies.isEmpty) {
      _toast('当前没有会话 Cookie，请先在数据源页登录');
      return;
    }
    final jar = CookieJar()..loadJson(cookies);
    final file = await DebugRecorder.dumpSession(
      jar,
      tag: 'session',
      extra: {
        'phone': state.campus.phone,
        'lastAuthAt': state.campus.lastAuthAt?.toIso8601String(),
        'authenticated': state.isAuthenticated,
        'sources': state.sources
            .map((s) => {
                  'id': s.id,
                  'kind': s.kind.name,
                  'enabled': s.enabled,
                  'status': s.status.name,
                  'lastSyncAt': s.lastSyncAt?.toIso8601String(),
                  'lastError': s.lastError,
                })
            .toList(),
        'records': {
          'courses': state.repository?.document.courses.length ?? 0,
          'sessions': state.repository?.document.sessions.length ?? 0,
          'grades': state.repository?.document.grades.length ?? 0,
          'exams': state.repository?.document.exams.length ?? 0,
        },
      },
    );
    await _refresh();
    if (!mounted) return;
    _toast(file == null ? '导出失败' : '已导出：${file.uri.pathSegments.last}');
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清空调试数据？', style: TextStyle(fontSize: 16)),
        content: const Text(
          '会删除已记录的抓取快照与导出的会话文件。不影响保险库里的课表成绩。',
          style: TextStyle(fontSize: 13, height: 1.6),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('清空', style: TextStyle(color: AppTheme.danger)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await DebugRecorder.clear();
    await _refresh();
    if (mounted) _toast('已清空');
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final dir = DebugRecorder.directory?.path ?? '（未初始化）';
    final entries = DebugRecorder.entries;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('调试面板'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _refresh,
            icon: Icon(Icons.refresh_rounded, size: 20, color: AppTheme.textSecondary),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // 标记：这是调试版
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.warning.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: AppTheme.warning.withValues(alpha: 0.3)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.bug_report_outlined, size: 16, color: AppTheme.warning),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '这是调试版（cn.gridnova.campus.debug）。抓取快照与会话会以明文写入下方目录，'
                    '仅用于本地排查，不要长期保留。',
                    style: AppTheme.caption.copyWith(
                      color: AppTheme.warning,
                      height: 1.6,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 目录
          _Card(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                child: Row(
                  children: [
                    Icon(Icons.folder_outlined, size: 15, color: AppTheme.textSecondary),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        dir,
                        style: AppTheme.mono.copyWith(fontSize: 10.5, color: AppTheme.textSecondary),
                      ),
                    ),
                    IconButton(
                      tooltip: '复制路径',
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: dir));
                        _toast('路径已复制');
                      },
                      icon: Icon(Icons.copy_rounded, size: 15, color: AppTheme.textTertiary),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
              Divider(height: 1, indent: 14, endIndent: 14, color: AppTheme.outline),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Row(
                  children: [
                    _Metric(label: '记录', value: '${entries.length}'),
                    const SizedBox(width: 20),
                    _Metric(label: '占用', value: '${_megabytes.toStringAsFixed(2)} MB'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 操作
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _dumpSession,
                  icon: const Icon(Icons.save_alt_rounded, size: 17),
                  label: const Text('导出会话'),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _clear,
                  icon: const Icon(Icons.delete_outline_rounded, size: 17),
                  label: const Text('清空'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // 拉取命令提示
          _Card(
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('拉取到开发机', style: AppTheme.caption.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    SelectableText(
                      'adb pull $dir ./debug-dump',
                      style: AppTheme.mono.copyWith(fontSize: 10.5, color: AppTheme.accent),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              '最近记录（${entries.length}）',
              style: AppTheme.caption.copyWith(
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
                color: AppTheme.textTertiary,
              ),
            ),
          ),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 30),
              child: Center(
                child: Text('还没有记录。登录并同步一次后回来查看。', style: AppTheme.caption),
              ),
            )
          else
            ...entries.take(60).map((e) => _EntryRow(entry: e)),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(label, style: AppTheme.caption.copyWith(fontSize: 10.5, color: AppTheme.textTertiary)),
        const SizedBox(width: 6),
        Text(
          value,
          style: AppTheme.body.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});

  final DebugEntry entry;

  @override
  Widget build(BuildContext context) {
    final ok = entry.statusCode >= 200 && entry.statusCode < 400;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            padding: const EdgeInsets.symmetric(vertical: 2),
            decoration: BoxDecoration(
              color: (ok ? AppTheme.success : AppTheme.danger).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              '${entry.statusCode}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: ok ? AppTheme.success : AppTheme.danger,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              entry.shortUrl,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.mono.copyWith(fontSize: 10.5, color: AppTheme.textSecondary),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${(entry.bytes / 1024).toStringAsFixed(0)}K',
            style: AppTheme.caption.copyWith(fontSize: 9.5, color: AppTheme.textTertiary),
          ),
        ],
      ),
    );
  }
}
