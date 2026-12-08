/// AI 指令从解析到落库的端到端测试。
///
/// 真机上 `adb shell input text` 打不进中文，所以 UI 层的中文输入
/// 没法在设备上点通；这里用真实 AppState 把「解析 → 写进日历」
/// 整条链路跑一遍，保证地点不会在落地时丢掉。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/ui/ai_command.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

void main() {
  late Directory tempDir;
  late AppState state;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('gridnova_ai_');
    state = AppState(
      vault: Vault(
        directory: tempDir,
        keyStore: InMemoryKeyStore(),
        crypto: CryptoService(),
      ),
    );
    await state.init();
    // 空保险库不会建 Repository，先创建一次。
    expect(await state.createVault(), isTrue);
  });

  tearDown(() async {
    state.dispose();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('「明天早上11点去东八抽签」整条链路：时间/地点/标题都对', () async {
    final now = DateTime.now();
    final tomorrow = DateTime(
      now.year,
      now.month,
      now.day,
    ).add(const Duration(days: 1));

    final cmd = AiCommand.parse('明天早上11点去东八抽签', now: now);
    expect(cmd.kind, AiKind.createEvent);
    expect(
      cmd.startAt,
      DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 11),
    );
    expect(cmd.location, '东八');
    expect(cmd.eventTitle, '抽签');

    final ok = await cmd.execute(state);
    expect(ok, isTrue);

    final events = state.calendarEvents;
    expect(events.length, 1);

    final e = events.single;
    expect(e.title, '抽签');
    expect(e.location, '东八', reason: '地点必须在落库时保留，不能只活在解析结果里');
    expect(e.startAt.hour, 11);
    expect(e.endAt.difference(e.startAt), const Duration(hours: 1));
  });

  test('没有地点时 location 为 null，不塞空字符串', () async {
    final cmd = AiCommand.parse('明天下午3点开班会', now: DateTime.now());
    expect(cmd.location, isNull);
    await cmd.execute(state);

    final e = state.calendarEvents.single;
    expect(e.title, '开班会');
    expect(e.location, isNull);
  });

  test('地点能持久化到 JSON 并读回', () {
    final e = CalendarEvent(
      id: 'x',
      title: '抽签',
      startAt: DateTime(2026, 12, 9, 11),
      endAt: DateTime(2026, 12, 9, 12),
      location: '东八',
    );
    final json = e.toJson();
    expect(json['location'], '东八');
    expect(CalendarEvent.fromJson(json).location, '东八');
  });

  test('老数据没有 location 字段时不崩', () {
    final e = CalendarEvent.fromJson({
      'id': 'x',
      'title': '旧日程',
      'startAt': '2026-12-09T11:00:00.000',
      'endAt': '2026-12-09T12:00:00.000',
    });
    expect(e.location, isNull);
  });
}
