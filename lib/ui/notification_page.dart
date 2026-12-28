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
/// 行项统一走 [SettingsTile]，分组标题与卡片来自主题页 kit。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../platform/platform_bridge.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/settings_kit.dart';
import 'widgets/theme_page_kit.dart';

part 'notification_widgets.dart';

Future<void> showNotificationPage(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const NotificationPage()));
}

class NotificationPage extends StatelessWidget {
  const NotificationPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ThemePageScaffold(title: '通知', body: _Body());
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

    return ThemePageListView(
      children: [
        // ── 权限 ──
        if (!_loaded)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Text(
              '正在读取权限状态…',
              style: AppTheme.caption.copyWith(
                fontSize: 12.5,
                height: 1.45,
                color: AppTheme.textTertiary,
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
          child: Text(
            '通知权限必需。部分厂商会批量延后后台闹钟。精确闹钟与电池白名单可能改善送达时间，仍可能迟到。',
            style: AppTheme.caption.copyWith(
              fontSize: 12.5,
              height: 1.45,
              color: AppTheme.textSecondary.withValues(alpha: 0.78),
            ),
          ),
        ),
        const ThemePageSectionLabel('权限'),
        ThemePageCard(
          children: [
            SettingsTile(
              icon: Icons.notifications_active_outlined,
              title: '通知权限',
              subtitle: '允许应用发送提醒',
              trailing: _PermissionBadge(granted: _perm.notifications),
              onTap: () async {
                await PlatformBridge.requestNotifications();
                await _refreshPermissions();
              },
            ),
            const SettingsDivider(),
            SettingsTile(
              icon: Icons.alarm_rounded,
              title: '精确闹钟',
              subtitle: 'Android 12+ 需要单独授权，否则提醒可能延迟几分钟',
              trailing: _PermissionBadge(granted: _perm.exactAlarm),
              onTap: () async {
                await PlatformBridge.requestExactAlarm();
                // 跳设置页回来后稍等一下再查状态
                await Future<void>.delayed(const Duration(seconds: 1));
                await _refreshPermissions();
              },
            ),
            const SettingsDivider(),
            SettingsTile(
              icon: Icons.battery_saver_rounded,
              title: '忽略电池优化',
              subtitle: '部分厂商会延后后台闹钟。加入白名单可能改善送达时间，但仍可能迟到。',
              trailing: _PermissionBadge(granted: _perm.batteryOptimization),
              onTap: () async {
                await PlatformBridge.requestIgnoreBattery();
                await Future<void>.delayed(const Duration(seconds: 1));
                await _refreshPermissions();
              },
            ),
          ],
        ),

        // ── 提醒 ──
        const ThemePageSectionLabel('提醒设置'),
        ThemePageCard(
          children: [
            SettingsTile(
              icon: Icons.school_outlined,
              title: '开启上课提醒',
              subtitle: '每节课前推送通知，含课程名与教室',
              trailing: Switch(
                value: s.notificationsEnabled,
                onChanged: _toggleNotifications,
              ),
            ),
            if (s.notificationsEnabled) ...[
              const SettingsDivider(),
              _sliderRow(
                icon: Icons.schedule_rounded,
                title: '提前提醒',
                subtitle: '上课前多久推送',
                display: '${s.notifyBeforeMinutes} 分钟',
                value: s.notifyBeforeMinutes.toDouble(),
                min: 5,
                max: 60,
                divisions: 11,
                onChanged: (v) => upd(notifyBeforeMinutes: v.round()),
              ),
            ],
            const SettingsDivider(),
            SettingsTile(
              icon: Icons.event_outlined,
              title: '日程提醒',
              subtitle: '按每条日程设置的时间提醒',
              trailing: Switch(
                value: s.eventReminders,
                onChanged: (v) => _toggleNotifications(v, kind: 'event'),
              ),
            ),
            const SettingsDivider(),
            SettingsTile(
              icon: Icons.assignment_outlined,
              title: '考试提醒',
              subtitle: '仅提醒已公布开考时间的考试',
              trailing: Switch(
                value: s.notifyOnExamDay,
                onChanged: (v) => _toggleNotifications(v, kind: 'exam'),
              ),
            ),
            if (s.notifyOnExamDay) ...[
              const SettingsDivider(),
              _sliderRow(
                icon: Icons.timer_outlined,
                title: '考试提前量',
                subtitle: '考试前多久推送',
                display: '${s.notifyExamBeforeMinutes} 分钟',
                value: s.notifyExamBeforeMinutes.toDouble(),
                min: 15,
                max: 180,
                divisions: 11,
                onChanged: (v) => upd(notifyExamBeforeMinutes: v.round()),
              ),
            ],
            const SettingsDivider(),
            SettingsTile(
              icon: Icons.bedtime_outlined,
              title: '免打扰时段',
              subtitle: '这段时间内不推送',
              trailing: Switch(
                value: s.quietHoursEnabled,
                onChanged: (v) => upd(quietHoursEnabled: v),
              ),
            ),
            if (s.quietHoursEnabled) ...[
              const SettingsDivider(),
              _HourRange(
                start: s.quietHoursStart,
                end: s.quietHoursEnd,
                onStart: (v) => upd(quietHoursStart: v),
                onEnd: (v) => upd(quietHoursEnd: v),
              ),
            ],
            const SettingsDivider(),
            SettingsTile(
              icon: Icons.campaign_outlined,
              title: '发送测试通知',
              subtitle: _testHint,
              trailing: _ActionTrailing(busy: _testing),
              onTap: _fireTest,
            ),
            const SettingsDivider(),
            _PreviewSection(
              items: s.plannedReminders,
              previewType: _previewType,
              onTypeChanged: (type) => setState(() => _previewType = type),
            ),
            const SettingsDivider(),
            SettingsTile(
              icon: Icons.fact_check_outlined,
              title: '系统排程状态',
              subtitle: _reminderStatusText(s.reminderScheduleStatus),
              trailing: IconButton(
                tooltip: '刷新状态',
                onPressed: () async {
                  await _refreshPermissions();
                  await s.refreshReminderStatus();
                },
                icon: const Icon(Icons.refresh),
              ),
            ),
            const SettingsDivider(),
            SettingsTile(
              icon: Icons.sync_rounded,
              title: '立即重新排程',
              subtitle: '根据当前课程、考试与日程重新提交到 Android',
              trailing: _ActionTrailing(busy: _replanning),
              onTap: _replan,
            ),
          ],
        ),

        // ── 实时活动 ──
        const ThemePageSectionLabel('实时活动'),
        ThemePageCard(
          children: [
            SettingsTile(
              icon: Icons.dynamic_feed_outlined,
              title: '显示实时活动',
              subtitle:
                  '上课进行中时，在状态栏胶囊和锁屏上显示剩余时间；'
                  '支持的手机会放进灵动岛',
              trailing: Switch(
                value: s.liveUpdatesEnabled,
                onChanged: (v) => upd(liveUpdatesEnabled: v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ThemePageCard(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Android 16 实时活动（Live Updates）',
                        style: AppTheme.body.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                        ),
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
                          fontSize: 12.5,
                          height: 1.6,
                          color: AppTheme.textSecondary.withValues(alpha: 0.78),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),

        // ── 日历 ──
        const ThemePageSectionLabel('日历'),
        ThemePageCard(
          children: [
            SettingsTile(
              icon: Icons.calendar_month_outlined,
              title: '导出课程到日历',
              subtitle:
                  s.calendarWarning ??
                  (s.settings.calendarSemesterId == null
                      ? '导出当前学期，调课或同步后自动更新'
                      : '自动更新 ${s.semesters.where((e) => e.id == s.settings.calendarSemesterId).firstOrNull?.name ?? '已选学期'}'),
              trailing: Switch(
                value: s.calendarExportEnabled,
                onChanged: (v) => _exportCalendar(context, v),
              ),
            ),
            if (s.calendarExportEnabled) ...[
              const SettingsDivider(),
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: TextButton(
                    onPressed: () => _exportCalendar(context, true),
                    child: const Text('用当前学期重新导出'),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        ThemePageCard(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '导出会创建一条名为「格新校园」的日历，'
                    '重复规则按上课周次生成。'
                    '重新导出会替换该日历中的内容，其他日历保持不变。',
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
