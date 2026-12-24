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

Map<String, Object?> _planOutputs({
  String? sourceId,
  String courseName = '方案课程',
  String? major = '计算机',
  bool includeProfile = true,
  bool includeRequirements = true,
}) {
  final out = <String, Object?>{
    'planCourses': [
      {
        'courseName': courseName,
        'courseCode': 'PLAN1',
        'credit': 2.0,
        'planCredit': 2.0,
        'courseType': '必修',
        'category': '专业必修',
        'status': '4',
        'score': null,
        'scoreText': '优秀',
        'semesterName': '2025-2026-1',
        'suggestedSemester': '2025-2026-1',
        'inPlan': false,
      },
    ],
    if (includeRequirements)
      'planRequirements': [
        {
          'id': 'req-1',
          'name': '必修要求',
          'requiredCredit': 10,
          'earnedCredit': 6,
          'passed': false,
        },
      ],
    if (includeProfile && major != null)
      'profile': {
        'studentNo': 'S001',
        'name': '示例学生',
        'college': '示例学院',
        'major': major,
        'className': '示例1班',
        'grade': '2026',
        'education': '本科',
        'enrollmentDate': '2026-09-01',
        'updatedAt': '2026-12-24T10:00:00.000',
        'sourceId': 'spoofed-source',
      },
  };
  if (sourceId != null) out['sourceId'] = sourceId;
  return out;
}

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

  test('中性 outputs 映射培养方案、学分要求与学籍并忽略伪造 profile.sourceId', () {
    const ownerId = 'org.example.campus-v2';
    final outputs = _planOutputs(sourceId: 'aexp', major: '自动化');
    final effective = DeclarativeImportMapper.effectiveSourceId(
      pluginId: ownerId,
      outputs: outputs,
    );
    final bundle = DeclarativeImportMapper.fromOutputs(
      outputs,
      sourceId: effective,
      fetchedAt: DateTime(2026, 12, 24, 12),
    );
    final plan = bundle.planCourses.single;
    expect(plan.courseName, '方案课程');
    expect(plan.courseCode, 'PLAN1');
    expect(plan.credit, 2.0);
    expect(plan.planCredit, 2.0);
    expect(plan.courseType, '必修');
    expect(plan.category, '专业必修');
    expect(plan.status, '4');
    expect(plan.score, isNull);
    expect(plan.scoreText, '优秀');
    expect(plan.semesterName, '2025-2026-1');
    expect(plan.suggestedSemester, '2025-2026-1');
    expect(plan.inPlan, isFalse);
    final requirement = bundle.planRequirements.single;
    expect(requirement.id, 'req-1');
    expect(requirement.name, '必修要求');
    expect(requirement.requiredCredit, 10);
    expect(requirement.earnedCredit, 6);
    expect(requirement.passed, isFalse);
    final profile = bundle.profile!;
    expect(profile.studentNo, 'S001');
    expect(profile.name, '示例学生');
    expect(profile.college, '示例学院');
    expect(profile.major, '自动化');
    expect(profile.className, '示例1班');
    expect(profile.grade, '2026');
    expect(profile.education, '本科');
    expect(profile.enrollmentDate, DateTime(2026, 9, 1));
    expect(profile.updatedAt, DateTime(2026, 12, 24, 10));
    expect(profile.sourceId, effective);

    expect(
      () => DeclarativeImportMapper.fromOutputs({
        'planCourses': [
          {'courseCode': 'PLAN1'},
        ],
      }, sourceId: ownerId),
      throwsA(
        isA<DeclarativeImportException>().having(
          (error) => error.code,
          'code',
          'IMPORT_INVALID',
        ),
      ),
    );
    expect(
      () => DeclarativeImportMapper.fromOutputs({
        'profile': ['not-a-map'],
      }, sourceId: ownerId),
      throwsA(
        isA<DeclarativeImportException>().having(
          (error) => error.code,
          'code',
          'IMPORT_INVALID',
        ),
      ),
    );
    expect(
      () => DeclarativeImportMapper.fromOutputs({
        'profile': {'studentNo': 'S001', 'enrollmentDate': 'bad-date'},
      }, sourceId: ownerId),
      throwsA(
        isA<DeclarativeImportException>().having(
          (error) => error.code,
          'code',
          'IMPORT_INVALID',
        ),
      ),
    );
    expect(
      () => DeclarativeImportMapper.fromOutputs({
        'planRequirements': [
          {'id': 'req-1', 'passed': 'maybe'},
        ],
      }, sourceId: ownerId),
      throwsA(
        isA<DeclarativeImportException>().having(
          (error) => error.code,
          'code',
          'IMPORT_INVALID',
        ),
      ),
    );
  });

  test('培养方案与学籍写回保留旧数据和无关源，非空快照才替换方案', () async {
    const ownerId = 'org.example.campus-v2';
    await state.applyDeclarativeImport(
      sourceId: 'org.example.seed',
      outputs: _outputs(),
      dryRun: false,
    );
    final preview = await state.applyDeclarativeImport(
      sourceId: ownerId,
      outputs: _planOutputs(),
      dryRun: true,
    );
    expect(preview.dryRun, isTrue);
    expect(preview.addedPlanCourses, 1);
    expect(preview.addedPlanRequirements, 1);
    expect(preview.profileUpdated, isTrue);
    expect(preview.totalAdded, 3);
    expect(preview.hasChanges, isTrue);
    expect(state.repository!.document.planCourses, isEmpty);
    expect(state.repository!.document.profile.studentNo, isNull);

    final applied = await state.applyDeclarativeImport(
      sourceId: ownerId,
      outputs: _planOutputs(),
      dryRun: false,
    );
    expect(applied.addedPlanCourses, 1);
    expect(applied.addedPlanRequirements, 1);
    expect(applied.profileUpdated, isTrue);
    expect(applied.totalAdded, 3);
    var doc = state.repository!.document;
    expect(doc.planCourses.single.courseName, '方案课程');
    expect(doc.planRequirements.single.name, '必修要求');
    expect(doc.profile.studentNo, 'S001');
    expect(doc.profile.name, '示例学生');
    expect(doc.profile.major, '计算机');
    expect(doc.profile.sourceId, ownerId);

    final repeated = await state.applyDeclarativeImport(
      sourceId: ownerId,
      outputs: _planOutputs(),
      dryRun: false,
    );
    expect(repeated.addedPlanCourses, 0);
    expect(repeated.addedPlanRequirements, 0);
    expect(repeated.profileUpdated, isFalse);
    expect(repeated.totalAdded, 0);
    expect(repeated.hasChanges, isFalse);

    final aexpId = DeclarativeImportMapper.effectiveSourceId(
      pluginId: ownerId,
      outputs: _sourceOutputs('aexp', '实验'),
    );
    await state.applyDeclarativeImport(
      sourceId: aexpId,
      outputs: _sourceOutputs('aexp', '实验'),
      dryRun: false,
    );
    doc = state.repository!.document;
    expect(doc.courses.any((course) => course.id == 'aexp-c1'), isTrue);
    expect(doc.planCourses.single.courseName, '方案课程');
    expect(doc.planRequirements.single.id, 'req-1');
    expect(doc.profile.studentNo, 'S001');

    await state.applyDeclarativeImport(
      sourceId: ownerId,
      outputs: {
        'profile': {'studentNo': 'S001', 'major': '软件工程'},
      },
      dryRun: false,
    );
    doc = state.repository!.document;
    expect(doc.profile.studentNo, 'S001');
    expect(doc.profile.name, '示例学生');
    expect(doc.profile.college, '示例学院');
    expect(doc.profile.major, '软件工程');
    expect(doc.profile.enrollmentDate, DateTime(2026, 9, 1));
    expect(doc.profile.sourceId, ownerId);
    expect(doc.planCourses.single.courseName, '方案课程');

    await state.applyDeclarativeImport(
      sourceId: ownerId,
      outputs: _planOutputs(courseName: '更新后的方案课程', major: '软件工程'),
      dryRun: false,
    );
    doc = state.repository!.document;
    expect(doc.planCourses.single.courseName, '更新后的方案课程');
    expect(doc.planRequirements.single.id, 'req-1');
    expect(doc.courses.any((course) => course.id == 'aexp-c1'), isTrue);
  });

  test('培养方案或学籍校验失败不修改旧数据，保存失败时一并回滚', () async {
    const ownerId = 'org.example.campus-v2';
    await state.applyDeclarativeImport(
      sourceId: 'org.example.seed',
      outputs: _outputs(),
      dryRun: false,
    );
    await state.applyDeclarativeImport(
      sourceId: ownerId,
      outputs: _planOutputs(),
      dryRun: false,
    );
    final before = state.repository!.document;
    await expectLater(
      state.applyDeclarativeImport(
        sourceId: ownerId,
        outputs: {
          'planCourses': [
            {'courseCode': 'NO-NAME'},
          ],
        },
        dryRun: false,
      ),
      throwsA(
        isA<DeclarativeImportException>().having(
          (error) => error.code,
          'code',
          'IMPORT_INVALID',
        ),
      ),
    );
    expect(before.planCourses.single.courseName, '方案课程');
    expect(before.profile.major, '计算机');

    final tmpDir = Directory(
      '${dir.path}${Platform.pathSeparator}${Vault.tmpName}',
    );
    if (await File(tmpDir.path).exists()) await File(tmpDir.path).delete();
    await tmpDir.create();
    await expectLater(
      state.applyDeclarativeImport(
        sourceId: ownerId,
        outputs: {
          ..._planOutputs(courseName: '不应落盘', major: '不应落盘专业'),
          ..._outputs(suffix: '失败'),
        },
        dryRun: false,
      ),
      throwsA(
        isA<DeclarativeImportException>().having(
          (error) => error.code,
          'code',
          'IMPORT_SAVE_FAILED',
        ),
      ),
    );
    final doc = state.repository!.document;
    expect(doc.planCourses.single.courseName, '方案课程');
    expect(doc.profile.major, '计算机');
    expect(doc.profile.studentNo, 'S001');
    expect(doc.courses.any((course) => course.name.contains('失败')), isFalse);
    await tmpDir.delete(recursive: true);
  });
}
