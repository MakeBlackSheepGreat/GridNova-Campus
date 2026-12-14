import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/fetch/adapter.dart';
import 'package:gridnova_campus/fetch/registry.dart';
import 'package:gridnova_campus/sync/sync_engine.dart';
import 'package:gridnova_campus/ui/sources_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

const _ok = SourceSyncResult(sourceId: 'jwglxt', sourceLabel: '教务', ok: true);
const _failed = SourceSyncResult(
  sourceId: 'aexp',
  sourceLabel: '实验',
  ok: false,
  needsLogin: true,
);

class _Engine extends SyncEngine {
  _Engine(Vault vault) : super(vault: vault);
  final calls = <SyncScope>[];
  SyncOutcome? result = SyncOutcome([_ok]);
  Completer<void>? pending;
  bool silent = false;
  @override
  Future<SyncOutcome> syncAll({
    Semester? semester,
    CaptchaPrompt? onCaptcha,
    void Function(SyncProgress)? onProgress,
    SyncScope scope = SyncScope.full,
  }) async {
    calls.add(scope);
    silent = onProgress == null && onCaptcha == null;
    await pending?.future;
    if (result == null) throw const SocketException('offline');
    return result!;
  }
}

class _State extends AppState {
  _State(Vault vault) : engine = _Engine(vault), super(vault: vault);
  final _Engine engine;
  @override
  bool isAuthenticated = true;
  @override
  SyncEngine createSyncEngine(Vault vault) => engine;
  @override
  Future<int> rescheduleReminders() async => 0;
}

class _PausedImportVault extends Vault {
  _PausedImportVault({required super.directory, super.keyStore});
  final releaseImport = Completer<void>();

  @override
  Future<bool> importPlaintextText(String text) async {
    await releaseImport.future;
    return super.importPlaintextText(text);
  }
}

class _FailingSaveVault extends Vault {
  _FailingSaveVault({required super.directory, super.keyStore});
  bool failNextSave = false;

