/// 真机调试面板（**仅 debug 版可见**）。
///
/// 作用：在手机上跑真实登录后，把会话与抓取快照落到外部目录，
/// 开发者用 `adb pull` 取回即可离线分析页面结构。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../ai/llm_engine.dart';
import '../ai/local_model.dart';
import '../net/session.dart';
import '../ui/state/app_state.dart';
import '../ui/theme.dart';
import 'debug_recorder.dart';

/// AI 解析自测。
///
/// 真机上的模型推理没法用 `flutter test` 验——那会换成 release 变体
/// 并把应用整个卸掉。放进调试面板是最直接的办法：
/// 点一下就能看到每句话解析成了什么、花了多久。
///
/// 只有 debug 版可见（整个 DebugPage 只在 kDebugMode 下露出）。
class _AiParseProbe extends StatefulWidget {
  const _AiParseProbe();

  @override
  State<_AiParseProbe> createState() => _AiParseProbeState();
}

class _AiParseProbeState extends State<_AiParseProbe> {
  /// 规则接不住、但人一听就懂的句子。
  static const _cases = [
    '下周三之前找个下午把实验报告交了',
    '这周五没课，中午去二食堂吃个饭',
    '后天上午跟导师在办公室碰一下',
    '明天下午3点开会',
  ];

  bool _running = false;
  final List<String> _log = [];

  Future<void> _run() async {
    setState(() {
      _running = true;
      _log.clear();
    });

    void say(String s) {
      if (!mounted) return;
      setState(() => _log.add(s));
    }

    final ready = await LocalModelStore.instance.isReady();
    say(ready ? '模型已就绪，开始解析' : '模型未下载，将全部走规则解析');

    if (ready) {
      final t0 = DateTime.now();
      try {
        await LlmEngine.instance.ensureLoaded();
        say('加载 ${DateTime.now().difference(t0).inMilliseconds}ms');
      } catch (e) {
        say('加载失败：$e');
      }
    }

    for (final text in _cases) {
      final t0 = DateTime.now();
      try {
        final cmd = await LlmEngine.instance.parse(text);
        final ms = DateTime.now().difference(t0).inMilliseconds;
        final at = cmd.startAt;
        say(
          '「$text」\n'
          '  ${ms}ms → ${cmd.eventTitle}\n'
          '  ${at == null ? '无时间' : '${at.month}/${at.day} ${at.hour}:${at.minute.toString().padLeft(2, '0')}'}'
          '${cmd.location == null ? '' : '  @${cmd.location}'}',
        );
      } catch (e) {
        say('「$text」→ 失败：$e');
      }
    }

    if (mounted) setState(() => _running = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.psychology_outlined,
                size: 16,
                color: AppTheme.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                'AI 解析自测',
                style: AppTheme.body.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: _running ? null : _run,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: Text(
                  _running ? '解析中…' : '开始',
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ],
          ),
          if (_log.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final line in _log)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  line,
                  style: AppTheme.caption.copyWith(
                    fontSize: 10.5,
                    height: 1.5,
                    color: AppTheme.textSecondary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '跑四句规则接不住的话，看模型解析成什么、花多久。',
                style: AppTheme.caption.copyWith(
                  fontSize: 10.5,
                  height: 1.5,
                  color: AppTheme.textTertiary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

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
            .map(
              (s) => {
                'id': s.id,
                'kind': s.kind.name,
                'enabled': s.enabled,
                'status': s.status.name,
                'lastSyncAt': s.lastSyncAt?.toIso8601String(),
                'lastError': s.lastError,
              },
            )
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
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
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
            icon: Icon(
              Icons.refresh_rounded,
              size: 20,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const _AiParseProbe(),
          const SizedBox(height: 14),
          // 标记：这是调试版
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.warning.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: AppTheme.warning.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.bug_report_outlined,
                  size: 16,
                  color: AppTheme.warning,
                ),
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
                    Icon(
                      Icons.folder_outlined,
                      size: 15,
                      color: AppTheme.textSecondary,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        dir,
                        style: AppTheme.mono.copyWith(
                          fontSize: 10.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '复制路径',
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: dir));
                        _toast('路径已复制');
                      },
                      icon: Icon(
                        Icons.copy_rounded,
                        size: 15,
                        color: AppTheme.textTertiary,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                indent: 14,
                endIndent: 14,
                color: AppTheme.outline,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Row(
                  children: [
                    _Metric(label: '记录', value: '${entries.length}'),
                    const SizedBox(width: 20),
                    _Metric(
                      label: '占用',
                      value: '${_megabytes.toStringAsFixed(2)} MB',
                    ),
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
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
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
                    Text(
                      '拉取到开发机',
                      style: AppTheme.caption.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      'adb pull $dir ./debug-dump',
                      style: AppTheme.mono.copyWith(
                        fontSize: 10.5,
                        color: AppTheme.accent,
                      ),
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
        Text(
          label,
          style: AppTheme.caption.copyWith(
            fontSize: 10.5,
            color: AppTheme.textTertiary,
          ),
        ),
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
              color: (ok ? AppTheme.success : AppTheme.danger).withValues(
                alpha: 0.12,
              ),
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
              style: AppTheme.mono.copyWith(
                fontSize: 10.5,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${(entry.bytes / 1024).toStringAsFixed(0)}K',
            style: AppTheme.caption.copyWith(
              fontSize: 9.5,
              color: AppTheme.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}
