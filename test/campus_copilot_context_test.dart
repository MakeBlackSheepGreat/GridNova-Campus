import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/agent/campus_context.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

void main() {
  test('课表 Copilot 上下文自动带入选中学期、当前周、选中日课程与今天课程', () async {
    await appPlugins.detachStore();
    final dir = await Directory.systemTemp.createTemp('campus_context_');
    final state = AppState(
      vault: Vault(
        directory: dir,
        keyStore: InMemoryKeyStore(),
        crypto: CryptoService(),
      ),
    );
    await state.init();
    expect(await state.createVault(), isTrue);
    await state.addCustomCourse(
      name: '高等数学',
      weekday: 1,
      startSlot: 1,
      endSlot: 2,
      weeks: {1, 2},
      location: 'A101',
    );
    state.selectWeek(2);
    state.selectTimetableDay(1);
    state.repository!.document.exams.add(
      ExamRecord(
        id: 'e1',
        semesterId: state.semester!.id,
        courseName: '大学物理',
        examDate: DateTime.now().add(const Duration(days: 2)),
        startTime: '09:00',
        endTime: '11:00',
      ),
    );
    final context = buildTimetableContext(state);
    final sem = state.semester!;
    expect(context, contains('当前学期：${sem.name}'));
    expect(context, contains('当前选中：第 2 周'));
    expect(context, contains('高等数学'));
    expect(context, contains('A101'));
    expect(context, contains('今天课程：'));
    expect(context, contains('今日空档：'));
    expect(context, contains('近期考试（21 天内）：'));
    expect(context, contains('大学物理'));
    state.dispose();
    await appPlugins.detachStore();
    if (await dir.exists()) await dir.delete(recursive: true);
  });
}
