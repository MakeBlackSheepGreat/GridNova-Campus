import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/sync/widget_snapshot.dart';

void main() {
  test('桌面数据只包含下节课、今日课程和近期非自定义考试', () {
    final now = DateTime(2026, 12, 13, 9);
    final doc = VaultDocument(
      profile: const StudentProfile(name: '不应暴露'),
      campus: const CampusAccount(phone: '13800000000'),
      exams: [
        ExamRecord(
          id: 'future',
          semesterId: 'term',
          courseName: '数据结构',
          examDate: DateTime(2026, 12, 17),
          startTime: '09:00',
          location: '东一教室',
        ),
        ExamRecord(
          id: 'custom',
          semesterId: 'term',
          courseName: '私人事件',
          examDate: DateTime(2026, 12, 15),
          isCustom: true,
        ),
        ExamRecord(
          id: 'old',
          semesterId: 'term',
          courseName: '旧考试',
          examDate: DateTime(2026, 12, 1),
        ),
      ],
    );

    final snapshot = WidgetSnapshot.fromRepository(Repository(doc), now: now);
    final decoded = jsonDecode(snapshot.encode()) as Map<String, dynamic>;

    expect(decoded['nextClasses'], isEmpty);
    expect(decoded['today'], isEmpty);
    expect((decoded['exams'] as List).single['name'], '数据结构');
    expect(snapshot.encode(), isNot(contains('13800000000')));
    expect(snapshot.encode(), isNot(contains('不应暴露')));
    expect(snapshot.encode(), isNot(contains('私人事件')));
  });

  test('锁定快照不含缓存课程详情', () {
    expect(WidgetSnapshot.cleared, '{"locked":true}');
  });
}
