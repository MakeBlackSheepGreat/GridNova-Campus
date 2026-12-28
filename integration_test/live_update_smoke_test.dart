import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:gridnova_campus/main.dart' as app;
import 'package:gridnova_campus/platform/platform_bridge.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Android live update bridge posts and cancels a course notice', (
    tester,
  ) async {
    app.main();
    await tester.pumpAndSettle();

    var permissions = await PlatformBridge.permissions();
    if (!permissions.notifications) {
      await PlatformBridge.requestNotifications();
      permissions = await PlatformBridge.permissions();
    }
    expect(permissions.notifications, isTrue);
    expect(await PlatformBridge.liveUpdateSupported(), isTrue);

    final startedAt = DateTime.now().subtract(const Duration(minutes: 5));
    final endsAt = DateTime.now().add(const Duration(minutes: 25));
    final started = await PlatformBridge.startLiveUpdate(
      title: '课程实时通知诊断',
      subtitle: '原生实时通知桥接测试',
      startedAt: startedAt,
      endsAt: endsAt,
    );
    expect(started, isTrue);

    final alarmStartsAt = DateTime.now().add(const Duration(seconds: 6));
    final alarmEndsAt = DateTime.now().add(const Duration(minutes: 1));
    final scheduled = await PlatformBridge.scheduleLiveUpdates([
      LiveUpdateSpec(
        key: 'synthetic-live-course',
        title: '课程闹钟触发诊断',
        subtitle: 'Android 原生课程开始闹钟',
        startedAt: alarmStartsAt,
        endsAt: alarmEndsAt,
      ),
    ]);
    expect(scheduled, isTrue);

    await Future<void>.delayed(const Duration(seconds: 20));
    await PlatformBridge.stopLiveUpdate();
    await PlatformBridge.scheduleLiveUpdates(const []);
  });
}
