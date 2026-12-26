import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_data_snapshot.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

void main() {
  late AppState state;
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp(
      'gridnova_snapshot_exam_date_',
    );
    state = AppState(
      vault: Vault(
        directory: temp,
        keyStore: InMemoryKeyStore(),
        crypto: CryptoService(),
      ),
    );
    await state.init();
    expect(await state.createVault(), isTrue);
  });

  tearDown(() async {
    state.dispose();
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  Map<String, Object?> eventSnapshot(String id) {
    final snapshot = buildPluginDataSnapshot(state);
    final events = (snapshot['calendarEvents'] as List<Object?>)
        .cast<Map<String, Object?>>();
    return events.singleWhere((event) => event['id'] == id);
  }

  void addExam({
    required String id,
    DateTime? examDate,
    String? startTime,
    String sourceId = 'source-a',
  }) {
    state.repository!.document.exams.add(
      ExamRecord(
        id: id,
        semesterId: state.semester!.id,
        courseName: '高等数学',
        examDate: examDate,
        startTime: startTime,
        endTime: startTime == null ? null : '11:00',
        provenance: Provenance(
          sourceId: sourceId,
          fetchedAt: DateTime(2026, 12, 1),
        ),
      ),
    );
  }

  void addEvent({
    required String id,
    String? relatedExamId,
    DateTime? relatedExamAt,
  }) {
    state.repository!.document.calendarEvents.add(
      CalendarEvent(
        id: id,
        title: '高等数学复习',
        startAt: DateTime(2026, 12, 24, 19),
        endAt: DateTime(2026, 12, 24, 20),
        relatedExamId: relatedExamId,
        relatedExamAt: relatedExamAt,
      ),
    );
  }

  test('考试日期跨天时标记改期', () {
    addExam(id: 'exam-a', examDate: DateTime(2026, 12, 24), startTime: '09:00');
    addEvent(
      id: 'review-a',
      relatedExamId: 'exam-a',
      relatedExamAt: DateTime(2026, 12, 23, 19),
    );

    expect(eventSnapshot('review-a')['examDateChanged'], isTrue);
  });

  test('同日只换考试时间不算改期', () {
    addExam(id: 'exam-a', examDate: DateTime(2026, 12, 24), startTime: '09:00');
    addEvent(
      id: 'review-a',
      relatedExamId: 'exam-a',
      relatedExamAt: DateTime(2026, 12, 24, 19),
    );

    expect(eventSnapshot('review-a')['examDateChanged'], isFalse);
  });

  test('缺少复习任务的原始考试日期时不算改期', () {
    addExam(id: 'exam-a', examDate: DateTime(2026, 12, 24), startTime: '09:00');
    addEvent(id: 'review-a', relatedExamId: 'exam-a');

    expect(eventSnapshot('review-a')['examDateChanged'], isFalse);
  });

  test('关联考试缺少考试日时不算改期', () {
    addExam(id: 'exam-a');
    addEvent(
      id: 'review-a',
      relatedExamId: 'exam-a',
      relatedExamAt: DateTime(2026, 12, 23, 19),
    );

    final event = eventSnapshot('review-a');
    expect(event['examMissing'], isFalse);
    expect(event['examDateChanged'], isFalse);
  });

  test('自定义日程不绑定考试时不参与改期判定', () {
    addExam(id: 'exam-a', examDate: DateTime(2026, 12, 24), startTime: '09:00');
    addEvent(id: 'custom-a', relatedExamAt: DateTime(2026, 12, 23, 19));

    final event = eventSnapshot('custom-a');
    expect(event['relatedExamId'], '');
    expect(event['examDateChanged'], isFalse);
  });

  test('同名课程与日期按 relatedExamId 和 sourceId 隔离', () {
    addExam(
      id: 'plugin-exam-a',
      examDate: DateTime(2026, 12, 24),
      startTime: '09:00',
      sourceId: 'org.example.alpha:jwglxt',
    );
    addExam(
      id: 'plugin-exam-b',
      examDate: DateTime(2026, 12, 25),
      startTime: '09:00',
      sourceId: 'org.example.beta:jwglxt',
    );
    addEvent(
      id: 'review-a',
      relatedExamId: 'plugin-exam-a',
      relatedExamAt: DateTime(2026, 12, 24, 19),
    );
    addEvent(
      id: 'review-b',
      relatedExamId: 'plugin-exam-b',
      relatedExamAt: DateTime(2026, 12, 24, 19),
    );

    expect(eventSnapshot('review-a')['examDateChanged'], isFalse);
    expect(eventSnapshot('review-b')['examDateChanged'], isTrue);
  });
}
