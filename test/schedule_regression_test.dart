import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

import 'package:gridnova_campus/sync/reminder_service.dart';

void main() {
  late AppState state;
  late Directory temp;
  late CourseSession orig;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('gridnova_review_');
    state = AppState(
      vault: Vault(
        directory: temp,
        keyStore: InMemoryKeyStore(),
        crypto: CryptoService(),
      ),
    );
    await state.init();
    await state.createVault();
    final repo = state.repository!;
    final sem = state.semester!;
    repo.document.courses.add(
      Course(id: 'c', semesterId: sem.id, name: 'Test'),
    );
    orig = CourseSession(
      id: 's',
      courseId: 'c',
      semesterId: sem.id,
      weekday: 3,
      startSlot: 3,
      endSlot: 4,
      weeks: {6, 8},
    );
    repo.document.sessions.add(orig);
    repo.invalidateIndex();
  });
  tearDown(() async {
    state.dispose();
    await temp.delete(recursive: true);
  });
  test('one lesson moved Wed to Fri should have one reminder', () async {
    final sem = state.semester!;
    await state.adjustSession(
      session: orig,
      week: 6,
      onlyThisWeek: true,
      weekday: 5,
      startSlot: 5,
      endSlot: 6,
    );
    final monday = sem.dateOf(6, 1);
    expect(state.sessionsAtWeek(6, 3), isEmpty);
    expect(state.sessionsAtWeek(6, 5), hasLength(1));
    final specs = ReminderService.buildSpecs(
      repo: state.repository!,
      semester: sem,
      now: monday,
      beforeMinutes: 10,
      examBeforeMinutes: 30,
      notifyOnExamDay: true,
      quietHoursEnabled: false,
      quietStart: 23,
      quietEnd: 7,
    );
    expect(specs.map((e) => e.triggerAt.weekday).toList(), [5]);
  });
  test('move subsequent occurrences: weeks 6 and 8', () async {
    await state.adjustSession(
      session: orig,
      week: 6,
      onlyThisWeek: false,
      weekday: 5,
      startSlot: 5,
      endSlot: 6,
    );
    expect(
      [
        for (var w = 6; w <= state.semester!.totalWeeks; w++)
          if (state.sessionsAtWeek(w, 5).isNotEmpty) w,
      ],
      [6, 8],
    );
  });
  test('move an already moved lesson again', () async {
    await state.adjustSession(
      session: orig,
      week: 6,
      onlyThisWeek: true,
      weekday: 5,
      startSlot: 5,
      endSlot: 6,
    );
    final adj = state.sessionsAtWeek(6, 5).single;
    await state.adjustSession(
      session: adj,
      week: 6,
      onlyThisWeek: true,
      weekday: 4,
      startSlot: 5,
      endSlot: 6,
    );
    expect(
      [
        for (var d = 1; d <= 7; d++)
          if (state.sessionsAtWeek(6, d).isNotEmpty) d,
      ],
      [4],
    );
  });
}
