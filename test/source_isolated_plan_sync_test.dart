import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/fetch/adapter.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_import.dart';
import 'package:gridnova_campus/sync/document_checkpoint.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

class _ToggleSaveVault extends Vault {
  _ToggleSaveVault({
    required super.directory,
    required super.keyStore,
    required super.crypto,
  });

  bool failNext = false;

  @override
  Future<void> save() async {
    if (failNext) {
      failNext = false;
      throw const FileSystemException('synthetic vault save failure');
    }
    await super.save();
  }
}

const _semesterOutput = {
  'id': '2026-2027-1',
  'name': '2026-2027 学年第一学期',
  'startDate': '2026-08-31',
  'totalWeeks': 20,
};

Map<String, Object?> _seedOutputs() => {
  'semesters': [_semesterOutput],
  'courses': [
    {'id': 'seed-c1', 'semesterId': '2026-2027-1', 'name': '种子课程'},
  ],
  'sessions': [
    {
      'id': 'seed-s1',
      'courseId': 'seed-c1',
      'semesterId': '2026-2027-1',
      'weekday': 1,
      'startSlot': 1,
      'endSlot': 2,
      'weeks': '1-2',
    },
  ],
};

Map<String, Object?> _planOutput({
  required String tag,
  String? sourceId,
  String courseName = '方案课程',
  String profileName = '同学',
  String major = '计算机',
  bool includePlan = true,
  bool includeRequirements = true,
  Map<String, Object?>? profileOverride,
}) {
  final out = <String, Object?>{
    if (includePlan)
      'planCourses': [
        {
          'courseName': courseName,
          'courseCode': 'PLAN-$tag',
          'credit': 2.0,
          'planCredit': 2.0,
          'courseType': '必修',
          'category': '专业必修',
          'status': '4',
          'scoreText': '优秀',
          'inPlan': true,
        },
      ],
    if (includeRequirements)
      'planRequirements': [
        {
          'id': 'req-1',
          'name': '要求-$tag',
          'requiredCredit': 10,
          'earnedCredit': 6,
          'passed': false,
        },
      ],
    'profile':
        profileOverride ??
        {
          'studentNo': 'S-$tag',
          'name': profileName,
          'college': '学院-$tag',
          'major': major,
          'grade': '2026',
          'updatedAt': '2026-12-24T10:00:00.000',
          'sourceId': 'spoofed-$tag',
        },
  };
  if (sourceId != null) out['sourceId'] = sourceId;
  return out;
}

Future<
  ({DeclarativeWritebackResult preview, DeclarativeWritebackResult applied})
>
_previewAndApply(
  AppState state,
  String sourceId,
  Map<String, Object?> outputs,
) async {
  final preview = await state.applyDeclarativeImport(
    sourceId: sourceId,
    outputs: outputs,
    dryRun: true,
  );
  final applied = await state.applyDeclarativeImport(
    sourceId: sourceId,
    outputs: outputs,
    dryRun: false,
  );
  expect(preview.dryRun, isTrue);
  expect(preview.saved, isFalse);
  expect(applied.dryRun, isFalse);
  expect(applied.saved, isTrue);
  expect(preview.addedCourses, applied.addedCourses);
  expect(preview.addedSessions, applied.addedSessions);
  expect(preview.addedGrades, applied.addedGrades);
  expect(preview.addedExams, applied.addedExams);
  expect(preview.updated, applied.updated);
  expect(preview.addedPlanCourses, applied.addedPlanCourses);
  expect(preview.addedPlanRequirements, applied.addedPlanRequirements);
  expect(preview.profileUpdated, applied.profileUpdated);
  expect(preview.totalAdded, applied.totalAdded);
  expect(preview.hasChanges, applied.hasChanges);
  return (preview: preview, applied: applied);
}

