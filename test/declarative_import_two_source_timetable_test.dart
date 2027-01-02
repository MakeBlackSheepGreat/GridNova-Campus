import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_import.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

/// 两个数据源各同步一次后，同名课程在课表里只能有一条。
///
/// 真机上的对应现象（2027-01-02 修复的 8fe7985）：新教务按课程号派生 id、
/// 实验教务自带 `学期|课程名` 的 id，同一门课会被写成两条、时段各挂各的，
/// 课表里看起来重复。这个测试把「两次 applyDeclarativeImport 之后只剩一条」
/// 钉在宿主侧，B3 的设备复核只剩「真实网络数据」这一个变量。
Map<String, Object?> _jwglxtOutputs() => {
  'semesters': [
    {
      'id': '2026-2027-1',
      'name': '2026-2027 学年第一学期',
      'startDate': '2026-08-31',
      'totalWeeks': 20,
    },
  ],
  // 新教务：不给 id，由宿主按「学期 + 课程名」派生
  'courses': [
    {
      'semesterId': '2026-2027-1',
      'name': '模拟电子技术',
      'code': 'ME101',
      'credit': 3,
      'courseType': '必修',
    },
  ],
  'sessions': [
    {
      'semesterId': '2026-2027-1',
      'courseName': '模拟电子技术',
      'weekday': 3,
      'startSlot': 1,
      'endSlot': 2,
      'weeks': '1-16',
      'location': '东2附101',
    },
  ],
};

/// 实验教务（0.5.11 之后）：课程不再自带 id，只有时段还引用旧的 `学期|课程名`
Map<String, Object?> _aexpOutputs() => {
  'courses': [
    {
      'semesterId': '2026-2027-1',
      'name': '模拟电子技术',
      'credit': 3,
    },
  ],
  'sessions': [
    {
      'courseId': '2026-2027-1|模拟电子技术',
      'courseName': '模拟电子技术',
      'semesterId': '2026-2027-1',
      'weekday': 5,
      'startSlot': 5,
      'endSlot': 6,
      'weeks': '1-16',
      'location': '东9 3-48',
    },
  ],
};

void main() {
  late Directory dir;
  late AppState state;
  setUp(() async {
    await appPlugins.detachStore();
    dir = await Directory.systemTemp.createTemp('two_source_timetable_');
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

  test('两个源各同步一次，同名课程只留一条且时段都挂到它', () async {
    await state.applyDeclarativeImport(
      sourceId: 'plugin.swust.jwglxt',
      outputs: _jwglxtOutputs(),
      dryRun: false,
    );
    final afterFirst = state.repository!.document;
    final firstMatches = afterFirst.courses
        .where((c) => c.name == '模拟电子技术')
        .toList();
    expect(firstMatches, hasLength(1));
    final canonicalId = firstMatches.single.id;

    final second = await state.applyDeclarativeImport(
      sourceId: 'plugin.swust.aexp',
      outputs: _aexpOutputs(),
      dryRun: false,
    );
    final doc = state.repository!.document;
    final matches = doc.courses.where((c) => c.name == '模拟电子技术').toList();
    expect(
      matches,
      hasLength(1),
      reason: '同名课程被写成 ${matches.length} 条，课表会显示重复：${matches.map((c) => c.id).toList()}',
    );
    expect(matches.single.id, canonicalId, reason: '第二次导入不得换掉课程 id');

    final sessions = doc.sessions
        .where((s) => s.courseId == canonicalId)
        .toList();
    expect(
      sessions,
      hasLength(2),
      reason: '两个源的时段都应挂到同一条课程上，实际 ${sessions.length} 条',
    );
    // 时段引用的旧 courseId 不在本次课程列表里，宿主按同名课程对齐并在摘要里写一条提示。
    final mapped = DeclarativeImportMapper.fromOutputs(
      _aexpOutputs(),
      sourceId: 'plugin.swust.aexp',
    );
    expect(
      mapped.warnings.any((w) => w.contains('对齐')),
      isTrue,
      reason: '时段对齐要在同步摘要里可见，实际 warnings=${mapped.warnings}',
    );
    expect(second.saved, isTrue);
  });
}