  @override
  Future<void> save() async {
    if (failNextSave) {
      failNextSave = false;
      throw StateError('模拟保存失败');
    }
    await super.save();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _State state;
  late InMemoryKeyStore store;
  _State create() => _State(Vault(directory: dir, keyStore: store));
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('gridnova-policy-');
    store = InMemoryKeyStore();
    state = create();
    await state.init();
    expect(await state.createVault(), isTrue);
  });
  tearDown(() async {
    state.dispose();
    await dir.delete(recursive: true);
  });
  test('空库预置来源和本地课不阻止首次全量，同周再次打开不重复', () async {
    expect(state.recommendedFull, isTrue);
    state.repository!.addCustomCourse(
      semesterId: state.repository!.document.semesters.first.id,
      name: '本地',
      weekday: 1,
      startSlot: 1,
      endSlot: 2,
    );
    await state.syncAfterLogin();
    await state.syncOnOpen(DateTime.now());
    expect(state.engine.calls, [SyncScope.full]);
    expect(state.lastSuccessfulSyncAt, isNotNull);
  });
  test('已有成绩时登录只更新本学期，单项刷新和部分成功不覆盖时间', () async {
    state.repository!.document.grades.add(
      const GradeRecord(
        id: '1',
        semesterId: 'fall',
        courseName: '课程',
        credit: 2,
        score: 80,
      ),
    );
    await state.syncAfterLogin();
    expect(state.engine.calls, [SyncScope.weekly]);
    final success = state.lastSuccessfulSyncAt;
    await state.sync(scope: SyncScope.grades);
    await state.sync(scope: SyncScope.exams);
    state.engine.result = SyncOutcome([_ok, _failed]);
    await state.sync(scope: SyncScope.full);
    expect(state.lastSuccessfulSyncAt, success);
    state.dispose();
    state = create();
    await state.init();
    expect(state.lastSuccessfulSyncAt, success);
  });
  test('无登录不占用周标记，周日失败静默，周一可再试，重启同周不重试', () async {
    final sunday = DateTime(2027, 1, 3, 23, 59);
    expect(AppState.weekMarker(sunday), '2026-12-28');
    state.isAuthenticated = false;
    await state.syncOnOpen(sunday);
    expect(state.repository!.document.settings.lastAutoSyncWeek, isNull);
    state.isAuthenticated = true;
    state.engine.result = null;
    final prior = state.statusMessage;
    await Future.wait([state.syncOnOpen(sunday), state.syncOnOpen(sunday)]);
    expect(state.engine.calls, [SyncScope.weekly]);
    expect(state.engine.silent, isTrue);
    expect(state.lastSuccessfulSyncAt, isNull);
    expect(state.statusMessage, prior);
    expect(state.lastSync, isNull);
    expect(state.syncing, isFalse);
    state.dispose();
    state = create();
    await state.init();
    await state.syncOnOpen(sunday);
    expect(state.engine.calls, isEmpty);
    await state.syncOnOpen(DateTime(2027, 1, 4));
    await state.syncOnOpen(DateTime(2027, 1, 10));
    expect(state.engine.calls, [SyncScope.weekly]);
    expect(state.lastSuccessfulSyncAt, isNotNull);
  });
  test('后台同步不显示进度，失效时保留上次成功结果且不触发登录提示', () async {
    await state.sync(scope: SyncScope.full);
    final prior = state.lastSync;
    final success = state.lastSuccessfulSyncAt;
    final message = state.statusMessage;
    state.engine.result = SyncOutcome([_failed]);
    state.engine.pending = Completer<void>();
    final running = state.syncOnOpen(DateTime(2026, 12, 14));
    expect(state.syncing, isTrue);
    expect(state.syncProgress, isNull);
    expect(await state.sync(scope: SyncScope.full), isNull);
    state.engine.pending!.complete();
    await running;
    expect(state.statusMessage, message);
    expect(state.lastSync, same(prior));
    expect(state.lastSuccessfulSyncAt, success);
  });
  test('旧库仅首次读取时推断成功时间，显式空值不再推断', () {
    final date = DateTime(2026, 12, 13, 18, 20);
    final doc = VaultDocument(
      sources: [
        defaultAccountFor(
          SourceKind.jwglxt,
        ).copyWith(status: SyncStatus.success, lastSyncAt: date),
      ],
    );
    expect(doc.clone().lastSuccessfulSyncAt, isNull);
    final raw = doc.toJson()..remove('lastSuccessfulSyncAt');
    expect(VaultDocument.fromJson(raw).lastSuccessfulSyncAt, date);
  });
  test('打开次数跨冷启动持久化，不进入备份', () async {
    expect(state.openCount, 1);
    state.dispose();
    state = create();
    await state.init();
    expect(state.openCount, 2);
    expect(state.repository!.document.toJson(), isNot(contains('openCount')));
  });
  test('同步进行中拒绝导入备份，原文档保持不变', () async {
    final imported = VaultDocument()
      ..courses.add(Course(id: 'imported', semesterId: 's', name: '导入课程'));
    final before = state.repository!.document;
    state.engine.pending = Completer<void>();
    final running = state.sync(scope: SyncScope.full);
    expect(state.syncing, isTrue);
    expect(
      await state.importBackupText(jsonEncode(imported.toJson())),
      isFalse,
    );
    expect(state.vault!.document, same(before));
    state.engine.pending!.complete();
    await running;
    expect(state.vault!.document, same(before));
  });

  test('导入备份未完成时手动同步和自动同步都不会启动', () async {
    state.dispose();
    final paused = _PausedImportVault(directory: dir, keyStore: store);
    state = _State(paused);
    await state.init();
    final imported = VaultDocument()
      ..courses.add(Course(id: 'imported', semesterId: 's', name: '导入课程'));
    final importing = state.importBackupText(jsonEncode(imported.toJson()));
    expect(state.busy, isTrue);
    expect(await state.sync(scope: SyncScope.full), isNull);
    expect(await state.sync(scope: SyncScope.full, silent: true), isNull);
    await state.syncOnOpen(DateTime(2026, 12, 14));
    expect(state.engine.calls, isEmpty);
    paused.releaseImport.complete();
    expect(await importing, isTrue);
    expect(state.engine.calls, isEmpty);
    expect(state.repository!.document.courses.single.id, 'imported');
  });

  test('静默同步中途写入失败会回滚，不覆盖上次成功结果和提示', () async {
    final localDir = await Directory.systemTemp.createTemp('gridnova-silent-');
    addTearDown(() async {
      if (await localDir.exists()) await localDir.delete(recursive: true);
    });
    final failing = _FailingSaveVault(
      directory: localDir,
      keyStore: InMemoryKeyStore(),
    );
    final local = _State(failing);
    addTearDown(local.dispose);
    await local.init();
    expect(await local.createVault(), isTrue);
    await local.sync(scope: SyncScope.full);
    final prior = local.lastSync;
    final priorAt = local.lastSuccessfulSyncAt;
    final priorStatus = local.statusMessage;
    expect(prior, isNotNull);
    expect(priorAt, isNotNull);

    local.engine.result = SyncOutcome([_ok]);
    failing.failNextSave = true;
    expect(await local.sync(scope: SyncScope.full, silent: true), isNull);
    expect(local.lastSync, same(prior));
    expect(local.lastSuccessfulSyncAt, priorAt);
    expect(local.statusMessage, priorStatus);
    expect(local.syncing, isFalse);

    local.engine.result = SyncOutcome([_ok]);
    failing.failNextSave = true;
    expect(await local.sync(scope: SyncScope.full), isNull);
    expect(local.lastSync, same(prior));
    expect(local.lastSuccessfulSyncAt, priorAt);
  });

  testWidgets('手动同步确认认证失效时不再展示已登录', (tester) async {
    state.repository!.document.campus = const CampusAccount(
      cookies: [
        {'name': 'test'},
      ],
    );
    state.engine.result = SyncOutcome([_failed]);
    await tester.runAsync(() => state.sync(scope: SyncScope.full));
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: SourcesPage()),
      ),
    );
    expect(find.text('需重新验证'), findsOneWidget);
    expect(find.text('已登录'), findsNothing);
  });

  testWidgets('同步页展示本地成功时间，失败状态不遮挡', (tester) async {
    state.repository!.document.lastSuccessfulSyncAt = DateTime(
      2026,
      12,
      13,
      18,
      2,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: SourcesPage()),
      ),
    );
    expect(find.textContaining('2026-12-13 18:02'), findsOneWidget);
  });
}