void main() {
  setUp(() async {
    await appPlugins.detachStore();
  });

  tearDown(() async {
    await appPlugins.detachStore();
  });

  test('Repository.merge 按来源替换培养方案与要求，保留旧库无来源条目与其他来源', () {
    final doc = VaultDocument(
      planCourses: [const PlanCourse(courseName: '旧版手工方案')],
      planRequirements: [PlanRequirement(id: 'legacy-req', name: '旧版要求')],
    );
    final repo = Repository(doc);

    repo.merge(
      FetchBundle(
        planCourses: const [PlanCourse(courseName: 'A方案', sourceId: 'spoofed')],
        planRequirements: const [
          PlanRequirement(id: 'req-1', name: 'A要求', sourceId: 'spoofed'),
        ],
      ),
      sourceId: 'plugin.a',
    );
    expect(doc.planCourses.map((course) => course.courseName).toSet(), {
      '旧版手工方案',
      'A方案',
    });
    expect(doc.planCourses.last.sourceId, 'plugin.a');
    expect(
      doc.planRequirements.map((requirement) => requirement.name).toSet(),
      {'旧版要求', 'A要求'},
    );
    expect(doc.planRequirements.last.sourceId, 'plugin.a');

    repo.merge(
      FetchBundle(
        planCourses: const [
          PlanCourse(courseName: 'B方案', sourceId: 'plugin.b'),
        ],
        planRequirements: const [
          PlanRequirement(id: 'req-1', name: 'B要求', sourceId: 'plugin.b'),
        ],
      ),
      sourceId: 'plugin.b',
    );
    expect(doc.planCourses.map((course) => course.courseName).toSet(), {
      '旧版手工方案',
      'A方案',
      'B方案',
    });
    expect(doc.planRequirements.length, 3);

    repo.merge(
      FetchBundle(
        planCourses: const [
          PlanCourse(courseName: 'A新方案', sourceId: 'plugin.a'),
        ],
        planRequirements: const [
          PlanRequirement(id: 'req-1', name: 'A新要求', sourceId: 'plugin.a'),
        ],
      ),
      sourceId: 'plugin.a',
    );
    expect(doc.planCourses.map((course) => course.courseName).toSet(), {
      '旧版手工方案',
      'B方案',
      'A新方案',
    });
    expect(
      doc.planRequirements.map((requirement) => requirement.name).toSet(),
      {'旧版要求', 'B要求', 'A新要求'},
    );

    final beforeEmpty = jsonEncode(doc.toJson());
    repo.merge(FetchBundle(), sourceId: 'plugin.a');
    repo.merge(
      FetchBundle(profile: const StudentProfile()),
      sourceId: 'plugin.a',
    );
    expect(jsonEncode(doc.toJson()), beforeEmpty);

    repo.merge(
      FetchBundle(
        planCourses: const [PlanCourse(courseName: '旧版更新方案')],
        planRequirements: const [
          PlanRequirement(id: 'legacy-req', name: '旧版更新要求'),
        ],
      ),
    );
    expect(doc.planCourses.map((course) => course.courseName).toSet(), {
      '旧版更新方案',
      'B方案',
      'A新方案',
    });
    expect(
      doc.planRequirements.map((requirement) => requirement.name).toSet(),
      {'旧版更新要求', 'B要求', 'A新要求'},
    );
  });

  test('声明式映射写入宿主来源，跨插件同名 sourceId 隔离且忽略伪造归属', () {
    final outputsA = _planOutput(tag: 'A', sourceId: 'jwglxt');
    final outputsB = _planOutput(tag: 'B', sourceId: 'jwglxt');
    final sourceA = DeclarativeImportMapper.effectiveSourceId(
      pluginId: 'org.example.alpha',
      outputs: outputsA,
    );
    final sourceB = DeclarativeImportMapper.effectiveSourceId(
      pluginId: 'org.example.beta',
      outputs: outputsB,
    );
    expect(sourceA, 'org.example.alpha:jwglxt');
    expect(sourceB, 'org.example.beta:jwglxt');
    expect(sourceA, isNot(sourceB));

    final bundleA = DeclarativeImportMapper.fromOutputs(
      outputsA,
      sourceId: sourceA,
      fetchedAt: DateTime(2026, 12, 24, 10),
    );
    expect(bundleA.planCourses.single.sourceId, sourceA);
    expect(bundleA.planRequirements.single.sourceId, sourceA);
    expect(bundleA.profile!.sourceId, sourceA);

    final majorOnly = DeclarativeImportMapper.fromOutputs({
      'profile': {'major': '只有专业'},
    }, sourceId: sourceA);
    expect(majorOnly.profile?.major, '只有专业');
  });

  test('多插件同名来源交错同步：方案/要求/学籍按来源保留，预览与提交计数一致', () async {
    final dir = await Directory.systemTemp.createTemp('source_plan_sync_');
    late AppState state;
    addTearDown(() async {
      state.dispose();
      await appPlugins.detachStore();
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    state = AppState(
      vault: Vault(
        directory: dir,
        keyStore: InMemoryKeyStore(),
        crypto: CryptoService(),
      ),
    );
    await state.init();
    expect(await state.createVault(), isTrue);
    await state.applyDeclarativeImport(
      sourceId: 'org.example.seed',
      outputs: _seedOutputs(),
      dryRun: false,
    );

    const pluginA = 'org.example.alpha';
    const pluginB = 'org.example.beta';
    final outputsA = _planOutput(tag: 'A', sourceId: 'jwglxt');
    final outputsB = _planOutput(tag: 'B', sourceId: 'jwglxt');
    final sourceA = DeclarativeImportMapper.effectiveSourceId(
      pluginId: pluginA,
      outputs: outputsA,
    );
    final sourceB = DeclarativeImportMapper.effectiveSourceId(
      pluginId: pluginB,
      outputs: outputsB,
    );

    final firstA = await _previewAndApply(state, sourceA, outputsA);
    expect(firstA.preview.addedPlanCourses, 1);
    expect(firstA.preview.addedPlanRequirements, 1);
    expect(firstA.preview.profileUpdated, isTrue);
    expect(firstA.preview.totalAdded, 3);
    var doc = state.repository!.document;
    expect(doc.planCourses.single.sourceId, sourceA);
    expect(doc.planCourses.single.courseName, '方案课程');
    expect(doc.planRequirements.single.sourceId, sourceA);
    expect(doc.profile.name, '同学');
    expect(doc.profile.major, '计算机');
    expect(doc.profile.sourceId, sourceA);
    expect(doc.profilesBySource[sourceA]?.name, '同学');

    final firstB = await _previewAndApply(state, sourceB, outputsB);
    expect(firstB.preview.addedPlanCourses, 1);
    expect(firstB.preview.addedPlanRequirements, 1);
    expect(firstB.preview.profileUpdated, isTrue);
    expect(firstB.preview.totalAdded, 3);
    doc = state.repository!.document;
    expect(doc.planCourses.length, 2);
    expect(doc.planCourses.map((course) => course.sourceId).toSet(), {
      sourceA,
      sourceB,
    });
    expect(
      doc.planRequirements.map((requirement) => requirement.sourceId).toSet(),
      {sourceA, sourceB},
    );
    expect(doc.planRequirements.map((requirement) => requirement.id).toList(), [
      'req-1',
      'req-1',
    ]);
    // 顶级 profile 仍由第一个来源持有，第二来源写入自己的快照。
    expect(doc.profile.name, '同学');
    expect(doc.profile.major, '计算机');
    expect(doc.profile.sourceId, sourceA);
    expect(doc.profilesBySource[sourceB]?.name, '同学');
    expect(doc.profilesBySource[sourceB]?.college, '学院-B');
    expect(doc.profilesBySource[sourceB]?.sourceId, sourceB);

    // 第二来源局部更新只合并自己的旧快照，不读取第一来源的姓名/学院。
    final partialB = {
      'sourceId': 'jwglxt',
      'profile': {
        'studentNo': 'S-B',
        'major': '软件工程',
        'updatedAt': '2026-12-24T11:00:00.000',
      },
    };
    final partialResult = await _previewAndApply(state, sourceB, partialB);
    expect(partialResult.preview.profileUpdated, isTrue);
    expect(partialResult.preview.totalAdded, 1);
    doc = state.repository!.document;
    expect(doc.profile.name, '同学');
    expect(doc.profile.major, '计算机');
    expect(doc.profile.sourceId, sourceA);
    expect(doc.profilesBySource[sourceB]?.studentNo, 'S-B');
    expect(doc.profilesBySource[sourceB]?.name, '同学');
    expect(doc.profilesBySource[sourceB]?.college, '学院-B');
    expect(doc.profilesBySource[sourceB]?.major, '软件工程');

    // 完全相同的来源快照重复提交无变化。
    final repeated = await _previewAndApply(state, sourceB, partialB);
    expect(repeated.preview.profileUpdated, isFalse);
    expect(repeated.preview.totalAdded, 0);
    expect(repeated.preview.hasChanges, isFalse);

    // 空方案/空要求/空 profile 不覆盖已有快照。
    String scopedState(VaultDocument doc) => jsonEncode({
      'profile': doc.profile.toJson(),
      'profilesBySource': {
        for (final entry in doc.profilesBySource.entries)
          entry.key: entry.value.toJson(),
      },
      'planCourses': [for (final course in doc.planCourses) course.toJson()],
      'planRequirements': [
        for (final requirement in doc.planRequirements) requirement.toJson(),
      ],
    });
    final beforeEmpty = scopedState(state.repository!.document);
    final empty = await _previewAndApply(state, sourceB, {
      'sourceId': 'jwglxt',
      'semesters': [_semesterOutput],
      'planCourses': [],
      'planRequirements': [],
      'profile': {},
    });
    expect(empty.preview.addedPlanCourses, 0);
    expect(empty.preview.addedPlanRequirements, 0);
    expect(empty.preview.profileUpdated, isFalse);
    expect(empty.preview.hasChanges, isFalse);
    expect(scopedState(state.repository!.document), beforeEmpty);
  });

  test('旧库手工学籍与无来源方案不被插件覆盖，旧 JSON 与备份可往返', () async {
    final legacyJson = VaultDocument().toJson();
    legacyJson['profile'] = {
      'studentNo': 'LEGACY-001',
      'name': '旧版手工学生',
      'college': '旧版学院',
      'major': '旧版专业',
    };
    legacyJson['planCourses'] = [
      {
        'courseName': '旧版培养方案',
        'courseCode': 'OLD1',
        'credit': 2.0,
        'inPlan': true,
      },
    ];
    legacyJson['planRequirements'] = [
      {
        'id': 'legacy-req',
        'name': '旧版要求',
        'requiredCredit': 10,
        'earnedCredit': 6,
        'passed': false,
      },
    ];
    final restored = VaultDocument.fromJson(legacyJson);
    expect(restored.profilesBySource, isEmpty);
    expect(restored.planCourses.single.sourceId, isNull);
    expect(restored.planRequirements.single.sourceId, isNull);

    final repo = Repository(restored);
    repo.merge(
      FetchBundle(
        planCourses: const [
          PlanCourse(courseName: '插件方案', sourceId: 'org.example.a'),
        ],
        planRequirements: const [
          PlanRequirement(id: 'req-1', name: '插件要求', sourceId: 'org.example.a'),
        ],
        profile: const StudentProfile(
          studentNo: 'S-A',
          name: '插件学生',
          major: '新专业',
          sourceId: 'org.example.a',
        ),
      ),
      sourceId: 'org.example.a',
    );
    expect(restored.planCourses.map((course) => course.courseName).toSet(), {
      '旧版培养方案',
      '插件方案',
    });
    expect(
      restored.planRequirements.map((requirement) => requirement.name).toSet(),
      {'旧版要求', '插件要求'},
    );
    expect(restored.profile.name, '旧版手工学生');
    expect(restored.profile.major, '旧版专业');
    expect(restored.profile.sourceId, isNull);
    expect(restored.profilesBySource['org.example.a']?.name, '插件学生');

    final roundTrip = VaultDocument.fromJson(
      (jsonDecode(jsonEncode(restored.toJson())) as Map)
          .cast<String, dynamic>(),
    );
    expect(roundTrip.planCourses.first.sourceId, isNull);
    expect(roundTrip.planCourses.last.sourceId, 'org.example.a');
    expect(roundTrip.planRequirements.first.sourceId, isNull);
    expect(roundTrip.planRequirements.last.sourceId, 'org.example.a');
    expect(
      roundTrip.profilesBySource['org.example.a']?.sourceId,
      'org.example.a',
    );
    final backup = VaultDocument.parseBackup(jsonEncode(restored.toJson()));
    expect(backup.profilesBySource['org.example.a']?.major, '新专业');
    expect(backup.profile.name, '旧版手工学生');
    expect(backup.planCourses, hasLength(2));

    final backupWithoutMap = Map<String, dynamic>.from(legacyJson)
      ..remove('profilesBySource');
    expect(
      VaultDocument.parseBackup(jsonEncode(backupWithoutMap)).profilesBySource,
      isEmpty,
    );
    expect(
      () => VaultDocument.parseBackup(
        jsonEncode({...legacyJson, 'profilesBySource': []}),
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('保存失败时回滚主 profile、来源快照与方案列表', () async {
    final dir = await Directory.systemTemp.createTemp('source_plan_rollback_');
    final keyStore = InMemoryKeyStore();
    final crypto = CryptoService();
    final vault = _ToggleSaveVault(
      directory: dir,
      keyStore: keyStore,
      crypto: crypto,
    );
    final state = AppState(vault: vault);
    addTearDown(() async {
      state.dispose();
      await appPlugins.detachStore();
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    await state.init();
    expect(await state.createVault(), isTrue);
    await state.applyDeclarativeImport(
      sourceId: 'org.example.seed',
      outputs: _seedOutputs(),
      dryRun: false,
    );
    const sourceA = 'org.example.alpha:jwglxt';
    const sourceB = 'org.example.beta:jwglxt';
    await state.applyDeclarativeImport(
      sourceId: sourceA,
      outputs: _planOutput(tag: 'A', sourceId: 'jwglxt'),
      dryRun: false,
    );
    await state.applyDeclarativeImport(
      sourceId: sourceB,
      outputs: _planOutput(tag: 'B', sourceId: 'jwglxt'),
      dryRun: false,
    );
    final before = jsonEncode(state.repository!.document.toJson());

    vault.failNext = true;
    await expectLater(
      state.applyDeclarativeImport(
        sourceId: sourceB,
        outputs: _planOutput(
          tag: 'B',
          sourceId: 'jwglxt',
          courseName: '不应落盘方案',
          profileName: '不应落盘学生',
          major: '不应落盘专业',
        ),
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
    expect(jsonEncode(doc.toJson()), before);
    expect(doc.profile.sourceId, sourceA);
    expect(doc.profilesBySource[sourceB]?.major, '计算机');
    expect(
      doc.planCourses.any((course) => course.courseName == '不应落盘方案'),
      isFalse,
    );
    expect(
      doc.planCourses
          .where((course) => course.sourceId == sourceB)
          .single
          .courseName,
      '方案课程',
    );
  });

  test('删除数据源清理其 profilesBySource、方案快照与主学籍引用', () {
    final doc = VaultDocument(
      sources: [
        const SourceAccount(
          id: 'src1',
          kind: 'legacy',
          label: '源1',
          baseUrl: '',
        ),
        const SourceAccount(
          id: 'src2',
          kind: 'legacy',
          label: '源2',
          baseUrl: '',
        ),
      ],
      profile: const StudentProfile(
        sourceId: 'src1',
        name: '源1学生',
        major: '源1专业',
      ),
      profilesBySource: const {
        'src1': StudentProfile(sourceId: 'src1', name: '源1学生'),
        'src2': StudentProfile(sourceId: 'src2', name: '源2学生'),
      },
      planCourses: [
        const PlanCourse(courseName: '源1方案', sourceId: 'src1'),
        const PlanCourse(courseName: '源2方案', sourceId: 'src2'),
        const PlanCourse(courseName: '旧版方案'),
      ],
      planRequirements: [
        const PlanRequirement(id: 'r1', name: '源1要求', sourceId: 'src1'),
        const PlanRequirement(id: 'r2', name: '源2要求', sourceId: 'src2'),
      ],
    );
    final repo = Repository(doc);
    repo.removeSource('src1');
    expect(doc.sources.map((source) => source.id), ['src2']);
    expect(doc.profilesBySource.containsKey('src1'), isFalse);
    expect(doc.profilesBySource['src2']?.name, '源2学生');
    expect(doc.profile.isEmpty, isTrue);
    expect(doc.profile.sourceId, isNull);
    expect(doc.planCourses.map((course) => course.courseName).toSet(), {
      '源2方案',
      '旧版方案',
    });
    expect(
      doc.planRequirements.map((requirement) => requirement.name).toSet(),
      {'源2要求'},
    );
  });

  test('SyncDocumentCheckpoint 回滚恢复主 profile、来源快照与来源方案', () {
    final doc = VaultDocument(
      profile: const StudentProfile(
        sourceId: 'plugin.a',
        name: 'A学生',
        major: '甲专业',
      ),
      profilesBySource: const {
        'plugin.a': StudentProfile(
          sourceId: 'plugin.a',
          name: 'A学生',
          major: '甲专业',
        ),
        'plugin.b': StudentProfile(
          sourceId: 'plugin.b',
          name: 'B学生',
          major: '乙专业',
        ),
      },
      planCourses: [
        const PlanCourse(courseName: 'A方案', sourceId: 'plugin.a'),
        const PlanCourse(courseName: 'B方案', sourceId: 'plugin.b'),
      ],
      planRequirements: [
        const PlanRequirement(id: 'ra', name: 'A要求', sourceId: 'plugin.a'),
        const PlanRequirement(id: 'rb', name: 'B要求', sourceId: 'plugin.b'),
      ],
    );
    final profilesMap = doc.profilesBySource;
    final planCoursesList = doc.planCourses;
    final checkpoint = SyncDocumentCheckpoint.capture(doc);
    final repo = Repository(doc);
    repo.merge(
      FetchBundle(
        planCourses: const [
          PlanCourse(courseName: 'B新方案', sourceId: 'plugin.b'),
        ],
        planRequirements: const [
          PlanRequirement(id: 'rb', name: 'B新要求', sourceId: 'plugin.b'),
        ],
        profile: const StudentProfile(
          sourceId: 'plugin.b',
          name: 'B新学生',
          major: '丙专业',
        ),
      ),
      sourceId: 'plugin.b',
    );
    expect(doc.profilesBySource['plugin.b']?.name, 'B新学生');
    expect(
      doc.planCourses.any((course) => course.courseName == 'B新方案'),
      isTrue,
    );

    checkpoint.restore(doc);
    repo.invalidateIndex();
    expect(identical(doc.profilesBySource, profilesMap), isTrue);
    expect(identical(doc.planCourses, planCoursesList), isTrue);
    expect(doc.profile.name, 'A学生');
    expect(doc.profile.major, '甲专业');
    expect(doc.profilesBySource['plugin.b']?.name, 'B学生');
    expect(doc.planCourses.map((course) => course.courseName).toSet(), {
      'A方案',
      'B方案',
    });
    expect(
      doc.planRequirements.map((requirement) => requirement.name).toSet(),
      {'A要求', 'B要求'},
    );
  });

  test('明文备份、加密迁移与销毁/重建会清除旧 profilesBySource 残留', () async {
    final dirSource = await Directory.systemTemp.createTemp(
      'source_plan_transfer_src_',
    );
    final dirTarget = await Directory.systemTemp.createTemp(
      'source_plan_transfer_dst_',
    );
    addTearDown(() async {
      if (await dirSource.exists()) await dirSource.delete(recursive: true);
      if (await dirTarget.exists()) await dirTarget.delete(recursive: true);
    });
    final source = Vault(
      directory: dirSource,
      keyStore: InMemoryKeyStore(),
      crypto: CryptoService(),
    );
    await source.init();
    final sourceDoc = await source.create();
    sourceDoc.profile = const StudentProfile(
      sourceId: 'plugin.b',
      name: 'B学生',
      major: '乙专业',
    );
    sourceDoc.profilesBySource['plugin.b'] = sourceDoc.profile;
    sourceDoc.planCourses.add(
      const PlanCourse(courseName: 'B方案', sourceId: 'plugin.b'),
    );
    await source.save();
    final migrationBytes = await source.exportMigrationBytes(
      'migration-pass-123',
    );
    expect(migrationBytes, isNotNull);

    final target = Vault(
      directory: dirTarget,
      keyStore: InMemoryKeyStore(),
      crypto: CryptoService(),
    );
    await target.init();
    final targetDoc = await target.create();
    targetDoc.profile = const StudentProfile(sourceId: 'plugin.a', name: 'A学生');
    targetDoc.profilesBySource['plugin.a'] = targetDoc.profile;
    targetDoc.planCourses.add(
      const PlanCourse(courseName: 'A方案', sourceId: 'plugin.a'),
    );
    await target.save();

    final legacyBackup = VaultDocument().toJson();
    expect(await target.importPlaintextText(jsonEncode(legacyBackup)), isTrue);
    expect(target.document!.profilesBySource, isEmpty);
    expect(target.document!.planCourses, isEmpty);

    expect(
      await target.importMigrationBytes(migrationBytes!, 'migration-pass-123'),
      isTrue,
    );
    expect(target.document!.profilesBySource.keys, ['plugin.b']);
    expect(target.document!.profilesBySource['plugin.a'], isNull);
    expect(target.document!.profile.sourceId, 'plugin.b');
    expect(target.document!.planCourses.single.courseName, 'B方案');

    await target.destroy();
    expect(target.document, isNull);
    final recreated = await target.create();
    expect(recreated.profilesBySource, isEmpty);
    expect(recreated.planCourses, isEmpty);
  });

  test('备份恢复/切库保留来源快照，不把旧库的插件来源数据带入新库', () async {
    final dirA = await Directory.systemTemp.createTemp('source_plan_vault_a_');
    final dirB = await Directory.systemTemp.createTemp('source_plan_vault_b_');
    final keyStoreA = InMemoryKeyStore();
    late AppState stateA;
    late AppState stateB;
    addTearDown(() async {
      stateA.dispose();
      stateB.dispose();
      await appPlugins.detachStore();
      if (await dirA.exists()) await dirA.delete(recursive: true);
      if (await dirB.exists()) await dirB.delete(recursive: true);
    });
    stateA = AppState(
      vault: Vault(
        directory: dirA,
        keyStore: keyStoreA,
        crypto: CryptoService(),
      ),
    );
    await stateA.init();
    expect(await stateA.createVault(), isTrue);
    await stateA.applyDeclarativeImport(
      sourceId: 'org.example.seed',
      outputs: _seedOutputs(),
      dryRun: false,
    );
    const sourceA = 'org.example.alpha:jwglxt';
    await stateA.applyDeclarativeImport(
      sourceId: sourceA,
      outputs: _planOutput(
        tag: 'A',
        sourceId: 'jwglxt',
        courseName: 'A库方案',
        profileName: 'A库学生',
      ),
      dryRun: false,
    );
    final backupA = stateA.exportBackupText()!;

    stateB = AppState(
      vault: Vault(
        directory: dirB,
        keyStore: InMemoryKeyStore(),
        crypto: CryptoService(),
      ),
    );
    await stateB.init();
    expect(await stateB.createVault(), isTrue);
    await stateB.applyDeclarativeImport(
      sourceId: 'org.example.seed',
      outputs: _seedOutputs(),
      dryRun: false,
    );
    const sourceB = 'org.example.beta:jwglxt';
    await stateB.applyDeclarativeImport(
      sourceId: sourceB,
      outputs: _planOutput(
        tag: 'B',
        sourceId: 'jwglxt',
        courseName: 'B库方案',
        profileName: 'B库学生',
      ),
      dryRun: false,
    );
    expect(stateB.repository!.document.planCourses.single.courseName, 'B库方案');

    expect(await stateB.importBackupText(backupA), isTrue);
    final imported = stateB.repository!.document;
    expect(imported.planCourses.map((course) => course.courseName).toList(), [
      'A库方案',
    ]);
    expect(imported.planCourses.single.sourceId, sourceA);
    expect(imported.planRequirements.single.sourceId, sourceA);
    expect(imported.profilesBySource[sourceA]?.name, 'A库学生');
    expect(imported.profilesBySource[sourceB], isNull);
    expect(imported.profile.name, 'A库学生');

    // 独立库 A 落盘重新打开后，来源隔离与快照保留仍然成立。
    final reopenedVault = Vault(
      directory: dirA,
      keyStore: keyStoreA,
      crypto: CryptoService(),
    );
    final opened = await reopenedVault.open();
    expect(opened.ok, isTrue, reason: opened.failure?.name);
    expect(opened.document!.planCourses.single.courseName, 'A库方案');
    expect(opened.document!.planCourses.single.sourceId, sourceA);
    expect(opened.document!.profilesBySource[sourceA]?.name, 'A库学生');
    final parsed = VaultDocument.parseBackup(backupA);
    expect(parsed.planCourses.single.sourceId, sourceA);
    expect(parsed.profilesBySource[sourceA]?.name, 'A库学生');
    expect(parsed.profilesBySource[sourceB], isNull);
  });
}
