import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/platform/platform_bridge.dart';

void main() {
  test('原生状态映射候选数、登记数、过期数和时间', () {
    final status = ReminderScheduleStatus.fromMap({
      'candidateCount': 100,
      'registeredCount': 48,
      'waitingCount': 52,
      'expiredCount': 2,
      'nextAt': 1_800_000_000_000,
      'lastUpdatedAt': 1_799_000_000_000,
      'failureReason': 'partial_registration',
    });

    expect(status.known, isTrue);
    expect(status.candidateCount, 100);
    expect(status.registeredCount, 48);
    expect(status.waitingCount, 52);
    expect(status.expiredCount, 2);
    expect(status.nextAt!.millisecondsSinceEpoch, 1_800_000_000_000);
    expect(status.lastUpdatedAt!.millisecondsSinceEpoch, 1_799_000_000_000);
    expect(status.failureReason, 'partial_registration');
  });

  test('字段缺失和未知平台状态不伪装成已登记', () {
    final empty = ReminderScheduleStatus.fromMap(const {});
    expect(empty.known, isTrue);
    expect(empty.registeredCount, 0);
    expect(empty.nextAt, isNull);
    expect(ReminderScheduleStatus.unavailable.known, isFalse);
  });
}
