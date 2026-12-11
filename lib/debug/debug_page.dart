/// 真机调试面板（**仅 debug 版可见**）。
///
/// 作用：在手机上跑真实登录后，把会话与抓取快照落到外部目录，
/// 开发者用 `adb pull` 取回即可离线分析页面结构。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../platform/platform_bridge.dart';
import '../ui/ai_command.dart';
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

    say('规则解析（无模型依赖）');

    for (final text in _cases) {
      final t0 = DateTime.now();
      try {
        final cmd = AiCommand.parse(text);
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

  /// 往保险库塞一批演示成绩，方便看成绩页的 UI。
  ///
  /// 只影响本机数据，不联网。用完可以在「清空数据」里删掉。
  Future<void> _injectDemoGrades() async {
    final state = context.read<AppState>();
    final repo = state.repository;
    if (repo == null) {
      _toast('保险库还没创建');
      return;
    }

    final doc = repo.document;
    // 必须用当前选中的学期 id——hasTimetable 就是按它查的。
    final sem =
        state.semester?.id ??
        (doc.semesters.isNotEmpty ? doc.semesters.first.id : 'demo');
    const samples = <(String, double, double, String)>[
      ('高等数学 A1', 6.0, 4.5, '必修'),
      ('大学英语 1', 4.0, 3.7, '必修'),
      ('计算机导论', 3.0, 4.0, '必修'),
      ('大学物理', 4.0, 3.3, '必修'),
      ('思想道德与法治', 3.0, 4.2, '必修'),
      ('体育 1', 1.0, 3.0, '必修'),
      ('程序设计基础', 4.0, 4.8, '必修'),
      ('线性代数', 3.0, 3.9, '必修'),
      ('心理健康教育', 2.0, 4.1, '必修'),
      ('军事理论', 0.5, 3.5, '必修'),
    ];

    for (var k = 0; k < samples.length; k++) {
      final s = samples[k];
      doc.grades.add(
        GradeRecord(
          id: 'demo-$k-${DateTime.now().millisecondsSinceEpoch}',
          semesterId: sem,
          courseName: s.$1,
          credit: s.$2,
          score: 60.0 + s.$3 * 8,
          gradePoint: s.$3,
          courseType: s.$4,
        ),
      );
    }
    await state.vault?.save();
    // 让成绩页立刻重建。
    state.refreshUi();
    _toast('已注入 ${samples.length} 条演示成绩');
  }

  /// 注入一套演示课表 + 一条撞课日程，用来验证格子布局。
  Future<void> _injectDemoTimetable() async {
    final state = context.read<AppState>();
    final repo = state.repository;
    if (repo == null) {
      _toast('保险库还没创建');
      return;
    }
    final doc = repo.document;
    final sem = doc.semesters.isNotEmpty ? doc.semesters.first.id : 'demo';

    const courses = <(String, String, int, int, String)>[
      ('c1', '高等数学 A1', 1, 2, '东2408'),
      ('c2', '大学英语 1', 3, 4, '东3312'),
      ('c3', '程序设计基础', 5, 6, '东9-348'),
    ];
    for (final c in courses) {
      doc.courses.add(Course(id: c.$1, semesterId: sem, name: c.$2));
      doc.sessions.add(
        CourseSession(
          id: 's-${c.$1}',
          courseId: c.$1,
          semesterId: sem,
          startSlot: c.$3,
          endSlot: c.$4,
          weeks: {
            1,
            2,
            3,
            4,
            5,
            6,
            7,
            8,
            9,
            10,
            11,
            12,
            13,
            14,
            15,
            16,
            17,
            18,
          },
          weekday: 1,
          location: c.$5,
        ),
      );
    }

    // 一条和「大学英语」撞课的日程（周一 3-4 节，10:00-11:40）。
    // 必须落在当前显示的周，否则课表上看不到。
    final curSem = state.semester;
    final monday = curSem != null
        ? curSem.dateOf(state.selectedWeek, 1)
        : DateTime.now();
    doc.calendarEvents.add(
      CalendarEvent(
        id: 'demo-clash',
        title: '开班会',
        startAt: DateTime(monday.year, monday.month, monday.day, 10),
        endAt: DateTime(monday.year, monday.month, monday.day, 11, 40),
        location: '东3312',
      ),
    );

    await state.vault?.save();
    state.refreshUi();
    _toast('已注入 3 门课 + 1 条撞课日程');
  }

  /// 排一条 N 秒后的提醒，验证通知链路。
  ///
  /// 这是端到端验证：从 Dart 的 PlatformBridge 一路走到 Android
  /// 的 AlarmManager，看闹钟到点后通知是否真的弹出来。
  ///
  /// 单元测试只能验证「算得对」，验证不了「真的会响」——权限、
  /// 精确闹钟、Doze 模式、渠道重要性，任何一环出问题都不响。
  Future<void> _testReminder() async {
    final at = DateTime.now().add(const Duration(seconds: 20));
    final n = await PlatformBridge.scheduleReminders([
      ReminderSpec(
        id: 999001,
        triggerAt: at,
        channel: 'class',
        title: '测试课程 · 20 秒后上课',
        body: '如果你看到这条通知，说明提醒链路是通的',
        subText: '第 15 周',
      ),
    ]);
    if (!mounted) return;
    _toast(n > 0 ? '已排 1 条，20 秒后应弹出通知' : '排程失败——检查通知权限与精确闹钟');
  }

  /// 只加一条撞课日程，不动已有课程。
  ///
  /// 用来验证「课程与日程重叠时的格子布局」。真实数据不能被污染，
  /// 所以这里只塞日程——验证完在日程页删掉就行。
  Future<void> _injectClashEvent() async {
    final state = context.read<AppState>();
    final repo = state.repository;
    if (repo == null) {
      _toast('保险库还没创建');
      return;
    }
    final sem = state.semester;
    if (sem == null) {
      _toast('没有学期');
      return;
    }

    // 落到当前显示周的周一 10:00-11:40（3-4 节），大概率撞到课。
    final day = sem.dateOf(state.selectedWeek, 1);
    repo.document.calendarEvents.add(
      CalendarEvent(
        id: 'clash-test-${DateTime.now().millisecondsSinceEpoch}',
        title: '布局测试',
        startAt: DateTime(day.year, day.month, day.day, 10),
        endAt: DateTime(day.year, day.month, day.day, 11, 40),
        location: '东3312',
      ),
    );
    await state.vault?.save();
    state.refreshUi();
    _toast('已加一条撞课日程（周一 3-4 节）');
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

          // 演示数据：塞一批成绩，方便看成绩页的 UI。
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _injectDemoGrades,
              icon: const Icon(Icons.auto_graph_rounded, size: 17),
              label: const Text('注入演示成绩'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
            ),
          ),
          const SizedBox(height: 10),

          // 演示课表：3 门课 + 1 条撞课日程，验证格子布局。
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _injectDemoTimetable,
              icon: const Icon(Icons.grid_view_rounded, size: 17),
              label: const Text('注入演示课表'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
            ),
          ),
          const SizedBox(height: 10),
          // 只加一条撞课日程，验证重叠布局（不动已有课程）。
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _injectClashEvent,
              icon: const Icon(Icons.event_busy_rounded, size: 17),
              label: const Text('撞课布局测试'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
            ),
          ),
          const SizedBox(height: 10),

          // 排一条 20 秒后的提醒，验证通知链路是否真的通。
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _testReminder,
              icon: const Icon(Icons.notifications_active_rounded, size: 17),
              label: const Text('测试提醒（20 秒后）'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            ),
          ),
          const SizedBox(height: 10),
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
