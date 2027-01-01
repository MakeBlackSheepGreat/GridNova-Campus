import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_import.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

/// 应用首次启动会按启动时刻种一个「当前学期」（见 `app_state_lifecycle_part.dart`
/// 的 `_seedDefaultSemester`）。测试跟随同一条规则推导，避免每到学期边界就红一片。
final DateTime _now = DateTime.now();

int _seededYear(DateTime now) => now.month >= 8 ? now.year : now.year - 1;
int _seededIndex(DateTime now) => now.month >= 8 ? 1 : 2;

String _termId(DateTime now) {
  final year = _seededYear(now);
  return '$year-${year + 1}-${_seededIndex(now)}';
}

String _termStartDate(DateTime now) {
  final year = _seededYear(now);
  final start =
      _seededIndex(now) == 1 ? DateTime(year, 9, 1) : DateTime(year + 1, 2, 23);
  return start.toIso8601String().substring(0, 10);
}

/// 当前学期与历史学期：用来验证同一 sourceId 的课表按学期分档，互不覆盖。
final String _currentTerm = _termId(_now);
final String _currentStart = _termStartDate(_now);
const _historyTerm = '2025-2026-2';
final String _historyStart = DateTime(_seededYear(_now) - 2, 2, 23)
    .toIso8601String()
    .substring(0, 10);
const _sourceId = 'org.example.campus-v2';

Map<String, Object?> _semester(String id, String startDate) => {
  'id': id,
  'name': id,
  'startDate': startDate,
  'totalWeeks': 20,
};

/// 教务里同一门课跨学期共用课程号，所以两学期都用显式课程 id `kch-001`。
/// 时段 id 交给宿主派生，这样两个学期的同格时段天然是两条记录。
Map<String, Object?> _payload({
  required String semesterId,
  required String startDate,
  String courseName = '高等数学',
  String location = 'A101',
  bool rowsCarrySemester = true,
  String? explicitSessionId,
}) {
  return {
    'semesters': [_semester(semesterId, startDate)],
    'courses': [
      {
        'id': 'kch-001',
        if (rowsCarrySemester) 'semesterId': semesterId,
        'name': courseName,
        'teacher': '张老师',
        'credit': 4,
      },
    ],
    'sessions': [
      {
        'id': ?explicitSessionId,
        if (rowsCarrySemester) 'semesterId': semesterId,
        'courseId': 'kch-001',
        'weekday': 1,
        'startSlot': 1,
        'endSlot': 2,
        'weeks': '1-16',
        'location': location,
      },
    ],
  };
}

