import '../data/models.dart';
import '../data/vault.dart';

typedef SyncChange = ({
  String category,
  String title,
  String? before,
  String? after,
});
typedef _Key = (String, String, String);
typedef _Value = ({String name, String detail});

/// 只取用户可见的教务字段。忽略抓取时间、原始响应和本地调课记录。
class SyncSnapshot {
  SyncSnapshot.capture(VaultDocument doc, String sourceId) {
    final names = {for (final course in doc.courses) course.id: course.name};
    for (final course in doc.courses) {
      if (course.provenance?.sourceId != sourceId) continue;
      _rows[('课程', course.semesterId, course.id)] = (
        name: course.name,
        detail: _join([
          course.teacher,
          course.code,
          course.courseType,
          course.campus,
          if (course.credit != null) '${course.credit} 学分',
          if (course.hours != null) '${course.hours} 学时',
          course.remark,
        ]),
      );
    }
    final lessons = <_Key, List<String>>{};
    for (final s in doc.sessions) {
      if (s.provenance?.sourceId != sourceId || s.adjustedFrom != null) {
        continue;
      }
      final day = s.weekday >= 1 && s.weekday <= 7
          ? '周${'一二三四五六日'[s.weekday - 1]}'
          : '星期待定';
      final key = ('上课安排', s.semesterId, s.courseId);
      (lessons[key] ??= []).add(
        _join([
          s.weeks.isEmpty ? '每周' : '第 ${WeekCodec.encode(s.weeks)} 周',
          '$day ${s.startSlot}-${s.endSlot} 节',
          s.location,
          s.teacher,
          s.topic,
        ]),
      );
    }
    for (final item in lessons.entries) {
      _rows[item.key] = (
        name: names[item.key.$3] ?? '未命名课程',
        detail: (item.value..sort()).join('\n'),
      );
    }
    for (final g in doc.grades) {
      if (g.provenance?.sourceId != sourceId) continue;
      _rows[('成绩', g.semesterId, g.id)] = (
        name: g.courseName,
        detail: _join([
          g.score?.toString() ?? g.scoreText ?? '成绩待定',
          if (g.gradePoint != null) '绩点 ${g.gradePoint}',
          if (g.credit != null) '${g.credit} 学分',
          g.courseType,
          g.nature,
          g.examType,
          g.remark,
        ]),
      );
    }
    // 教务适配器把考试时间编码进 ID。改期时按同学期同课程对比整组场次。
    final exams = <_Key, List<String>>{};
    for (final e in doc.exams) {
      if (e.provenance?.sourceId != sourceId || e.isCustom) continue;
      final key = ('考试', e.semesterId, e.courseName);
      (exams[key] ??= []).add(
        _join([
          e.examDate?.toIso8601String().split('T').first ?? '日期待定',
          [e.startTime, e.endTime].whereType<String>().join('-'),
          e.location,
          if (e.seatNo != null) '座位 ${e.seatNo}',
          e.examType,
          e.examBatch,
          e.remark,
        ]),
      );
    }
    for (final item in exams.entries) {
      _rows[item.key] = (
        name: item.key.$3,
        detail: (item.value..sort()).join('\n'),
      );
    }
  }

  final _rows = <_Key, _Value>{};
  static String _join(List<String?> fields) => fields
      .whereType<String>()
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .join(' · ');

  List<SyncChange> changesTo(SyncSnapshot after) {
    final changes = <SyncChange>[];
    for (final key in {..._rows.keys, ...after._rows.keys}) {
      final old = _rows[key], current = after._rows[key];
      if (old == current) continue;
      String? describe(_Value? row) => row == null
          ? null
          : _join([
              if (old?.name != current?.name || row.detail.isEmpty) row.name,
              row.detail,
            ]);
      changes.add((
        category: key.$1,
        title: '${current?.name ?? old!.name} · ${key.$2}',
        before: describe(old),
        after: describe(current),
      ));
    }
    return List.unmodifiable(changes);
  }
}
