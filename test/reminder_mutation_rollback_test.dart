import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

class ToggleSaveVault extends Vault {
  ToggleSaveVault(Directory directory)
    : super(directory: directory, keyStore: InMemoryKeyStore());

  bool failSave = false;

  @override
  Future<void> save() async {
    if (failSave) throw const FileSystemException('simulated save failure');
    await super.save();
  }
}

void main() {
  late Directory directory;
  late ToggleSaveVault vault;
  late AppState state;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('reminder-rollback-');
    vault = ToggleSaveVault(directory);
    state = AppState(vault: vault);
    await state.init();
    expect(await state.createVault(), isTrue);
    final document = state.repository!.document;
    document.semesters.add(
      Semester(
        id: 'term',
        name: '测试学期',
        startDate: DateTime(2026, 9, 1),
        totalWeeks: 20,
      ),
    );
    document.settings = document.settings.copyWith(activeSemesterId: 'term');
    await vault.save();
  });

  tearDown(() async {
    state.dispose();
    await directory.delete(recursive: true);
  });

  test('新增自定义课程保存失败后从当前课表恢复', () async {
    vault.failSave = true;

    final added = await state.addCustomCourse(
      name: '临时课程',
      weekday: 3,
      startSlot: 1,
      endSlot: 2,
    );

    expect(added, isFalse);
    expect(state.customCourses, isEmpty);
    expect(state.repository!.document.sessions, isEmpty);
  });

  test('删除课程保存失败后恢复课程和课次', () async {
    final created = await state.addCustomCourse(
      name: '保留课程',
      weekday: 3,
      startSlot: 1,
      endSlot: 2,
    );
    expect(created, isTrue);
    final course = state.customCourses.single;
    final sessionCount = state.repository!.document.sessions.length;
    vault.failSave = true;

    expect(await state.removeCustomCourse(course.id), isFalse);
    expect(state.customCourses.single.id, course.id);
    expect(state.repository!.document.sessions, hasLength(sessionCount));
  });

  test('通知设置保存失败后恢复旧设置', () async {
    final previous = state.settings.notifyBeforeMinutes;
    vault.failSave = true;

    await state.updateSettings(
      state.settings.copyWith(notifyBeforeMinutes: previous + 10),
    );

    expect(state.settings.notifyBeforeMinutes, previous);
  });

  test('开关保存失败后恢复旧状态', () async {
    final previous = state.settings.notificationsEnabled;
    vault.failSave = true;

    await state.updateInteraction(notificationsEnabled: !previous);

    expect(state.settings.notificationsEnabled, previous);
  });

  test('删除带提醒的日程保存失败后保留日程', () async {
    final event = CalendarEvent(
      id: 'event',
      title: '保留日程',
      startAt: DateTime(2026, 9, 3, 10),
      endAt: DateTime(2026, 9, 3, 11),
      remindBeforeMinutes: 15,
    );
    state.repository!.document.calendarEvents.add(event);
    await vault.save();
    vault.failSave = true;

    await state.removeCalendarEvent(event.id);

    expect(state.calendarEvents.single.id, event.id);
  });

  test('调课写入失败后保留原课次，撤销失败后保留调课', () async {
    final added = await state.addCustomCourse(
      name: '调课回滚',
      weekday: 3,
      startSlot: 1,
      endSlot: 2,
      weeks: {1},
    );
    expect(added, isTrue);
    final repo = state.repository!;
    final original = repo.effectiveSessions('term').single;
    // 回滚走文档整卷快照（JSON 深拷贝），恢复出的是等价的新实例；
    // CourseSession 没有 operator==，所以按稳定身份键比对而不是比对象身份。
    final originalSessions = repo.document.sessions
        .map((s) => (s.id, s.courseId, s.slotKey, s.adjustedFrom))
        .toList();
    vault.failSave = true;

    await state.adjustSession(
      session: original,
      week: 1,
      onlyThisWeek: true,
      weekday: 5,
      startSlot: 3,
      endSlot: 4,
    );

    expect(
      state.repository!.document.sessions
          .map((s) => (s.id, s.courseId, s.slotKey, s.adjustedFrom))
          .toList(),
      originalSessions,
    );
    vault.failSave = false;
    await state.adjustSession(
      session: original,
      week: 1,
      onlyThisWeek: true,
      weekday: 5,
      startSlot: 3,
      endSlot: 4,
    );
    final adjusted = state.repository!.document.sessions.singleWhere(
      (session) => session.adjustedFrom != null,
    );
    vault.failSave = true;

    await state.removeAdjustment(adjusted);

    expect(
      state.repository!.document.sessions.any(
        (session) => session.id == adjusted.id,
      ),
      isTrue,
    );
  });
}
