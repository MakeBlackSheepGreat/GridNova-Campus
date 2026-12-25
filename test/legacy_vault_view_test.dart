import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/legacy_vault_view.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_data_snapshot.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

Map<String, dynamic> _legacyDocumentJson({
  Map<String, dynamic>? pdfPlan,
  List<Map<String, dynamic>>? sources,
  Map<String, dynamic>? campus,
  List<Map<String, dynamic>>? planCourses,
}) => {
  'schemaVersion': 2,
  'profile': const StudentProfile().toJson(),
  'pdfPlan': ?pdfPlan,
  'campus': campus ?? const CampusAccount().toJson(),
  'sources': sources ?? const <Map<String, dynamic>>[],
  'semesters': const <Map<String, dynamic>>[],
  'courses': const <Map<String, dynamic>>[],
  'sessions': const <Map<String, dynamic>>[],
  'adjustmentHistory': const <Map<String, dynamic>>[],
  'grades': const <Map<String, dynamic>>[],
  'exams': const <Map<String, dynamic>>[],
  'planCourses': planCourses ?? const <Map<String, dynamic>>[],
  'planRequirements': const <Map<String, dynamic>>[],
  'calendarEvents': const <Map<String, dynamic>>[],
  'settings': const AppSettings().toJson(),
};

/// 按旧版做法把明文文档加密写成保险库文件。
Future<({Vault vault, KeyStore keyStore, CryptoService crypto})> _seedVault(
  Directory directory,
  Map<String, dynamic> json,
) async {
  final keyStore = InMemoryKeyStore();
  final crypto = CryptoService();
  final raw = await keyStore.ensure();
  final sealed = await crypto.seal(
    utf8.encode(jsonEncode(json)),
    crypto.keyFromRaw(raw),
  );
  await File(
    '${directory.path}${Platform.pathSeparator}${Vault.fileName}',
  ).writeAsBytes(VaultFormat.encode(sealed), flush: true);
  return (
    vault: Vault(directory: directory, keyStore: keyStore, crypto: crypto),
    keyStore: keyStore,
    crypto: crypto,
  );
}

