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

class _BodyState extends State<_Body> with WidgetsBindingObserver {
  /// 平台权限的真实状态（非 Android 平台全是 false）。
  PlatformPermissions _perm = PlatformPermissions.none;
  bool _loaded = false;

  /// 正在发测试通知。
  bool _testing = false;
  bool _replanning = false;
  String _previewType = 'all';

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
    WidgetsBinding.instance.addObserver(this);
    _refreshPermissions();
    context.read<AppState>().refreshReminderStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshPermissions();
      context.read<AppState>().refreshReminderStatus();
    }
  }

  Future<void> _replan() async {
    if (_replanning) return;
    setState(() => _replanning = true);
    final state = context.read<AppState>();
    final count = await state.rescheduleReminders();
    if (!mounted) return;
    setState(() => _replanning = false);
    final status = state.reminderScheduleStatus;
    _toast(
      context,
      status.known
          ? '已向系统提交 ${status.registeredCount} 条提醒，候补 ${status.waitingCount} 条。通知是否显示取决于系统权限与设备状态。'
          : '已重新计算 $count 条提醒，但暂时无法读取 Android 登记状态',
    );
  }

  Future<void> _toggleNotifications(bool on, {String kind = 'class'}) async {
    final state = context.read<AppState>();
    if (on) {
      await _refreshPermissions();
      if (!mounted) return;
      if (!_perm.notifications) {
        await PlatformBridge.requestNotifications();
        if (!mounted) return;
        await _refreshPermissions();
        if (!mounted) return;
        if (!_perm.notifications) {
          _toast(context, '请授权通知后再开启提醒');
          return;
        }
      }
    }
    await state.updateInteraction(
      notificationsEnabled: kind == 'class' ? on : null,
      notifyOnExamDay: kind == 'exam' ? on : null,
      eventReminders: kind == 'event' ? on : null,
    );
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
            '通知权限必需。部分厂商会批量延后后台闹钟。精确闹钟与电池白名单可能改善送达时间，仍可能迟到。',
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
              desc: '部分厂商会延后后台闹钟。加入白名单可能改善送达时间，但仍可能迟到。',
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
        const _Label('提醒设置'),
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
            ],
            _Divider(),
            _Switch(
              icon: Icons.event_outlined,
              title: '日程提醒',
              desc: '按每条日程设置的时间提醒',
              value: s.eventReminders,
              onChanged: (v) => _toggleNotifications(v, kind: 'event'),
            ),
            _Divider(),
            _Switch(
              icon: Icons.assignment_outlined,
              title: '考试提醒',
              desc: '仅提醒已公布开考时间的考试',
              value: s.notifyOnExamDay,
              onChanged: (v) => _toggleNotifications(v, kind: 'exam'),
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
            _Divider(),
            ExpansionTile(
              title: const Text('提醒预览'),
              subtitle: const Text('候选排程。系统登记数与实际送达状态分开展示'),
              children: [
                Builder(
                  builder: (context) {
                    final all = s.plannedReminders;
                    final plan = _previewType == 'all'
                        ? all
                        : all
                              .where((item) => item.channel == _previewType)
                              .toList();
                    if (all.isEmpty) {
                      return const ListTile(title: Text('暂无待提醒事项'));
                    }
                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Wrap(
                            spacing: 8,
                            children: [
                              for (final entry in const [
                                ('all', '全部'),
                                ('class', '课程'),
                                ('exam', '考试'),
                                ('event', '日程'),
                              ])
                                ChoiceChip(
                                  label: Text(entry.$2),
                                  selected: _previewType == entry.$1,
                                  onSelected: (_) =>
                                      setState(() => _previewType = entry.$1),
                                ),
                            ],
                          ),
                        ),
                        ListTile(
                          dense: true,
                          title: Text('当前分类 ${plan.length} 条候选提醒'),
                        ),
                        if (plan.isEmpty)
                          const ListTile(title: Text('该分类没有待提醒事项')),
                        for (final item in plan)
                          ListTile(
                            title: Text(item.title),
                            subtitle: Text(
                              '${item.triggerAt.toString().substring(0, 16)}  ${item.body}',
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
            _Divider(),
            ListTile(
              leading: const Icon(Icons.fact_check_outlined),
              title: const Text('系统排程状态'),
              subtitle: Text(_reminderStatusText(s.reminderScheduleStatus)),
              trailing: IconButton(
                tooltip: '刷新状态',
                onPressed: () async {
                  await _refreshPermissions();
                  await s.refreshReminderStatus();
                },
                icon: const Icon(Icons.refresh),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _Action(
                icon: Icons.sync_rounded,
                title: '立即重新排程',
                desc: '根据当前课程、考试与日程重新提交到 Android',
                busy: _replanning,
                onTap: _replan,
              ),
            ),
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
                  Expanded(
                    child: Text(
                      'Android 16 实时活动（Live Updates）',
                      style: AppTheme.caption.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.warning,
                      ),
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
              desc:
                  s.calendarWarning ??
                  (s.settings.calendarSemesterId == null
                      ? '导出当前学期，调课或同步后自动更新'
                      : '自动更新 ${s.semesters.where((e) => e.id == s.settings.calendarSemesterId).firstOrNull?.name ?? '已选学期'}'),
              value: s.calendarExportEnabled,
              onChanged: (v) => _exportCalendar(context, v),
            ),
            if (s.calendarExportEnabled)
              TextButton(
                onPressed: () => _exportCalendar(context, true),
                child: const Text('用当前学期重新导出'),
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
                  '重新导出会替换该日历中的内容，其他日历保持不变。',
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

  String _reminderStatusText(ReminderScheduleStatus status) {
    if (!status.known) return 'Android 排程状态暂不可用，点刷新重试';
    if (status.failureReason == 'invalid_payload') {
      return '排程记录损坏，立即重新排程可尝试修复';
    }
    if (status.candidateCount == 0) return '当前没有未来提醒';
    final next = status.nextAt?.toLocal();
    final nextText = next == null
        ? ''
        : '；下一条候选 ${next.year}-${next.month.toString().padLeft(2, '0')}-${next.day.toString().padLeft(2, '0')} ${next.hour.toString().padLeft(2, '0')}:${next.minute.toString().padLeft(2, '0')}';
    final last = status.lastUpdatedAt?.toLocal();
    final updatedText = last == null
        ? ''
        : '；上次排程 ${last.month}-${last.day} ${last.hour.toString().padLeft(2, '0')}:${last.minute.toString().padLeft(2, '0')}';
    final reason = switch (status.failureReason) {
      'alarm_manager_unavailable' => '；系统闹钟服务不可用',
      'alarm_registration_denied' => '；部分系统闹钟登记被拒绝',
      'partial_registration' => '；部分系统闹钟登记失败，可重新排程',
      'legacy_payload' => '；旧版排程状态，重新排程后可更新',
      'invalid_payload' => '；排程记录损坏，重新排程可尝试修复',
      _ => '',
    };
    final permissionNote = !_perm.notifications
        ? '；通知权限关闭，提醒可能无法显示'
        : !_perm.exactAlarm
        ? '；精确闹钟未授权，系统可能延迟提醒'
        : '';
    return '系统已登记 ${status.registeredCount} 条，候补 ${status.waitingCount} 条，过期 ${status.expiredCount} 条$nextText$updatedText$reason$permissionNote。登记状态不代表已送达。';
  }

  Future<void> _exportCalendar(BuildContext context, bool enabled) async {
    final s = context.read<AppState>();

    // 关闭自动更新即使权限撤回也应可用。系统日历中的旧内容会保留，直到重新授权清理。
    if (enabled && !_perm.calendar) {
      await PlatformBridge.requestCalendar();
      await _refreshPermissions();
      if (!context.mounted) return;
      if (!_perm.calendar) {
        _toast(context, '需要日历权限才能导出');
        return;
      }
    }

    final n = await s.exportCalendar(enabled: enabled);
    if (!context.mounted) return;
    _toast(context, switch (n) {
      -1 when enabled => '没有日历权限，无法导出',
      -3 => '日历已更改，偏好保存失败，请重试',
      -2 => '日历更新失败，请检查系统日历并重试',
      -1 => '已关闭自动更新，系统日历中的旧课程暂时保留',
      0 => '当前学期没有可导出的课程',
      _ =>
        enabled
            ? '已写入 $n 条日历事件'
            : n < 0
            ? '已关闭自动更新，系统日历中的旧课程暂时保留'
            : '已从日历移除课程',
    });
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
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppTheme.outline),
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
