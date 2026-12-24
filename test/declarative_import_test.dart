import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_import.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

Map<String, Object?> _outputs({String suffix = ''}) => {
  'semesters': [
    {
      'id': '2026-2027-1',
      'name': '2026-2027 学年第一学期',
      'startDate': '2026-08-31',
      'totalWeeks': 20,
    },
  ],
  'courses': [
    {
      'id': 'demo-c1',
      'semesterId': '2026-2027-1',
      'name': '高等数学',
      'teacher': '张老师',
      'credit': 4,
      'courseType': '必修',
    },
    if (suffix.isNotEmpty)
      {
        'id': 'demo-c2',
        'semesterId': '2026-2027-1',
        'name': '大学物理$suffix',
        'credit': 3,
      },
  ],
  'sessions': [
    {
      'id': 'demo-s1',
      'courseId': 'demo-c1',
      'semesterId': '2026-2027-1',
      'weekday': 1,
      'startSlot': 1,
      'endSlot': 2,
      'weeks': '1-2,4',
      'location': 'A101',
    },
  ],
  'grades': [
    {
      'semesterId': '2026-2027-1',
      'courseName': '高等数学',
      'courseCode': 'MATH1',
      'credit': 4.0,
      'score': 92.0,
      'gradePoint': 4.2,
      'courseType': '必修',
    },
  ],
  'exams': [
    {
      'semesterId': '2026-2027-1',
      'courseName': '高等数学',
      'examDate': '2026-12-25',
      'startTime': '09:00',
      'endTime': '11:00',
      'location': 'A101',
      'seatNo': '12',
    },
  ],
};

Map<String, Object?> _sourceOutputs(String sourceKey, String suffix) => {
  'sourceId': sourceKey,
  'semesters': [
    {
      'id': '2026-2027-1',
      'name': '2026-2027 学年第一学期',
      'startDate': '2026-08-31',
      'totalWeeks': 20,
    },
  ],
  'courses': [
    {'id': '$sourceKey-c1', 'semesterId': '2026-2027-1', 'name': '课程-$suffix'},
  ],
  'sessions': [
    {
      'id': '$sourceKey-s1',
      'courseId': '$sourceKey-c1',
      'semesterId': '2026-2027-1',
      'weekday': 2,
      'startSlot': 3,
      'endSlot': 4,
      'weeks': '1-2',
    },
  ],
  'grades': [
    {'semesterId': '2026-2027-1', 'courseName': '成绩-$suffix', 'score': 88},
  ],
  'exams': [
    {
      'semesterId': '2026-2027-1',
      'courseName': '考试-$suffix',
      'examDate': '2026-12-28',
    },
  ],
};

