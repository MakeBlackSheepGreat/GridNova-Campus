import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

void main() {
  late Directory dir;
  late AppState state;
  setUp(() async {
    await appPlugins.detachStore();
    dir = await Directory.systemTemp.createTemp('edit_history_');
    state = AppState(
      vault: Vault(
        directory: dir,
        keyStore: InMemoryKeyStore(),
        crypto: CryptoService(),
      ),
    );
    await state.init();
    expect(await state.createVault(), isTrue);
  });
  tearDown(() async {
    state.dispose();
    await appPlugins.detachStore();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('添加日程进入最近操作历史，可撤销、重做，新操作清空重做栈', () async {
    final start = DateTime(2026, 12, 23, 10);
    expect(
      await state.addCalendarEvent(
        title: '交实验报告',
        startAt: start,
        endAt: start.add(const Duration(hours: 1)),
      ),
      isTrue,
    );
    expect(state.recentEdits.single.title, '添加日程');
    expect(state.recentEdits.single.detail, contains('交实验报告'));
    expect(state.canUndoEdit, isTrue);
    expect(await state.undoLastEdit(), isTrue);
    expect(state.calendarEvents, isEmpty);
    expect(state.canRedoEdit, isTrue);
    expect(await state.redoLastEdit(), isTrue);
    expect(state.calendarEvents.single.title, '交实验报告');
    expect(await state.undoLastEdit(), isTrue);
    expect(
      await state.addCalendarEvent(
        title: '新日程',
        startAt: start,
        endAt: start.add(const Duration(minutes: 30)),
      ),
      isTrue,
    );
    expect(state.canRedoEdit, isFalse);
    expect(state.recentEdits.single.detail, contains('新日程'));
  });

  test('自定义课程添加与删除可整体撤销/重做', () async {
    expect(
      await state.addCustomCourse(
        name: '高等数学',
        weekday: 1,
        startSlot: 1,
        endSlot: 2,
        weeks: {1, 2},
      ),
      isTrue,
    );
    expect(state.recentEdits.single.title, '添加自定义课程');
    expect(state.sessions, hasLength(1));
    expect(await state.undoLastEdit(), isTrue);
    expect(state.sessions, isEmpty);
    expect(state.customCourses, isEmpty);
    expect(await state.redoLastEdit(), isTrue);
    expect(state.sessions, hasLength(1));
    final id = state.customCourses.single.id;
    expect(await state.removeCustomCourse(id), isTrue);
    expect(state.customCourses, isEmpty);
    expect(await state.undoLastEdit(), isTrue);
    expect(state.customCourses.single.name, '高等数学');
    expect(state.sessions, hasLength(1));
  });

  test('调课写入历史，撤销恢复原时段，重做恢复新时段', () async {
    await state.addCustomCourse(
      name: '大学物理',
      weekday: 1,
      startSlot: 1,
      endSlot: 2,
      weeks: {1, 2},
    );
    final session = state.sessionsAtWeek(1, 1).single;
    final ok = await state.adjustSession(
      session: session,
      week: 1,
      onlyThisWeek: true,
      weekday: 3,
      startSlot: 3,
      endSlot: 4,
      location: '新教室',
    );
    expect(ok, isTrue);
    expect(state.recentEdits.first.title, '调课');
    expect(state.recentEdits.first.detail, contains('大学物理'));
    expect(state.sessionsAtWeek(1, 3).single.location, '新教室');
    expect(state.sessionsAtWeek(1, 1), isEmpty);
    expect(await state.undoLastEdit(), isTrue);
    expect(state.sessionsAtWeek(1, 1), hasLength(1));
    expect(state.sessionsAtWeek(1, 3), isEmpty);
    expect(await state.redoLastEdit(), isTrue);
    expect(state.sessionsAtWeek(1, 3).single.location, '新教室');
    expect(state.sessionsAtWeek(1, 1), isEmpty);
  });
}
