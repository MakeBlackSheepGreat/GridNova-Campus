/// 调课逻辑（群反馈 #22）。
///
/// 两个不变量：
///
/// 1. **调课不碰原记录**。同步会按数据源整体重建 sessions，改原记录
///    一定会被抓取结果覆盖回去——用户调完课下次同步就白调了。
/// 2. **显示层负责遮盖**。调课记录带 adjustedFrom，sessionsAtWeek
///    每次现算，把原记录被顶掉的那一周过滤掉。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

void main() {
  late Directory tempDir;
  late AppState state;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('gridnova_adjust_');
    state = AppState(
      vault: Vault(
        directory: tempDir,
        keyStore: InMemoryKeyStore(),
        crypto: CryptoService(),
      ),
    );
    await state.init();
    expect(await state.createVault(), isTrue);
  });

  tearDown(() async {
    state.dispose();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  CourseSession seed({Set<int> weeks = const {}}) {
    final repo = state.repository!;
    final sem = state.semester!;
    repo.document.courses.add(
      Course(id: 'c1', semesterId: sem.id, name: '高等数学'),
    );
    final s = CourseSession(
      id: 's1',
      courseId: 'c1',
      semesterId: sem.id,
      weekday: 3,
      startSlot: 3,
      endSlot: 4,
      weeks: weeks,
      location: '东3312',
      // 模拟教务抓来的记录，带真实 sourceId。
      provenance: Provenance(
        sourceId: 'jwglxt',
        fetchedAt: DateTime(2026, 9, 1),
      ),
    );
    repo.document.sessions.add(s);
    repo.invalidateIndex();
    return s;
  }

  group('只调这一次', () {
    test('新增一条本地记录，原记录一动不动', () async {
      final s = seed(weeks: {5, 6, 7});
      await state.adjustSession(
        session: s,
        week: 6,
        onlyThisWeek: true,
        weekday: 5,
        startSlot: 5,
        endSlot: 6,
        location: '东2408',
      );

      final all = state.repository!.document.sessions;
      expect(all.length, 2, reason: '原记录 + 调课记录');

      final origin = all.firstWhere((x) => x.id == 's1');
      expect(origin.weeks, {5, 6, 7}, reason: '原记录不能被改');
      expect(origin.weekday, 3);

      final adj = all.firstWhere((x) => x.id != 's1');
      expect(adj.adjustedFrom, isNotNull);
      expect(adj.weeks, {6});
      expect(adj.weekday, 5);
      expect(adj.startSlot, 5);
      expect(adj.location, '东2408');
    });

    test('调课记录用的是本地来源，不会被同步按 sourceId 清掉', () async {
      final s = seed(weeks: {5, 6, 7});
      await state.adjustSession(
        session: s,
        week: 6,
        onlyThisWeek: true,
        weekday: 5,
        startSlot: 5,
        endSlot: 6,
        location: null,
      );

      final adj = state.repository!.document.sessions.firstWhere(
        (x) => x.adjustedFrom != null,
      );
      expect(
        adj.provenance?.sourceId,
        AppState.localAdjustSource,
        reason: '必须和教务数据源的 id 不同，否则同步 removeWhere 会删掉它',
      );
    });

    test('同一周重复调课只留最后一条', () async {
      final s = seed(weeks: {5, 6, 7});
      for (final day in [5, 6, 7]) {
        await state.adjustSession(
          session: s,
          week: 6,
          onlyThisWeek: true,
          weekday: day,
          startSlot: 5,
          endSlot: 6,
          location: null,
        );
      }
      final adj = state.repository!.document.sessions
          .where((x) => x.adjustedFrom != null)
          .toList();
      expect(adj.length, 1, reason: '不该叠三条');
      expect(adj.first.weekday, 7, reason: '留最后一次');
    });
  });

  test('可每周新增调课记录直到指定周，之后仍保留原排课', () async {
    final session = seed(weeks: {2, 4, 6});
    state.setManualWeek(2);
    await state.adjustSession(
      session: session,
      week: 2,
      onlyThisWeek: false,
      repeatThroughWeek: 5,
      weekday: 5,
      startSlot: 5,
      endSlot: 6,
    );

    final adjustment = state.repository!.document.sessions.singleWhere(
      (item) => item.adjustedFrom != null,
    );
    expect(adjustment.weeks, {2, 3, 4, 5});
    expect(adjustment.adjustedFrom, contains('#2-5'));
    expect(
      state.repository!
          .sessionsAt(state.semester!.id, 3, 5)
          .where((item) => item.adjustedFrom != null)
          .single
          .weekday,
      5,
    );
    expect(
      state.repository!
          .sessionsAt(state.semester!.id, 6, 5)
          .where((item) => item.adjustedFrom != null),
      isEmpty,
    );
  });

  test('重复修改调课后可查看并恢复上一版', () async {
    seed(weeks: {6});
    state.setManualWeek(6);
    final session = state.repository!.document.sessions.single;
    await state.adjustSession(
      session: session,
      week: 6,
      onlyThisWeek: true,
      weekday: 5,
      startSlot: 5,
      endSlot: 6,
    );
    final previous = state.repository!.document.sessions.singleWhere(
      (item) => item.adjustedFrom != null,
    );
    await state.adjustSession(
      session: previous,
      week: 6,
      onlyThisWeek: true,
      weekday: 4,
      startSlot: 7,
      endSlot: 8,
    );

    final current = state.repository!.document.sessions.singleWhere(
      (item) => item.adjustedFrom != null,
    );
    final history = state.adjustmentHistoryFor(current);
    expect(history, hasLength(1));
    final restoredDocument = VaultDocument.fromJson(
      state.repository!.document.toJson(),
    );
    expect(restoredDocument.adjustmentHistory.single.id, history.single.id);
    final restored = await state.restoreAdjustmentHistory(history.single.id);

    expect(restored, isTrue);
    expect(
      state.repository!
          .sessionsAt(state.semester!.id, 6, 5)
          .where((item) => item.adjustedFrom != null)
          .single
          .startSlot,
      5,
    );
    expect(state.repository!.document.adjustmentHistory, isEmpty);
  });

  group('显示层遮盖', () {
    test('调课那一周只显示调课记录，原记录被顶掉', () async {
      final s = seed(weeks: {5, 6, 7});
      await state.adjustSession(
        session: s,
        week: 6,
        onlyThisWeek: true,
        weekday: 3,
        startSlot: 5,
        endSlot: 6,
        location: null,
      );

      // 第 6 周周三：原记录（3-4 节）应被隐藏，只剩调课记录（5-6 节）。
      final wk6 = state.sessionsAtWeek(6, 3);
      expect(wk6.length, 1);
      expect(wk6.first.adjustedFrom, isNotNull);
      expect(wk6.first.startSlot, 5);
    });

    test('没被调走的周仍显示原记录', () async {
      final s = seed(weeks: {5, 6, 7});
      await state.adjustSession(
        session: s,
        week: 6,
        onlyThisWeek: true,
        weekday: 3,
        startSlot: 5,
        endSlot: 6,
        location: null,
      );

      final wk5 = state.sessionsAtWeek(5, 3);
      expect(wk5.length, 1);
      expect(wk5.first.adjustedFrom, isNull, reason: '第 5 周不该被影响');
      expect(wk5.first.startSlot, 3);
    });
  });

  group('从这次起一直改', () {
    test('该周及之后都按新时间', () async {
      final s = seed(weeks: {5, 6, 7, 8});
      await state.adjustSession(
        session: s,
        week: 6,
        onlyThisWeek: false,
        weekday: 5,
        startSlot: 5,
        endSlot: 6,
        location: null,
      );

      // 调课记录落在周五，原记录在周三。
      // 第 6/7/8 周：周三的原课应被顶掉，周五出现调课记录。
      for (final w in [6, 7, 8]) {
        expect(state.sessionsAtWeek(w, 3), isEmpty, reason: '第 $w 周周三的原课应被顶掉');
        final fri = state.sessionsAtWeek(w, 5);
        expect(fri.length, 1, reason: '第 $w 周周五应有调课记录');
        expect(fri.first.adjustedFrom, isNotNull);
      }
      // 第 5 周还没到调整起点，仍是原记录。
      final wk5 = state.sessionsAtWeek(5, 3);
      expect(wk5.length, 1);
      expect(wk5.first.adjustedFrom, isNull);
    });
  });

  group('撤销', () {
    test('撤销后恢复原样', () async {
      final s = seed(weeks: {5, 6, 7});
      await state.adjustSession(
        session: s,
        week: 6,
        onlyThisWeek: true,
        weekday: 5,
        startSlot: 5,
        endSlot: 6,
        location: null,
      );
      final adj = state.repository!.document.sessions.firstWhere(
        (x) => x.adjustedFrom != null,
      );
      await state.removeAdjustment(adj);

      final wk6 = state.sessionsAtWeek(6, 3);
      expect(wk6.length, 1);
      expect(wk6.first.adjustedFrom, isNull, reason: '回到原记录');
      expect(wk6.first.startSlot, 3);
    });
  });
}
