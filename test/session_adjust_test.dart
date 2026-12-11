/// 调课逻辑（群反馈 #22）。
///
/// 钉的是「只调这一次」和「从这次起一直改」两种范围的落库结果——
/// 前者要拆成两条记录，后者直接改原记录。拆的时候最容易出错的是
/// weeks 为空的情况：空集表示「本学期每周都有」，直接 remove 会把
/// 整门课从课表上删掉。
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

  /// 造一门课 + 一条 session。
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
    );
    repo.document.sessions.add(s);
    repo.invalidateIndex();
    return s;
  }

  group('只调这一次', () {
    test('原记录摘掉该周，另建一条只含该周的记录', () async {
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
      expect(all.length, 2, reason: '应该拆成两条');

      final origin = all.firstWhere((x) => x.id == 's1');
      expect(origin.weeks, {5, 7}, reason: '原记录要去掉第 6 周');
      expect(origin.weekday, 3, reason: '原记录的星期不该变');

      final moved = all.firstWhere((x) => x.id != 's1');
      expect(moved.weeks, {6});
      expect(moved.weekday, 5, reason: '新时间：周五');
      expect(moved.startSlot, 5);
      expect(moved.endSlot, 6);
      expect(moved.location, '东2408');
    });

    test('weeks 为空（每周都有）时摘一周，不能把整门课删掉', () async {
      final s = seed(weeks: const {});
      final total = state.semester!.totalWeeks;

      await state.adjustSession(
        session: s,
        week: 6,
        onlyThisWeek: true,
        weekday: 5,
        startSlot: 5,
        endSlot: 6,
        location: null,
      );

      final all = state.repository!.document.sessions;
      final origin = all.firstWhere((x) => x.id == 's1');
      expect(origin.weeks.length, total - 1, reason: '展开成全集再减一周');
      expect(origin.weeks.contains(6), isFalse);
      expect(origin.weeks.contains(1), isTrue, reason: '其它周要保留');
    });

    test('只有这一周时等于挪位置，不拆', () async {
      final s = seed(weeks: {6});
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
      expect(all.length, 1, reason: '本来就只有一周，不需要拆');
      expect(all.first.weekday, 5);
      expect(all.first.location, '东2408');
    });
  });

  group('从这次起一直改', () {
    test('直接改原记录，不新增', () async {
      final s = seed(weeks: {5, 6, 7});
      await state.adjustSession(
        session: s,
        week: 6,
        onlyThisWeek: false,
        weekday: 5,
        startSlot: 5,
        endSlot: 6,
        location: '东2408',
      );

      final all = state.repository!.document.sessions;
      expect(all.length, 1, reason: '不该新增记录');
      expect(all.first.weekday, 5);
      expect(all.first.startSlot, 5);
      expect(all.first.weeks, {5, 6, 7}, reason: '周次不该变');
    });
  });
}
