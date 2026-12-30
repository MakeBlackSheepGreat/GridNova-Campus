/// 平台能力桥接（Dart 侧）。
///
/// 对应 Android 的 [PlatformBridge]，把通知、权限、日历、实时活动
/// 四块能力包装成类型安全的 API。
///
/// **非 Android 平台全部降级为 no-op**：iOS / 桌面端没有对应的
/// 平台实现，调用返回 false / 空值，UI 据此显示「当前平台不支持」。
library;

import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android 上调用系统安装器的结果。
enum ApkInstallStatus { started, permissionRequired, failed }

/// 权限状态快照。
class PlatformPermissions {
  const PlatformPermissions({
    required this.notifications,
    required this.exactAlarm,
    required this.batteryOptimization,
    required this.calendar,
  });

  final bool notifications;
  final bool exactAlarm;
  final bool batteryOptimization;
  final bool calendar;

  static const none = PlatformPermissions(
    notifications: false,
    exactAlarm: false,
    batteryOptimization: false,
    calendar: false,
  );

  factory PlatformPermissions.fromMap(Map<Object?, Object?> m) =>
      PlatformPermissions(
        notifications: m['notifications'] as bool? ?? false,
        exactAlarm: m['exactAlarm'] as bool? ?? false,
        batteryOptimization: m['batteryOptimization'] as bool? ?? false,
        calendar: m['calendar'] as bool? ?? false,
      );
}

/// Snapshot of the candidate queue and alarms registered with Android.
/// It reports scheduling state and does not claim that a notification was delivered.
class ReminderScheduleStatus {
  const ReminderScheduleStatus({
    required this.candidateCount,
    required this.registeredCount,
    required this.waitingCount,
    required this.expiredCount,
    required this.nextAt,
    required this.lastUpdatedAt,
    required this.failureReason,
    required this.known,
  });

  final int candidateCount;
  final int registeredCount;
  final int waitingCount;
  final int expiredCount;
  final DateTime? nextAt;
  final DateTime? lastUpdatedAt;
  final String? failureReason;
  final bool known;

  static const unavailable = ReminderScheduleStatus(
    candidateCount: 0,
    registeredCount: 0,
    waitingCount: 0,
    expiredCount: 0,
    nextAt: null,
    lastUpdatedAt: null,
    failureReason: null,
    known: false,
  );

  factory ReminderScheduleStatus.fromMap(Map<Object?, Object?> map) {
    DateTime? date(Object? value) {
      if (value is! num || value <= 0) return null;
      return DateTime.fromMillisecondsSinceEpoch(value.toInt());
    }

    return ReminderScheduleStatus(
      candidateCount: (map['candidateCount'] as num?)?.toInt() ?? 0,
      registeredCount: (map['registeredCount'] as num?)?.toInt() ?? 0,
      waitingCount: (map['waitingCount'] as num?)?.toInt() ?? 0,
      expiredCount: (map['expiredCount'] as num?)?.toInt() ?? 0,
      nextAt: date(map['nextAt']),
      lastUpdatedAt: date(map['lastUpdatedAt']),
      failureReason: map['failureReason'] as String?,
      known: true,
    );
  }
}

/// 一条待排的提醒。
class ReminderSpec {
  const ReminderSpec({
    required this.id,
    required this.triggerAt,
    required this.channel,
    required this.title,
    required this.body,
    this.subText,
  });

  final int id;
  final DateTime triggerAt;

  /// `class` / `exam` / `event`。
  final String channel;
  final String title;
  final String body;
  final String? subText;

  /// Dart 侧的短名映射到原生渠道 id。
  ///
  /// 三个渠道分开是因为用户可能想保留考试提醒、关掉每节课的提醒，
  /// 或者反过来——合在一个渠道里就没法单独控制。
  static const Map<String, String> _channelIds = {
    'class': 'gridnova_class_reminder',
    'exam': 'gridnova_exam_reminder',
    'event': 'gridnova_event_reminder',
  };

  Map<String, Object?> toMap() => {
    'id': id,
    'at': triggerAt.millisecondsSinceEpoch,
    'channel': _channelIds[channel] ?? 'gridnova_class_reminder',
    'title': title,
    'body': body,
    if (subText != null) 'subText': subText,
  };
}

/// 一条要写进日历的课程事件。
class CalendarEventSpec {
  const CalendarEventSpec({
    required this.name,
    required this.start,
    required this.minutes,
    required this.weeks,
    this.location,
    this.teacher,
  });

  final String name;
  final DateTime start;
  final int minutes;
  final List<int> weeks;
  final String? location;
  final String? teacher;

  Map<String, Object?> toMap() => {
    'name': name,
    'start': start.millisecondsSinceEpoch,
    'minutes': minutes,
    'weeks': weeks,
    if (location != null) 'location': location,
    if (teacher != null) 'teacher': teacher,
  };
}

