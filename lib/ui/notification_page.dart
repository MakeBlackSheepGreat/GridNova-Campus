/// 通知设置（二级页）。
///
/// 涵盖四块：
///   1. 权限（通知 / 精确闹钟 / 电池优化）
///   2. 上课与考试提醒
///   3. Android 16 实时活动（Live Updates）
///   4. 导出到系统日历
///
/// 权限申请需要走平台通道，这里做的是「状态展示 + 跳转系统设置」。
/// 真正的调度逻辑在通知服务里，需要真机验证。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../platform/platform_bridge.dart';
import 'state/app_state.dart';
import 'theme.dart';

Future<void> showNotificationPage(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const NotificationPage()));
}

class NotificationPage extends StatelessWidget {
  const NotificationPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 读 Theme 而不是静态字段：主题切换时 Flutter 会自动重建，
      // 且不影响 Navigator 的路由栈。
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('通知'),
        titleTextStyle: AppTheme.titleLarge.copyWith(fontSize: 19),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: const _Body(),
    );
  }
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  /// 平台权限的真实状态（非 Android 平台全是 false）。
  PlatformPermissions _perm = PlatformPermissions.none;
  bool _loaded = false;

  /// 正在发测试通知。
  bool _testing = false;

  /// 上一次测试的结果说明，直接显示在按钮副标题里。
  String _testHint = '发一条立刻出现的通知，用来确认这条链路是通的';

  /// 发一条测试通知。
  ///
  /// 提醒是「等到某个时刻才发生」的功能——用户设完开关之后，唯一
  /// 的确认方式是等明天上课。这个按钮把验证提前到现在。
  Future<void> _fireTest() async {
    if (_testing) return;
    setState(() => _testing = true);

    final ok = await PlatformBridge.fireTestReminder();
    if (!mounted) return;

    if (ok) {
      setState(() {
        _testing = false;
        _testHint = '已发出。没看到的话，检查系统「通知」里本应用是否被静默';
      });
      return;
    }

    // 失败通常只有一种原因：没给通知权限。
    setState(() {
      _testing = false;
      _testHint = '没能发出，先点上面「通知权限 → 去授权」';
    });
  }

  @override
  void initState() {
    super.initState();
    _refreshPermissions();
  }

  /// 打开上课提醒。
  ///
  /// 开启之前先检查三项系统权限——这是提醒能不能响的前提。
  ///
  /// 之前这里是直接 `upd(notificationsEnabled: v)`，用户打开开关就以为
  /// 提醒生效了，实际上 POST_NOTIFICATIONS 没给、精确闹钟没授权、
  /// 电池优化没加白名单——任何一项缺失，通知都不会到。
  ///
  /// 现在开启时先查一遍，缺什么就当场引导去开，而不是等明天上课才发现。
  Future<void> _toggleNotifications(bool on) async {
    final state = context.read<AppState>();
    if (!on) {
      await state.updateInteraction(notificationsEnabled: false);
      await state.rescheduleReminders();
      return;
    }

    // 先刷新一次权限状态，避免用陈旧数据判断。
    await _refreshPermissions();
    if (!mounted) return;

    final missing = <String>[];
    if (!_perm.notifications) missing.add('通知权限');
    if (!_perm.exactAlarm) missing.add('精确闹钟');
    if (!_perm.batteryOptimization) missing.add('忽略电池优化');

    if (missing.isNotEmpty) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('还差几项系统权限', style: TextStyle(fontSize: 16)),
          content: Text(
            '缺少：${missing.join('、')}。\n\n'
            '这些不开，提醒到点也不会响。现在去开吗？',
            style: const TextStyle(fontSize: 13.5, height: 1.7),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('稍后再说'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('去开'),
            ),
          ],
        ),
      );
      if (go != true) return;
      // 依次申请：通知 → 精确闹钟 → 电池优化
      if (!_perm.notifications) {
        await PlatformBridge.requestNotifications();
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      if (!mounted) return;
      if (!_perm.exactAlarm) {
        await PlatformBridge.requestExactAlarm();
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      if (!mounted) return;
      if (!_perm.batteryOptimization) {
        await PlatformBridge.requestIgnoreBattery();
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      if (!mounted) return;
      await _refreshPermissions();
      if (!mounted) return;
    }

    await state.updateInteraction(notificationsEnabled: true);
    await state.rescheduleReminders();
  }

  Future<void> _refreshPermissions() async {
    final p = await PlatformBridge.permissions();
    if (!mounted) return;
    setState(() {
      _perm = p;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final upd = s.updateInteraction;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        // ── 权限 ──
        const _Label('权限'),
        if (!_loaded)
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 10),
            child: Text(
              '正在读取权限状态…',
              style: AppTheme.caption.copyWith(
                fontSize: 10.5,
                color: AppTheme.textTertiary,
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 10),
          child: Text(
            '通知要真正送达，这三项都得开。点每一项会跳到系统设置。',
            style: AppTheme.caption.copyWith(
              fontSize: 10.5,
              height: 1.6,
              color: AppTheme.textTertiary,
            ),
          ),
        ),
        _Card(
          children: [
            _Permission(
              icon: Icons.notifications_active_outlined,
              title: '通知权限',
              desc: '允许应用发送提醒',
              granted: _perm.notifications,
              onTap: () async {
                await PlatformBridge.requestNotifications();
                await _refreshPermissions();
              },
            ),
            _Divider(),
            _Permission(
              icon: Icons.alarm_rounded,
              title: '精确闹钟',
              desc: 'Android 12+ 需要单独授权，否则提醒可能延迟几分钟',
              granted: _perm.exactAlarm,
              onTap: () async {
                await PlatformBridge.requestExactAlarm();
                // 跳设置页回来后稍等一下再查状态
                await Future<void>.delayed(const Duration(seconds: 1));
                await _refreshPermissions();
              },
            ),
            _Divider(),
            _Permission(
              icon: Icons.battery_saver_rounded,
              title: '忽略电池优化',
              desc: '不加白名单的话，系统会在后台杀掉提醒任务',
              granted: _perm.batteryOptimization,
              onTap: () async {
                await PlatformBridge.requestIgnoreBattery();
                await Future<void>.delayed(const Duration(seconds: 1));
                await _refreshPermissions();
              },
            ),
          ],
        ),

        // ── 提醒 ──
        const SizedBox(height: 20),
        const _Label('上课提醒'),
        _Card(
          children: [
            _Switch(
              icon: Icons.school_outlined,
              title: '开启上课提醒',
              desc: '每节课前推送通知，含课程名与教室',
              value: s.notificationsEnabled,
              onChanged: _toggleNotifications,
            ),
            if (s.notificationsEnabled) ...[
              _Divider(),
              _Slider(
                icon: Icons.schedule_rounded,
                title: '提前提醒',
                desc: '上课前多久推送',
                value: s.notifyBeforeMinutes.toDouble(),
                min: 5,
                max: 60,
                divisions: 11,
                display: '${s.notifyBeforeMinutes} 分钟',
                onChanged: (v) => upd(notifyBeforeMinutes: v.round()),
              ),
              _Divider(),
              _Switch(
                icon: Icons.assignment_outlined,
                title: '考试提醒',
                desc: '考试当天额外推送一次',
                value: s.notifyOnExamDay,
                onChanged: (v) => upd(notifyOnExamDay: v),
              ),
              if (s.notifyOnExamDay) ...[
                _Divider(),
                _Slider(
                  icon: Icons.timer_outlined,
                  title: '考试提前量',
                  desc: '考试前多久推送',
                  value: s.notifyExamBeforeMinutes.toDouble(),
                  min: 15,
                  max: 180,
                  divisions: 11,
                  display: '${s.notifyExamBeforeMinutes} 分钟',
                  onChanged: (v) => upd(notifyExamBeforeMinutes: v.round()),
                ),
              ],
              _Divider(),
              _Switch(
                icon: Icons.bedtime_outlined,
                title: '免打扰时段',
                desc: '这段时间内不推送',
                value: s.quietHoursEnabled,
                onChanged: (v) => upd(quietHoursEnabled: v),
              ),
              if (s.quietHoursEnabled) ...[
                _Divider(),
                _HourRange(
                  start: s.quietHoursStart,
                  end: s.quietHoursEnd,
                  onStart: (v) => upd(quietHoursStart: v),
                  onEnd: (v) => upd(quietHoursEnd: v),
                ),
              ],
              const _Divider(),
              _Action(
                icon: Icons.campaign_outlined,
                title: '发送测试通知',
                desc: _testHint,
                busy: _testing,
                onTap: _fireTest,
              ),
            ],
          ],
        ),

        // ── 实时活动 ──
        const SizedBox(height: 20),
        const _Label('实时活动'),
        _Card(
          children: [
            _Switch(
              icon: Icons.dynamic_feed_outlined,
              title: '显示实时活动',
              desc:
                  '上课进行中时，在状态栏胶囊和锁屏上显示剩余时间；'
                  '支持的手机会放进灵动岛',
              value: s.liveUpdatesEnabled,
              onChanged: (v) => upd(liveUpdatesEnabled: v),
            ),
          ],
        ),
        const SizedBox(height: 10),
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
                    size: 15,
                    color: AppTheme.warning,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Android 16 实时活动（Live Updates）',
                    style: AppTheme.caption.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.warning,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '这是 Android 16 的新 API，需要 Notification.ProgressStyle '
                '或厂商适配才能显示。\n\n'
                '目前支持：小米 HyperOS 3.1+、OPPO / 一加 ColorOS 16、'
                '荣耀 MagicOS 10、Pixel。\n\n'
                'vivo 原子岛和三星 Now Bar 目前只对厂商合作的应用开放，'
                '第三方应用无法接入。\n\n'
                '不支持的机型上这个开关不会有任何效果，'
                '但也不会报错——系统会静默忽略。',
                style: AppTheme.caption.copyWith(
                  fontSize: 10.5,
                  height: 1.7,
                  color: AppTheme.textTertiary,
                ),
              ),
            ],
          ),
        ),

        // ── 日历 ──
        const SizedBox(height: 20),
        const _Label('日历'),
        _Card(
          children: [
            _Switch(
              icon: Icons.calendar_month_outlined,
              title: '导出课程到日历',
              desc: '把本学期课表写进系统日历，在其他日历应用里也能看到',
              value: s.calendarExportEnabled,
              onChanged: (v) => _exportCalendar(context, v),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.outline),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 15,
                color: AppTheme.textTertiary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '导出会创建一条名为「格新校园」的日历，'
                  '重复规则按上课周次生成。'
                  '重新同步课表后需要再导出一次才能更新。',
                  style: AppTheme.caption.copyWith(
                    fontSize: 11,
                    height: 1.65,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _exportCalendar(BuildContext context, bool enabled) async {
    final s = context.read<AppState>();

    if (!enabled) {
      await PlatformBridge.clearCalendar();
      await s.updateInteraction(calendarExportEnabled: false);
      if (!context.mounted) return;
      _toast(context, '已从日历移除课程');
      return;
    }

    // 先要日历权限
    if (!_perm.calendar) {
      await PlatformBridge.requestCalendar();
      await _refreshPermissions();
      if (!context.mounted) return;
      if (!_perm.calendar) {
        _toast(context, '需要日历权限才能导出');
        return;
      }
    }

    final repo = s.repository;
    final sem = s.semester;
    if (repo == null || sem == null) {
      if (!context.mounted) return;
      _toast(context, '还没有学期数据');
      return;
    }

    // 把课表转成日历事件：每个「课程+星期+节次」一条，
    // 用 RRULE 按周重复（连续周）或逐周写入（不连续周）。
    final events = <CalendarEventSpec>[];
    for (final session in repo.effectiveSessions(sem.id)) {
      final course = repo.courseById(session.courseId);
      if (course == null) continue;

      final slot = repo.document.settings.schedule.slotAt(session.startSlot);
      final endSlot = repo.document.settings.schedule.slotAt(session.endSlot);
      final parts = slot.start.split(':');
      if (parts.length < 2) continue;
      final h = int.tryParse(parts[0]) ?? 0;
      final m = int.tryParse(parts[1]) ?? 0;

      // 第一周对应的那天
      final firstWeek = session.weeks.isEmpty
          ? 1
          : (session.weeks.toList()..sort()).first;
      final day = sem.dateOf(firstWeek, session.weekday);
      final start = DateTime(day.year, day.month, day.day, h, m);

      final minutes = _minutesBetween(slot.start, endSlot.end);
      events.add(
        CalendarEventSpec(
          name: course.name,
          start: start,
          minutes: minutes,
          weeks: session.weeks.isEmpty
              ? List.generate(sem.totalWeeks, (i) => i + 1)
              : session.weeks.toList(),
          location: session.location,
          teacher: course.teacher,
        ),
      );
    }

    final n = await PlatformBridge.exportCalendar(events);
    if (!context.mounted) return;
    if (n < 0) {
      _toast(context, '没有日历权限，无法导出');
      return;
    }
    await s.updateInteraction(calendarExportEnabled: true);
    if (!context.mounted) return;
    _toast(context, '已导出 $n 个课程到日历');
  }

  /// 两个 HH:mm 之间差多少分钟。
  int _minutesBetween(String a, String b) {
    final pa = a.split(':');
    final pb = b.split(':');
    if (pa.length < 2 || pb.length < 2) return 45;
    final ma = (int.tryParse(pa[0]) ?? 0) * 60 + (int.tryParse(pa[1]) ?? 0);
    final mb = (int.tryParse(pb[0]) ?? 0) * 60 + (int.tryParse(pb[1]) ?? 0);
    return (mb - ma).clamp(15, 240);
  }

  void _toast(BuildContext context, String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }
}

// ── 组件 ──────────────────────────────────────────────

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        text,
        style: AppTheme.caption.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
          color: AppTheme.textTertiary,
        ),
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
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(children: children),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 0.5,
      indent: 48,
      endIndent: 16,
      color: AppTheme.outline,
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch({
    required this.icon,
    required this.title,
    required this.desc,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String desc;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
      child: Row(
        children: [
          Icon(icon, size: 19, color: AppTheme.textSecondary),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTheme.body.copyWith(fontSize: 14)),
                const SizedBox(height: 3),
                Text(
                  desc,
                  style: AppTheme.caption.copyWith(
                    fontSize: 10.5,
                    height: 1.5,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// 可点击的一行。用于「发送测试通知」这类一次性动作。
class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.title,
    required this.desc,
    required this.busy,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String desc;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: busy ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
        child: Row(
          children: [
            Icon(icon, size: 19, color: AppTheme.accent),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTheme.body.copyWith(
                      fontSize: 14,
                      color: AppTheme.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    desc,
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      height: 1.5,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            if (busy)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppTheme.textTertiary,
              ),
          ],
        ),
      ),
    );
  }
}

class _Permission extends StatelessWidget {
  const _Permission({
    required this.icon,
    required this.title,
    required this.desc,
    required this.granted,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String desc;
  final bool granted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ok = AppTheme.success;
    final warn = AppTheme.warning;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
        child: Row(
          children: [
            Icon(icon, size: 19, color: granted ? ok : warn),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTheme.body.copyWith(fontSize: 14)),
                  const SizedBox(height: 3),
                  Text(
                    desc,
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      height: 1.5,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: (granted ? ok : warn).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                granted ? '已授权' : '去授权',
                style: AppTheme.caption.copyWith(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: granted ? ok : warn,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Slider extends StatelessWidget {
  const _Slider({
    required this.icon,
    required this.title,
    required this.desc,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.display,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String desc;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String display;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 19, color: AppTheme.textSecondary),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTheme.body.copyWith(fontSize: 14)),
                    const SizedBox(height: 3),
                    Text(
                      desc,
                      style: AppTheme.caption.copyWith(
                        fontSize: 10.5,
                        color: AppTheme.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                display,
                style: AppTheme.caption.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.accent,
                ),
              ),
            ],
          ),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _HourRange extends StatelessWidget {
  const _HourRange({
    required this.start,
    required this.end,
    required this.onStart,
    required this.onEnd,
  });

  final int start;
  final int end;
  final ValueChanged<int> onStart;
  final ValueChanged<int> onEnd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
      child: Row(
        children: [
          Icon(Icons.bedtime_outlined, size: 19, color: AppTheme.textSecondary),
          const SizedBox(width: 13),
          Text('从', style: AppTheme.caption.copyWith(fontSize: 12)),
          const SizedBox(width: 6),
          _HourChip(value: start, onChanged: onStart),
          const SizedBox(width: 10),
          Text('到', style: AppTheme.caption.copyWith(fontSize: 12)),
          const SizedBox(width: 6),
          _HourChip(value: end, onChanged: onEnd),
        ],
      ),
    );
  }
}

class _HourChip extends StatelessWidget {
  const _HourChip({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.remove_rounded, size: 15),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            onPressed: () => onChanged((value - 1 + 24) % 24),
          ),
          Text(
            '${value.toString().padLeft(2, '0')}:00',
            style: AppTheme.body.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add_rounded, size: 15),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            onPressed: () => onChanged((value + 1) % 24),
          ),
        ],
      ),
    );
  }
}