void main() {
  test('v5.1.1 合成备份的 pdfPlan 归一化为中性课程，不推断学年与修读状态', () {
    final text = File(
      'test/fixtures/v511_synthetic_backup.json',
    ).readAsStringSync();
    final document = VaultDocument.parseBackup(text);
    final view = LegacyVaultView.fromDocument(document);

    final plan = view.plan;
    expect(plan, isNotNull);
    expect(plan!.sourceKey, 'courses');
    expect(plan.major, '软件工程');
    expect(plan.version, '2024');
    expect(plan.totalCredits, 160.0);
    expect(plan.fetchedAt, isNotNull);
    expect(plan.courses, hasLength(11));
    expect(plan.unparsed, 0);
    expect(plan.duplicates, 0);
    expect(
      plan.courses.fold<double>(0, (sum, c) => sum + (c.credit ?? 0)),
      37.0,
    );
    expect(plan.gradeMatchedCount, 6);
    expect(plan.gradeMatchedCredit, 22.0);
    expect(plan.adopted, isTrue);

    final first = plan.courses.first;
    expect(first.code, 'CS101');
    expect(first.name, '高等数学（一）');
    expect(first.credit, 5.0);
    expect(first.semester, 1);
    expect(first.hours, 80);
    expect(first.isDegree, isTrue);

    // 不写入保险库：投影前后文档字段不变。
    expect(document.pdfPlan, isNotNull);
    expect(document.planCourses, hasLength(20));
    expect(view.notes, isEmpty);
    expect(view.campus, isNull);
  });

  test('allCourses 优先、别名与重复行、缺失课程名计数', () {
    final document = VaultDocument.fromJson(
      _legacyDocumentJson(
        pdfPlan: {
          'major': '示例专业',
          'allCourses': [
            {
              'courseCode': 'CS101',
              'courseName': ' 高等数学 ',
              'xf': '5',
              'semesterNumber': 1,
              'totalHours': '80',
              'degree': 'true',
            },
            {'courseCode': 'CS101', 'courseName': '高等数学', 'semesterNumber': 1},
            {'courseCode': 'CS999', 'courseName': '   '},
          ],
          'courses': [
            {'code': 'OLD', 'name': '不应被读取'},
          ],
        },
      ),
    );
    final view = LegacyVaultView.fromDocument(document);
    final plan = view.plan!;
    expect(plan.sourceKey, 'allCourses');
    expect(plan.courses, hasLength(1));
    expect(plan.duplicates, 1);
    expect(plan.unparsed, 1);
    expect(plan.courses.single.name, '高等数学');
    expect(plan.courses.single.credit, 5.0);
    expect(plan.courses.single.hours, 80);
    expect(plan.courses.single.isDegree, isTrue);
    expect(plan.adopted, isFalse);
    expect(view.notes, contains(LegacyVaultView.notePlanNotAdopted));
  });

  test('旧认证状态只输出脱敏手机号，Cookie 原文不进入快照', () {
    const cookieSecret = 'COOKIE-SECRET-DO-NOT-LEAK';
    final document = VaultDocument.fromJson(
      _legacyDocumentJson(
        campus: {
          'phone': '13800138000',
          'studentNo': '20240001',
          'displayName': '张三',
          'lastAuthAt': '2026-12-20T08:00:00.000',
          'cookies': [
            {'name': 'SESSION', 'value': cookieSecret},
          ],
          'smsAvailable': true,
          'rememberedServices': ['jwglxt', 'aexp'],
        },
        sources: [
          {
            'id': 'legacy-jw',
            'kind': 'jwglxt',
            'label': '新教务',
            'baseUrl': 'https://legacy.invalid',
            'enabled': true,
            'status': 'success',
            'lastSyncAt': '2026-12-01T08:00:00.000',
            'lastError': '旧错误',
          },
        ],
      ),
    );
    final view = LegacyVaultView.fromDocument(document);
    expect(view.campus, isNotNull);
    expect(view.campus!.phoneMasked, '138****8000');
    expect(view.campus!.cookieCount, 1);
    expect(view.campus!.hasStudentNo, isTrue);
    expect(view.campus!.hasDisplayName, isTrue);
    expect(view.campus!.rememberedServiceCount, 2);
    expect(view.notes, contains(LegacyVaultView.noteSessionNotRestorable));
    expect(view.sources, hasLength(1));
    expect(view.sources.single.kind, 'jwglxt');
    expect(view.sources.single.hasError, isTrue);
    expect(view.sources.single.lastSyncAt, isNotNull);

    final encoded = jsonEncode(view.toJson());
    expect(encoded, isNot(contains(cookieSecret)));
    expect(encoded, isNot(contains('13800138000')));
    expect(encoded, isNot(contains('20240001')));
    expect(encoded, isNot(contains('张三')));

    // 截图/日志常把快照整体打印，序列化结果同样不能出现明文 Cookie。
    expect(document.campus.cookies.single['value'], cookieSecret);
  });

  test('旧字段保存后重新打开逐字节保持，含未知嵌套键', () async {
    final directory = await Directory.systemTemp.createTemp(
      'gridnova_legacy_view_',
    );
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final pdfPlan = <String, dynamic>{
      'major': '软件工程',
      'college': '计算机科学与技术学院',
      'version': '2024',
      'totalCredits': 160.0,
      'fetchedAt': '2026-12-23T20:30:00.000',
      'parserVersion': 'v511-unknown-key',
      'rawPages': [
        {'page': 1, 'text': '旧解析中间结果'},
      ],
      'courses': [
        {
          'code': 'CS101',
          'name': '高等数学（一）',
          'credit': 5.0,
          'semester': 1,
          'hours': 80,
          'isDegree': true,
        },
      ],
    };
    final seeded = _legacyDocumentJson(
      pdfPlan: pdfPlan,
      sources: [
        {
          'id': 'legacy-jw',
          'kind': 'jwglxt',
          'label': '新教务',
          'baseUrl': 'https://legacy.invalid',
          'enabled': false,
          'status': 'never',
        },
      ],
      campus: {
        'phone': '13800138000',
        'cookies': [
          {'name': 'SESSION', 'value': 'keep-in-encrypted-vault'},
        ],
        'smsAvailable': false,
        'rememberedServices': ['jwglxt'],
      },
    );
    final seededVault = await _seedVault(directory, seeded);
    final opened = await seededVault.vault.open();
    expect(opened.ok, isTrue, reason: opened.failure?.name);
    final before = jsonEncode(
      LegacyVaultView.fromDocument(opened.document).toJson(),
    );
    await seededVault.vault.save();

    final reopened = Vault(
      directory: directory,
      keyStore: seededVault.keyStore,
      crypto: seededVault.crypto,
    );
    final result = await reopened.open();
    expect(result.ok, isTrue, reason: result.failure?.name);
    final restored = result.document!;
    expect(restored.pdfPlan, pdfPlan);
    expect(restored.sources.single.baseUrl, 'https://legacy.invalid');
    expect(restored.campus.cookies.single['value'], 'keep-in-encrypted-vault');
    expect(restored.campus.smsAvailable, isFalse);
    expect(jsonEncode(LegacyVaultView.fromDocument(restored).toJson()), before);
  });

  test('data.read 快照仅在存在旧字段时附带 legacy，空库不带额外键', () async {
    final empty = AppState();
    addTearDown(empty.dispose);
    expect(buildPluginDataSnapshot(empty).containsKey('legacy'), isFalse);

    final directory = await Directory.systemTemp.createTemp(
      'gridnova_legacy_snapshot_',
    );
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final seeded = await _seedVault(
      directory,
      _legacyDocumentJson(
        pdfPlan: {
          'major': '软件工程',
          'courses': [
            {'code': 'CS101', 'name': '高等数学（一）', 'credit': 5.0},
          ],
        },
      ),
    );
    final state = AppState(vault: seeded.vault);
    addTearDown(state.dispose);
    await state.init();
    final snapshot = buildPluginDataSnapshot(state);
    final legacy = snapshot['legacy'] as Map<String, Object?>?;
    expect(legacy, isNotNull);
    final plan = legacy!['plan'] as Map<String, Object?>;
    expect(plan['courseCount'], 1);
    expect(plan['major'], '软件工程');
    expect(legacy['notes'], contains(LegacyVaultView.notePlanNotAdopted));
  });
}