class LiveUpdateSpec {
  const LiveUpdateSpec({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.startedAt,
    required this.endsAt,
  });

  final String key;
  final String title;
  final String subtitle;
  final DateTime startedAt;
  final DateTime endsAt;

  Map<String, Object?> toMap() => {
    'key': key,
    'title': title,
    'subtitle': subtitle,
    'startedAt': startedAt.millisecondsSinceEpoch,
    'endsAt': endsAt.millisecondsSinceEpoch,
  };
}

class PlatformBridge {
  PlatformBridge._();

  static const _channel = MethodChannel('cn.gridnova.campus/platform');

  /// 是否在 Android 上（其他平台全部降级）。
  static bool get supported => !kIsWeb && Platform.isAndroid;

  static void listenForWidgetNavigation(void Function(String route) onRoute) {
    if (!supported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'openWidgetPage' && call.arguments is String) {
        onRoute(call.arguments as String);
      }
    });
  }

  /// 读取权限状态。
  static Future<PlatformPermissions> permissions() async {
    if (!supported) return PlatformPermissions.none;
    try {
      final r = await _channel.invokeMethod<Map<Object?, Object?>>(
        'permissionStatus',
      );
      if (r == null) return PlatformPermissions.none;
      return PlatformPermissions.fromMap(r);
    } catch (e) {
      debugPrint('[platform] permissionStatus 失败: $e');
      return PlatformPermissions.none;
    }
  }

  /// 申请通知权限（Android 13+ 弹系统窗）。
  /// 立刻发一条测试通知。
  ///
  /// 提醒是「等到某个时刻才发生」的功能，设完开关没法当场确认通不通。
  /// 这个入口用来验证「通知权限 → 渠道 → 弹窗」整条链路。
  /// 返回 true 表示系统接受了这条通知（不代表用户一定看到了）。
  /// [variant] 只在诊断时用：
  ///   default      普通通知
  ///   noAutoCancel 关掉 autoCancel
  ///   ongoing      常驻通知
  static Future<bool> fireTestReminder({String variant = 'default'}) async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('fireTestReminder', {
            'variant': variant,
          }) ??
          false;
    } catch (e) {
      debugPrint('[platform] fireTestReminder 失败: $e');
      return false;
    }
  }

  static Future<bool> requestNotifications() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('requestNotifications') ?? false;
    } catch (e) {
      debugPrint('[platform] requestNotifications 失败: $e');
      return false;
    }
  }

  /// 跳到系统设置申请精确闹钟权限。
  ///
  /// 注意：这个 API 没有运行时弹窗，只能跳设置页，用户返回后
  /// 需要重新调 [permissions] 查询实际结果。
  static Future<void> requestExactAlarm() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<bool>('requestExactAlarm');
    } catch (e) {
      debugPrint('[platform] requestExactAlarm 失败: $e');
    }
  }

  /// 请求加入电池优化白名单。
  static Future<void> requestIgnoreBattery() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<bool>('requestIgnoreBattery');
    } catch (e) {
      debugPrint('[platform] requestIgnoreBattery 失败: $e');
    }
  }

  /// 申请日历读写权限。
  static Future<bool> requestCalendar() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('requestCalendar') ?? false;
    } catch (e) {
      debugPrint('[platform] requestCalendar 失败: $e');
      return false;
    }
  }

  /// 用新的提醒列表替换全部已排任务。
  ///
  /// 返回实际排成功的条数。
  static Future<int> scheduleReminders(List<ReminderSpec> reminders) async {
    if (!supported) return 0;
    try {
      final r = await _channel.invokeMethod<int>('scheduleReminders', {
        'reminders': reminders.map((e) => e.toMap()).toList(),
      });
      return r ?? 0;
    } catch (e) {
      debugPrint('[platform] scheduleReminders 失败: $e');
      return 0;
    }
  }

  static Future<ReminderScheduleStatus> reminderStatus() async {
    if (!supported) return ReminderScheduleStatus.unavailable;
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'reminderStatus',
      );
      return result == null
          ? ReminderScheduleStatus.unavailable
          : ReminderScheduleStatus.fromMap(result);
    } catch (e) {
      debugPrint('[platform] reminderStatus 失败: $e');
      return ReminderScheduleStatus.unavailable;
    }
  }

  /// 取消全部提醒。
  static Future<void> cancelReminders() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<bool>('cancelReminders');
    } catch (e) {
      debugPrint('[platform] cancelReminders 失败: $e');
    }
  }

  /// Update launcher data. The payload is a minimal projection and is cleared
  /// whenever the vault is locked.
  static Future<void> updateWidgets(String snapshot) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<bool>('updateWidgets', {
        'snapshot': snapshot,
      });
    } catch (e) {
      debugPrint('[platform] updateWidgets 失败: $e');
    }
  }

  /// 导出课程到系统日历。
  ///
  /// 返回写入的事件数；-1 表示没有权限。
  static Future<int> exportCalendar(List<CalendarEventSpec> events) async {
    if (!supported) return -1;
    try {
      final json = jsonEncode(events.map((event) => event.toMap()).toList());
      final r = await _channel.invokeMethod<int>('calendarExport', {
        'events': json,
      });
      return r ?? 0;
    } catch (e) {
      debugPrint('[platform] calendarExport 失败: $e');
      return -2;
    }
  }

  /// 清空导出到日历的内容。
  static Future<bool> clearCalendar() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('calendarClear') ?? false;
    } catch (e) {
      debugPrint('[platform] calendarClear 失败: $e');
      return false;
    }
  }

  /// 开始一个实时活动。
  static Future<bool> startLiveUpdate({
    required String title,
    required String subtitle,
    required DateTime startedAt,
    required DateTime endsAt,
  }) async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('liveUpdateStart', {
            'title': title,
            'subtitle': subtitle,
            'startedAt': startedAt.millisecondsSinceEpoch,
            'endsAt': endsAt.millisecondsSinceEpoch,
          }) ??
          false;
    } catch (e) {
      debugPrint('[platform] liveUpdateStart 失败: $e');
      return false;
    }
  }

  /// 结束实时活动。
  static Future<void> stopLiveUpdate() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<bool>('liveUpdateStop');
    } catch (e) {
      debugPrint('[platform] liveUpdateStop 失败: $e');
    }
  }

  static Future<bool> scheduleLiveUpdates(List<LiveUpdateSpec> updates) async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('scheduleLiveUpdates', {
            'updates': updates.map((item) => item.toMap()).toList(),
          }) ??
          false;
    } catch (e) {
      debugPrint('[platform] scheduleLiveUpdates 失败: $e');
      return false;
    }
  }

  /// 按强度触发一次震动（0.0 ~ 1.0 无级）。
  ///
  /// Android 侧用 VibrationEffect 的 amplitude 实现真正无级；
  /// 其他平台退回 Flutter 的三档 HapticFeedback。
  static Future<void> hapticBuzz(double intensity) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<bool>('hapticBuzz', {
        'intensity': intensity.clamp(0.0, 1.0),
      });
    } catch (e) {
      debugPrint('[platform] hapticBuzz 失败: $e');
    }
  }

  /// 当前设备是否可能支持实时活动（API 36+）。
  static Future<bool> liveUpdateSupported() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('liveUpdateSupported') ?? false;
    } catch (e) {
      return false;
    }
  }

  /// 更新判定需要的平台信息（Android 的 ABI 列表与 IANA 时区）。
  ///
  /// 其它平台返回 null，由 Dart 侧用 [DateTime] 和语言标签补齐。
  static Future<Map<String, Object?>?> updateDeviceInfo() async {
    if (!supported) return null;
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'updateDeviceInfo',
      );
      if (result == null) return null;
      return result.map((key, value) => MapEntry(key.toString(), value));
    } catch (e) {
      debugPrint('[platform] updateDeviceInfo 失败: $e');
      return null;
    }
  }

  /// 把已下载的 APK 交给 Android 系统安装程序。
  ///
  /// 未授予「安装未知应用」权限时，原生侧会打开对应系统设置页并返回
  /// [ApkInstallStatus.permissionRequired]。
  static Future<ApkInstallStatus> installUpdateApk(String path) async {
    if (!supported) return ApkInstallStatus.failed;
    try {
      final result = await _channel.invokeMethod<String>('installUpdate', {
        'path': path,
      });
      return switch (result) {
        'started' => ApkInstallStatus.started,
        'permission_required' => ApkInstallStatus.permissionRequired,
        _ => ApkInstallStatus.failed,
      };
    } catch (e) {
      debugPrint('[platform] installUpdate 失败: $e');
      return ApkInstallStatus.failed;
    }
  }

  /// 读取系统 WebView 里该地址的 `Cookie` 头字符串（形如 `a=1; b=2`）。
  ///
  /// 统一身份认证只有 Cookie 生效：用户在应用内浏览器登录一次之后，宿主把该
  /// 站点的 Cookie 交给插件会话，插件就不用再收账号密码。这里只读取、不写入，
  /// 也不解析内容；返回 null 表示没有会话、平台不支持或读取失败。
  ///
  /// 非 Android 平台直接返回 null 而不报错：调用方按「没读到凭据」提示重试。
  static Future<String?> webviewCookie(String url) async {
    if (!supported) return null;
    final trimmed = url.trim();
    if (trimmed.isEmpty) return null;
    try {
      final value = await _channel.invokeMethod<String>('webviewCookie', {
        'url': trimmed,
      });
      final text = value?.trim();
      if (text == null || text.isEmpty) return null;
      return text;
    } catch (e) {
      debugPrint('[platform] webviewCookie 失败: $e');
      return null;
    }
  }
}