void main() {
  late Directory dir;
  late AppState state;
  setUp(() async {
    await appPlugins.detachStore();
    dir = await Directory.systemTemp.createTemp('declarative_import_');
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

  test('中性声明式 outputs 映射为 FetchBundle，范围周次与数字类型正确', () {
    final bundle = DeclarativeImportMapper.fromOutputs(
      _outputs(),
      sourceId: 'plugin.swust.demo',
      fetchedAt: DateTime(2026, 12, 22),
    );
    expect(bundle.semesters.single.startDate, DateTime(2026, 8, 31));
    expect(bundle.courses.single.teacher, '张老师');
    expect(bundle.sessions.single.weeks, {1, 2, 4});
    expect(bundle.sessions.single.provenance?.sourceId, 'plugin.swust.demo');
    expect(bundle.grades.single.gradePoint, 4.2);
    expect(bundle.exams.single.examDate, DateTime(2026, 12, 25));
    expect(bundle.courses.single.id, startsWith('demo-c1'));
    expect(
      () => DeclarativeImportMapper.fromOutputs({
        'foo': [],
      }, sourceId: 'plugin.swust.demo'),
      throwsA(isA<DeclarativeImportException>()),
    );
    expect(
      () => DeclarativeImportMapper.fromOutputs({
        'sessions': [
          {'courseId': 'c'},
        ],
      }, sourceId: 'plugin.swust.demo'),
      throwsA(isA<DeclarativeImportException>()),
    );
  });

  test('tryRun 预览不修改状态，确认写回落盘且重复导入幂等', () async {
    final beforeSemesters = state.semester?.id;
    final preview = await state.applyDeclarativeImport(
      sourceId: 'plugin.swust.demo',
      outputs: _outputs(),
    );
    expect(preview.dryRun, isTrue);
    expect(preview.saved, isFalse);
    expect(preview.addedCourses, 1);
    expect(preview.addedSessions, 1);
    expect(preview.addedGrades, 1);
    expect(preview.addedExams, 1);
    expect(state.semester?.id, beforeSemesters);
    expect(
      state.repository!.document.courses.any((c) => c.id == 'demo-c1'),
      isFalse,
    );

    final applied = await state.applyDeclarativeImport(
      sourceId: 'plugin.swust.demo',
      outputs: _outputs(),
      dryRun: false,
    );
    expect(applied.saved, isTrue);
    expect(applied.totalAdded, 4);
    final doc = state.repository!.document;
    expect(doc.courses.any((c) => c.id == 'demo-c1'), isTrue);
    expect(doc.sessions.any((s) => s.id == 'demo-s1'), isTrue);
    expect(doc.grades.any((g) => g.courseName == '高等数学'), isTrue);
    expect(doc.exams.any((e) => e.courseName == '高等数学'), isTrue);
    final coursesBefore = doc.courses.length;
    final sessionsBefore = doc.sessions.length;
    final gradesBefore = doc.grades.length;
    final examsBefore = doc.exams.length;
    final again = await state.applyDeclarativeImport(
      sourceId: 'plugin.swust.demo',
      outputs: _outputs(),
      dryRun: false,
    );
    expect(again.saved, isTrue);
    // 按 sourceId 的时段/考试会先替换再写回，故新增计数可重复；文档规模不得增长。
    expect(doc.courses.length, coursesBefore);
    expect(doc.sessions.length, sessionsBefore);
    expect(doc.grades.length, gradesBefore);
    expect(doc.exams.length, examsBefore);
  });

  test('落盘失败时事务回滚到导入前状态并抛 IMPORT_SAVE_FAILED', () async {
    await state.applyDeclarativeImport(
      sourceId: 'plugin.swust.demo',
      outputs: _outputs(),
      dryRun: false,
    );
    final beforeCount = state.repository!.document.courses.length;
    final tmpDir = Directory(
      '${dir.path}${Platform.pathSeparator}${Vault.tmpName}',
    );
    if (await File(tmpDir.path).exists()) await File(tmpDir.path).delete();
    await tmpDir.create();
    await expectLater(
      state.applyDeclarativeImport(
        sourceId: 'plugin.swust.demo',
        outputs: _outputs(suffix: '2'),
        dryRun: false,
      ),
      throwsA(
        isA<DeclarativeImportException>().having(
          (e) => e.code,
          'code',
          'IMPORT_SAVE_FAILED',
        ),
      ),
    );
    final doc = state.repository!.document;
    expect(doc.courses.length, beforeCount);
    expect(doc.courses.any((c) => c.name.contains('大学物理2')), isFalse);
    await tmpDir.delete(recursive: true);
  });

  test('输出 sourceId 在插件命名空间内隔离且不与其他插件 ID 拼接碰撞', () async {
    const pluginId = 'org.example.campus-v2';
    final legacyId = DeclarativeImportMapper.effectiveSourceId(
      pluginId: pluginId,
      outputs: Map<String, Object?>.of(_sourceOutputs('aexp', 'legacy'))
        ..remove('sourceId'),
    );
    final aexpId = DeclarativeImportMapper.effectiveSourceId(
      pluginId: pluginId,
      outputs: _sourceOutputs('aexp', '实验'),
    );
    final matrixId = DeclarativeImportMapper.effectiveSourceId(
      pluginId: pluginId,
      outputs: _sourceOutputs('matrix', '旧'),
    );
    expect(legacyId, pluginId);
    expect(aexpId, '$pluginId:aexp');
    expect(matrixId, '$pluginId:matrix');
    expect(
      () => DeclarativeImportMapper.effectiveSourceId(
        pluginId: pluginId,
        outputs: {'sourceId': '../other'},
      ),
      throwsA(
        isA<DeclarativeImportException>().having(
          (error) => error.code,
          'code',
          'IMPORT_SOURCE_INVALID',
        ),
      ),
    );

    await state.applyDeclarativeImport(
      sourceId: aexpId,
      outputs: _sourceOutputs('aexp', '实验'),
      dryRun: false,
    );
    await state.applyDeclarativeImport(
      sourceId: matrixId,
      outputs: _sourceOutputs('matrix', '旧'),
      dryRun: false,
    );
    await state.applyDeclarativeImport(
      sourceId: aexpId,
      outputs: _sourceOutputs('aexp', '实验2'),
      dryRun: false,
    );
    final doc = state.repository!.document;
    expect(doc.courses.map((course) => course.id).toSet(), {
      'aexp-c1',
      'matrix-c1',
    });
    expect(doc.sessions.map((session) => session.id).toSet(), {
      'aexp-s1',
      'matrix-s1',
    });
    expect(
      doc.grades.where((grade) => grade.courseName.contains('实验')).length,
      1,
    );
    expect(
      doc.grades.where((grade) => grade.courseName.contains('旧')).length,
      1,
    );
    expect(
      doc.courses
          .firstWhere((course) => course.id == 'aexp-c1')
          .provenance
          ?.sourceId,
      aexpId,
    );
    expect(
      doc.courses
          .firstWhere((course) => course.id == 'matrix-c1')
          .provenance
          ?.sourceId,
      matrixId,
    );
  });
}
