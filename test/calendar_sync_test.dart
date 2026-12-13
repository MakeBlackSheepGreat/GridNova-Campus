import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/platform/platform_bridge.dart';
import 'package:gridnova_campus/sync/calendar_sync.dart';

void main() {
  final sem = Semester(
    id: 'fall',
    name: 'fall',
    startDate: DateTime(2026, 9, 1),
    totalWeeks: 20,
  );
  final old = Semester(
    id: 'old',
    name: 'old',
    startDate: DateTime(2021),
    totalWeeks: 20,
  );
  late Repository repo;
  late CalendarSync service;
  late List<CalendarEventSpec> written;
  bool granted = true;
  setUp(() {
    written = [];
    granted = true;
    service = CalendarSync(
      permissions: () async => PlatformPermissions(
        notifications: false,
        exactAlarm: false,
        batteryOptimization: false,
        calendar: granted,
      ),
      export: (events) async {
        written = events;
        return events.length;
      },
      clear: () async {
        written = [];
        return true;
      },
    );
    repo = Repository(
      VaultDocument(
        semesters: [old, sem],
        settings: const AppSettings(activeSemesterId: 'old'),
        courses: [const Course(id: 'c', semesterId: 'fall', name: '实验')],
        sessions: [
          const CourseSession(
            id: 'x',
            courseId: 'c',
            semesterId: 'fall',
            weekday: 3,
            startSlot: 1,
            endSlot: 2,
            weeks: {8, 6},
            location: 'A',
          ),
        ],
      ),
    );
  });
  test('固定导出学期，隔周课与按日查询一致，重复更新无重复', () async {
    for (var i = 0; i < 2; i++) {
      expect(await service.export(repo, 'fall'), 1);
      expect(written.single.weeks, [6, 8]);
      expect(
        written.single.start,
        repo.startOfSession(
          sem.dateOf(6, 3),
          repo.sessionsOn(sem.dateOf(6, 3)).single,
        ),
      );
      expect(repo.sessionsOn(sem.dateOf(7, 3)), isEmpty);
    }
    final settings = AppSettings.fromJson(
      repo.document.settings
          .copyWith(calendarExportEnabled: true, calendarSemesterId: 'fall')
          .toJson(),
    );
    expect(settings.calendarSemesterId, 'fall');
    expect(
      settings.copyWith(calendarExportEnabled: false).calendarSemesterId,
      isNull,
    );
  });
  test('调课后第六周周五、第八周周三，日历与实际查询一致', () async {
    repo.document.sessions.add(
      const CourseSession(
        id: 'changed',
        courseId: 'c',
        semesterId: 'fall',
        weekday: 5,
        startSlot: 3,
        endSlot: 4,
        weeks: {6},
        location: 'B',
        adjustedFrom: 'c|3|1|2#6',
      ),
    );
    repo.invalidateIndex();
    expect(await service.export(repo, 'fall'), 2);
    for (final e in written) {
      expect(repo.sessionsOn(e.start).single.location, e.location);
      expect(e.weeks.single, sem.weekOf(e.start));
    }
    expect(written.map((e) => e.location), unorderedEquals(['A', 'B']));
  });
  test('拒绝授权、缺少学期、无效数据、空导出均保留原日历，主动清理可重复', () async {
    await service.export(repo, 'fall');
    granted = false;
    expect(await service.export(repo, 'fall'), -1);
    expect(await service.clear(), isFalse);
    granted = true;
    expect(await service.export(repo, 'missing'), -2);
    expect(await service.export(repo, 'old'), 0);
    repo.document.sessions.add(
      repo.document.sessions.single.copyWith(endSlot: 500),
    );
    repo.invalidateIndex();
    expect(await service.export(repo, 'fall', allowEmpty: true), -2);
    expect(written, hasLength(1));
    expect(await service.clear(), isTrue);
    expect(await service.clear(), isTrue);
    expect(written, isEmpty);
  });
}
