// ignore_for_file: avoid_print

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:gridnova_campus/platform/platform_bridge.dart';
import 'device_acceptance_guard.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(requireDeviceAcceptanceBuild);

  testWidgets(
    '真实日历 Provider 与 AlarmManager 通知送达',
    (tester) async {
      var permission = await PlatformBridge.permissions();
      for (
        var attempt = 0;
        attempt < 30 &&
            (!permission.notifications ||
                !permission.calendar ||
                !permission.batteryOptimization);
        attempt++
      ) {
        print('[device-acceptance] waiting for isolated app permissions');
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(seconds: 2)),
        );
        permission = await PlatformBridge.permissions();
      }
      print(
        '[device-acceptance] permissions '
        'notifications=${permission.notifications} '
        'exactAlarm=${permission.exactAlarm} '
        'batteryOptimization=${permission.batteryOptimization} '
        'calendar=${permission.calendar}',
      );
      expect(permission.notifications, isTrue);
      expect(permission.calendar, isTrue);
      expect(
        permission.batteryOptimization,
        isTrue,
        reason:
            'NX302J will delay exact alarms without the isolated test app on its battery whitelist',
      );

      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final start = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 10);
      final events = [
        CalendarEventSpec(
          name: 'GridNova 设备验收课程',
          start: start,
          minutes: 45,
          weeks: const [1, 3],
          location: '验收楼 A101',
        ),
      ];
      addTearDown(() async {
        await PlatformBridge.cancelReminders();
        await PlatformBridge.clearCalendar();
      });

      final firstExport = await PlatformBridge.exportCalendar(events);
      expect(firstExport, 2, reason: '隔周课程应写入两个单次日历事件');
      final secondExport = await PlatformBridge.exportCalendar(events);
      expect(secondExport, 2, reason: '重复导出应替换而非叠加');
      expect(await PlatformBridge.clearCalendar(), isTrue);

      final trigger = DateTime.now().add(const Duration(seconds: 20));
      final scheduled = await PlatformBridge.scheduleReminders([
        for (var i = 0; i < 49; i++)
          ReminderSpec(
            id: 50000 + i,
            triggerAt: trigger.add(Duration(hours: i)),
            channel: 'event',
            title: 'GridNova 设备验收提醒',
            body: 'AlarmManager 真实送达测试',
          ),
      ]);
      expect(scheduled, 48, reason: '系统应登记首批 48 条提醒');
      final before = await PlatformBridge.reminderStatus();
      expect(before.known, isTrue);
      expect(before.candidateCount, 49);
      expect(before.waitingCount, 1);
      expect(before.registeredCount, 48);
      print(
        '[device-acceptance] alarm scheduled at ${trigger.toIso8601String()}',
      );

      var delivered = false;
      DateTime? deliveredAt;
      await tester.runAsync(() async {
        for (var attempt = 0; attempt < 240; attempt++) {
          await Future<void>.delayed(const Duration(seconds: 2));
          final status = await PlatformBridge.reminderStatus();
          if (status.known &&
              status.candidateCount == 48 &&
              status.registeredCount == 48 &&
              status.waitingCount == 0 &&
              status.expiredCount == 0) {
            delivered = true;
            deliveredAt = DateTime.now();
            break;
          }
        }
      });
      expect(delivered, isTrue, reason: 'AlarmManager 广播应触发 receiver 并消费队列');
      print(
        '[device-acceptance] reminder triggerAt=${trigger.toIso8601String()} '
        'receiverAt=${deliveredAt?.toIso8601String()} '
        'lateBy=${deliveredAt?.difference(trigger).inSeconds}s',
      );

      await PlatformBridge.cancelReminders();
      expect((await PlatformBridge.reminderStatus()).candidateCount, 0);
      print(
        '[device-acceptance] calendar=inserted-twice-and-cleared '
        'alarm=window-refilled-and-cleared notification=${trigger.toIso8601String()}',
      );
    },
    timeout: const Timeout(Duration(minutes: 9)),
  );
}