void main() {
  late Directory dir;
  late AppState state;
  setUp(() async {
    await appPlugins.detachStore();
    dir = await Directory.systemTemp.createTemp('semester_writeback_');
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

  test('同一 sourceId 两个学期各写一次：两个学期都读得到，当前学期不受影响', () async {
    await state.applyDeclarativeImport(
      sourceId: _sourceId,
      outputs: _payload(
        semesterId: _currentTerm,
        startDate: _currentStart,
        location: 'A101',
      ),
      dryRun: false,
    );
    expect(state.semester?.id, _currentTerm);
    final currentBefore = state.sessionsAtWeek(1, 1);
    expect(currentBefore, hasLength(1));
    expect(currentBefore.single.location, 'A101');

    await state.applyDeclarativeImport(
      sourceId: _sourceId,
      outputs: _payload(
        semesterId: _historyTerm,
        startDate: _historyStart,
        location: 'B202',
      ),
      dryRun: false,
    );

    final repo = state.repository!;
    expect(state.semester?.id, _currentTerm, reason: '写历史学期不得切换当前学期');
    expect(repo.sessionsOf(_currentTerm), hasLength(1));
    expect(repo.sessionsOf(_historyTerm), hasLength(1));
    expect(repo.sessionsOf(_currentTerm).single.location, 'A101');
    expect(repo.sessionsOf(_historyTerm).single.location, 'B202');
    expect(repo.coursesOf(_currentTerm), hasLength(1));
    expect(repo.coursesOf(_historyTerm), hasLength(1));
    expect(repo.sessionsOf(_historyTerm).single.semesterId, _historyTerm);

    final currentAfter = state.sessionsAtWeek(1, 1);
    expect(currentAfter, hasLength(1));
    expect(currentAfter.single.location, 'A101', reason: '当前学期课表不得被历史学期覆盖');
    expect(state.courseOf(currentAfter.single)?.name, '高等数学');
  });

  test('按学期读取的内部入口：显式学期取到该学期课表，当前学期视图不变', () async {
    for (final entry in [
      (_currentTerm, _currentStart, 'A101'),
      (_historyTerm, _historyStart, 'B202'),
    ]) {
      await state.applyDeclarativeImport(
        sourceId: _sourceId,
        outputs: _payload(
          semesterId: entry.$1,
          startDate: entry.$2,
          location: entry.$3,
        ),
        dryRun: false,
      );
    }
    expect(state.sessionsForSemester(_currentTerm), hasLength(1));
    expect(state.sessionsForSemester(_historyTerm), hasLength(1));
    expect(
      state.sessionsAtWeekForSemester(_historyTerm, 1, 1).single.location,
      'B202',
    );
    expect(
      state.sessionsAtWeekForSemester(_currentTerm, 1, 1).single.location,
      'A101',
    );
    expect(state.sessionsAtWeek(1, 1).single.location, 'A101');
  });

  test('写回负载缺省 semesterId 时按当前学期处理', () async {
    final outputs = _payload(
      semesterId: _currentTerm,
      startDate: _currentStart,
      rowsCarrySemester: false,
    );
    final mapped = DeclarativeImportMapper.fromOutputs(
      outputs,
      sourceId: _sourceId,
      defaultSemesterId: _currentTerm,
    );
    expect(mapped.sessions.single.semesterId, _currentTerm);
    expect(mapped.courses.single.semesterId, _currentTerm);
    expect(
      () => DeclarativeImportMapper.fromOutputs(outputs, sourceId: _sourceId),
      throwsA(
        isA<DeclarativeImportException>().having(
          (error) => error.code,
          'code',
          'IMPORT_INVALID',
        ),
      ),
      reason: '既没给学期也没有缺省值时仍然报错，不静默丢字段',
    );

    await state.applyDeclarativeImport(
      sourceId: _sourceId,
      outputs: outputs,
      dryRun: false,
    );
    final repo = state.repository!;
    expect(state.semester?.id, _currentTerm);
    expect(repo.sessionsOf(_currentTerm), hasLength(1));
    expect(repo.sessionsOf(_currentTerm).single.semesterId, _currentTerm);
    expect(state.sessionsAtWeek(1, 1), hasLength(1));
  });

  test('旧保险库没有学期标识的记录按当前学期读出，且不改写原记录', () {
    final doc = VaultDocument.fromJson({
      'schemaVersion': 2,
      'semesters': [
        {
          'id': _currentTerm,
          'name': '2026-2027 学年第一学期',
          'startDate': _currentStart,
          'totalWeeks': 20,
        },
      ],
      'courses': [
        {'id': 'legacy-c1', 'name': '旧版课程'},
      ],
      'sessions': [
        {
          'id': 'legacy-s1',
          'courseId': 'legacy-c1',
          'weekday': 3,
          'startSlot': 3,
          'endSlot': 4,
          'weeks': '1-16',
        },
      ],
      'settings': {'activeSemesterId': _currentTerm},
    });
    final repo = Repository(doc);
    expect(repo.activeSemester?.id, _currentTerm);
    expect(repo.sessionsOf(_currentTerm), hasLength(1));
    expect(repo.coursesOf(_currentTerm), hasLength(1));
    expect(repo.sessionsAt(_currentTerm, 1, 3), hasLength(1));
    expect(repo.sessionsAt(_currentTerm, 1, 1), isEmpty);
    // 读取期的兼容归一不改写底层记录：原 JSON 字段仍然缺 semesterId。
    expect(doc.sessions.single.semesterId, '');
    expect(doc.courses.single.semesterId, '');
    expect(doc.toJson()['sessions'], isNotEmpty);
  });

  test('重复写同一学期幂等：不新增重复记录，也不串到别的学期', () async {
    final outputs = _payload(semesterId: _currentTerm, startDate: _currentStart);
    await state.applyDeclarativeImport(
      sourceId: _sourceId,
      outputs: outputs,
      dryRun: false,
    );
    final repo = state.repository!;
    final sessionsBefore = repo.document.sessions.length;
    final coursesBefore = repo.document.courses.length;
    expect(sessionsBefore, 1);
    expect(coursesBefore, 1);

    final again = await state.applyDeclarativeImport(
      sourceId: _sourceId,
      outputs: outputs,
      dryRun: false,
    );
    expect(again.saved, isTrue);
    expect(repo.document.sessions, hasLength(sessionsBefore));
    expect(repo.document.courses, hasLength(coursesBefore));
    expect(repo.sessionsOf(_currentTerm), hasLength(1));
    expect(repo.sessionsOf(_historyTerm), isEmpty);
  });

  test('显式时段 id 跨学期同名时仍按学期各存一条', () async {
    for (final entry in [
      (_currentTerm, _currentStart, 'A101'),
      (_historyTerm, _historyStart, 'B202'),
    ]) {
      await state.applyDeclarativeImport(
        sourceId: _sourceId,
        outputs: _payload(
          semesterId: entry.$1,
          startDate: entry.$2,
          location: entry.$3,
          explicitSessionId: 'shared-session',
        ),
        dryRun: false,
      );
    }
    final repo = state.repository!;
    expect(repo.sessionsOf(_currentTerm).single.location, 'A101');
    expect(repo.sessionsOf(_historyTerm).single.location, 'B202');
    expect(repo.document.sessions, hasLength(2));
  });
}
