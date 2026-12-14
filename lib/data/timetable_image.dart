import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/campus_time.dart';
import 'course_location.dart';
import 'models.dart';

Future<Uint8List> renderTimetableImage({
  required Semester semester,
  required Schedule schedule,
  required int week,
  required Map<String, Course> courses,
  required Iterable<CourseSession> sessions,
  required bool showTeacher,
  required bool showLocation,
}) async {
  const width = 1200.0;
  const margin = 36.0;
  const timeWidth = 72.0;
  const headerHeight = 190.0;
  const rowHeight = 106.0;
  final slotCount = schedule.slotCount;
  final height = headerHeight + slotCount * rowHeight + 100;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, width, 10000));
  final background = Paint()..color = const Color(0xfff5f8ff);
  canvas.drawRect(Rect.fromLTWH(0, 0, width, height), background);

  double drawText(
    String text,
    double x,
    double y,
    double maxWidth, {
    double size = 24,
    Color color = const Color(0xff1b2434),
    FontWeight weight = FontWeight.normal,
    int maxLines = 1,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: size, color: color, fontWeight: weight),
      ),
      textDirection: TextDirection.ltr,
      maxLines: maxLines,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    painter.paint(canvas, Offset(x, y));
    return painter.height;
  }

  final weekDate = semester.dateOf(week, DateTime.monday);
  drawText(
    semester.name,
    margin,
    35,
    width - margin * 2,
    size: 32,
    weight: FontWeight.w700,
  );
  drawText(
    '第 $week 周 · ${weekDate.year}年${weekDate.month}月${weekDate.day}日开始',
    margin,
    84,
    width - margin * 2,
    size: 21,
    color: const Color(0xff57647a),
  );

  final gridLeft = margin + timeWidth;
  final gridWidth = width - gridLeft - margin;
  final columnWidth = gridWidth / 7;
  const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
  for (var day = 0; day < 7; day++) {
    drawText(
      '周${weekdays[day]}',
      gridLeft + day * columnWidth,
      142,
      columnWidth,
      size: 20,
      color: const Color(0xff57647a),
      weight: FontWeight.w600,
    );
  }

  final line = Paint()
    ..color = const Color(0xffd9e1ef)
    ..strokeWidth = 1.4;
  for (var slot = 0; slot <= slotCount; slot++) {
    final y = headerHeight + slot * rowHeight;
    canvas.drawLine(Offset(margin, y), Offset(width - margin, y), line);
    if (slot < slotCount) {
      drawText(
        '${slot + 1}',
        margin + 20,
        y + 35,
        timeWidth - 20,
        size: 19,
        color: const Color(0xff69758a),
      );
    }
  }
  for (var day = 0; day <= 7; day++) {
    final x = gridLeft + day * columnWidth;
    canvas.drawLine(
      Offset(x, headerHeight),
      Offset(x, headerHeight + slotCount * rowHeight),
      line,
    );
  }

  final applicable = sessions.where((session) => session.inWeek(week));
  for (final session in applicable) {
    final course = courses[session.courseId];
    if (course == null ||
        session.weekday < 1 ||
        session.weekday > 7 ||
        session.startSlot < 1 ||
        session.endSlot > slotCount ||
        session.endSlot < session.startSlot) {
      continue;
    }
    final left = gridLeft + (session.weekday - 1) * columnWidth + 5;
    final top = headerHeight + (session.startSlot - 1) * rowHeight + 5;
    final rect = Rect.fromLTWH(
      left,
      top,
      columnWidth - 10,
      (session.endSlot - session.startSlot + 1) * rowHeight - 10,
    );
    final color = Color(
      0xff000000 | ((course.colorSeed * 2654435761) & 0xffffff),
    );
    final cardPaint = Paint()..color = color.withValues(alpha: 0.16);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(13)),
      cardPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(13)),
      Paint()
        ..color = color.withValues(alpha: 0.70)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(rect, const Radius.circular(13)));
    final textX = left + 10;
    final textWidth = rect.width - 20;
    var textY = top + 12;
    textY +=
        drawText(
          course.name,
          textX,
          textY,
          textWidth,
          size: 18,
          weight: FontWeight.w700,
          maxLines: 2,
        ) +
        5;
    textY +=
        drawText(
          '${schedule.rangeOf(session.startSlot, session.endSlot)} · 第${session.startSlot}-${session.endSlot}节',
          textX,
          textY,
          textWidth,
          size: 14,
          color: const Color(0xff48556a),
        ) +
        4;
    final teacher = session.teacher?.trim().isNotEmpty == true
        ? session.teacher!.trim()
        : course.teacher?.trim();
    final contentBottom = rect.bottom - 6;
    if (showTeacher &&
        teacher?.isNotEmpty == true &&
        textY + 17 <= contentBottom) {
      textY +=
          drawText(
            teacher!,
            textX,
            textY,
            textWidth,
            size: 14,
            color: const Color(0xff48556a),
          ) +
          3;
    }
    if (showLocation &&
        session.compactLocation?.trim().isNotEmpty == true &&
        textY + 17 <= contentBottom) {
      drawText(
        session.compactLocation!.trim(),
        textX,
        textY,
        textWidth,
        size: 14,
        color: const Color(0xff48556a),
        maxLines: 1,
      );
    }
    canvas.restore();
  }
  drawText(
    '格新校园 · 课表图片',
    margin,
    height - 52,
    width - margin * 2,
    size: 15,
    color: const Color(0xff68758a),
  );

  final image = await recorder.endRecording().toImage(
    width.toInt(),
    height.toInt(),
  );
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('生成课表图片失败');
    return data.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// 整学期课表卡片上的周次文案。
///
/// 空集合沿用 [CourseSession.inWeek] 的语义，表示每周上课；
/// 连续周次写成 `1-8周`，等差的单周/双周写成 `1-15单周` / `2-16双周`。
String formatTimetableWeeks(Set<int> weeks) {
  if (weeks.isEmpty) return '每周';
  final sorted = weeks.where((w) => w > 0).toSet().toList()..sort();
  if (sorted.isEmpty) return '无';
  if (sorted.length == 1) return '${sorted.first}周';
  var stepTwo = true;
  for (var i = 1; i < sorted.length; i++) {
    if (sorted[i] - sorted[i - 1] != 2) {
      stepTwo = false;
      break;
    }
  }
  if (stepTwo) {
    if (sorted.every((w) => w.isOdd)) {
      return '${sorted.first}-${sorted.last}单周';
    }
    if (sorted.every((w) => w.isEven)) {
      return '${sorted.first}-${sorted.last}双周';
    }
  }
  return '${WeekCodec.encode(sorted.toSet())}周';
}

Future<Uint8List> renderSemesterTimetableImage({
  required Semester semester,
  required Schedule schedule,
  required Map<String, Course> courses,
  required Iterable<CourseSession> sessions,
  required bool showTeacher,
  required bool showLocation,
}) async {
  const margin = 36.0;
  const timeWidth = 72.0;
  const headerHeight = 190.0;
  const rowHeight = 106.0;
  final slotCount = schedule.slotCount;
  final entries = <({CourseSession session, Course course, int order})>[];
  final groups = <(String, int, int, int, String?, String?), int>{};
  for (final session in sessions) {
    final course = courses[session.courseId];
    if (course == null ||
        course.semesterId != semester.id ||
        session.semesterId != semester.id ||
        session.weekday < 1 ||
        session.weekday > 7 ||
        session.startSlot < 1 ||
        session.endSlot > slotCount ||
        session.endSlot < session.startSlot) {
      continue;
    }
    final weeks = session.weeks
        .where((w) => w >= 1 && w <= semester.totalWeeks)
        .toSet();
    if (session.weeks.isNotEmpty && weeks.isEmpty) continue;
    // 按图片上实际显示的内容合并分周记录，保留调课后的节次与地点差异。
    final key = (
      session.courseId,
      session.weekday,
      session.startSlot,
      session.endSlot,
      showTeacher
          ? (session.teacher?.trim().isNotEmpty == true
                ? session.teacher!.trim()
                : course.teacher?.trim())
          : null,
      showLocation ? session.compactLocation?.trim() : null,
    );
    final index = groups[key];
    if (index != null) {
      final prev = entries[index].session;
      if (prev.weeks.isEmpty || weeks.isEmpty) {
        weeks.clear();
      } else {
        weeks.addAll(prev.weeks);
      }
      entries[index] = (
        session: prev.copyWith(weeks: weeks),
        course: course,
        order: index,
      );
    } else {
      groups[key] = entries.length;
      entries.add((
        session: session.copyWith(weeks: weeks),
        course: course,
        order: entries.length,
      ));
    }
  }

  // 每个星期内按节次区间分栏：节次重叠的课程进入不同栏并行展示，
  // 节次不重叠的课程复用同一栏，保证同格卡片矩形互不相交。
  final weekdayLanes =
      <int, List<({CourseSession session, Course course, int lane})>>{};
  for (var day = 1; day <= 7; day++) {
    final dayEntries =
        entries.where((entry) => entry.session.weekday == day).toList()
          ..sort((a, b) {
            final byStart = a.session.startSlot.compareTo(b.session.startSlot);
            if (byStart != 0) return byStart;
            final byEnd = a.session.endSlot.compareTo(b.session.endSlot);
            if (byEnd != 0) return byEnd;
            return a.order.compareTo(b.order);
          });
    final laneEnds = <int>[];
    final placed = <({CourseSession session, Course course, int lane})>[];
    for (final entry in dayEntries) {
      var lane = laneEnds.indexWhere(
        (endSlot) => endSlot < entry.session.startSlot,
      );
      if (lane < 0) {
        lane = laneEnds.length;
        laneEnds.add(entry.session.endSlot);
      } else {
        laneEnds[lane] = entry.session.endSlot;
      }
      placed.add((session: entry.session, course: entry.course, lane: lane));
    }
    if (placed.isNotEmpty) weekdayLanes[day] = placed;
  }

  // 同一时段有多门课时仅加宽对应的星期，给周次、单双周留出阅读空间。
  final dayWidths = List.filled(7, 148.0);
  for (final entry in weekdayLanes.entries) {
    for (final item in entry.value) {
      final desired = (item.lane + 1) * 116.0;
      if (desired > dayWidths[entry.key - 1]) {
        dayWidths[entry.key - 1] = desired.clamp(148.0, 1000.0);
      }
    }
  }
  final dayOffsets = <double>[margin + timeWidth];
  for (final width in dayWidths) {
    dayOffsets.add(dayOffsets.last + width);
  }
  final width = dayOffsets.last + margin;
  final height = headerHeight + slotCount * rowHeight + 100;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width, height));
  final background = Paint()..color = const Color(0xfff5f8ff);
  canvas.drawRect(Rect.fromLTWH(0, 0, width, height), background);

  double drawText(
    String text,
    double x,
    double y,
    double maxWidth, {
    double size = 24,
    Color color = const Color(0xff1b2434),
    FontWeight weight = FontWeight.normal,
    int maxLines = 1,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: size, color: color, fontWeight: weight),
      ),
      textDirection: TextDirection.ltr,
      maxLines: maxLines,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    painter.paint(canvas, Offset(x, y));
    return painter.height;
  }

  final startDate = semester.dateOf(1, DateTime.monday);
  drawText(
    semester.name,
    margin,
    35,
    width - margin * 2,
    size: 32,
    weight: FontWeight.w700,
  );
  drawText(
    '全学期课表 · 共${semester.totalWeeks}周 · ${startDate.year}年${startDate.month}月${startDate.day}日开始',
    margin,
    84,
    width - margin * 2,
    size: 21,
    color: const Color(0xff57647a),
  );

  const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
  for (var day = 0; day < 7; day++) {
    drawText(
      '周${weekdays[day]}',
      dayOffsets[day],
      142,
      dayWidths[day],
      size: 20,
      color: const Color(0xff57647a),
      weight: FontWeight.w600,
    );
  }

  final line = Paint()
    ..color = const Color(0xffd9e1ef)
    ..strokeWidth = 1.4;
  for (var slot = 0; slot <= slotCount; slot++) {
    final y = headerHeight + slot * rowHeight;
    canvas.drawLine(Offset(margin, y), Offset(width - margin, y), line);
    if (slot < slotCount) {
      drawText(
        '${slot + 1}',
        margin + 20,
        y + 15,
        timeWidth - 20,
        size: 19,
        color: const Color(0xff69758a),
      );
      final period = schedule.slotAt(slot + 1);
      drawText(
        '${period.start}\n${period.end}',
        margin + 6,
        y + 45,
        timeWidth - 8,
        size: 15,
        maxLines: 2,
        color: const Color(0xff69758a),
      );
    }
  }
  for (var day = 0; day <= 7; day++) {
    final x = dayOffsets[day];
    canvas.drawLine(
      Offset(x, headerHeight),
      Offset(x, headerHeight + slotCount * rowHeight),
      line,
    );
  }

  for (final dayEntry in weekdayLanes.entries) {
    final day = dayEntry.key;
    final placed = dayEntry.value;
    var laneCount = 1;
    for (final item in placed) {
      if (item.lane + 1 > laneCount) laneCount = item.lane + 1;
    }
    final columnLeft = dayOffsets[day - 1];
    final columnWidth = dayWidths[day - 1];
    final compact = laneCount > 1;
    final inset = compact ? 3.0 : 5.0;
    const laneGap = 2.0;
    final availableWidth = columnWidth - inset * 2;
    final laneWidth = laneCount == 1
        ? availableWidth
        : (availableWidth - laneGap * (laneCount - 1)) / laneCount;
    final nameSize = laneCount <= 1 ? 18.0 : (laneCount == 2 ? 15.0 : 12.0);
    final detailSize = laneCount <= 1 ? 14.0 : (laneCount == 2 ? 12.0 : 10.0);
    final padX = laneCount <= 1 ? 10.0 : (laneCount == 2 ? 5.0 : 3.0);

    for (final item in placed) {
      final session = item.session;
      final course = item.course;
      final span = session.endSlot - session.startSlot + 1;
      final left = columnLeft + inset + item.lane * (laneWidth + laneGap);
      final top = headerHeight + (session.startSlot - 1) * rowHeight + 5;
      final rect = Rect.fromLTWH(left, top, laneWidth, span * rowHeight - 10);
      final color = Color(
        0xff000000 | ((course.colorSeed * 2654435761) & 0xffffff),
      );
      final cardPaint = Paint()..color = color.withValues(alpha: 0.16);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(13)),
        cardPaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(13)),
        Paint()
          ..color = color.withValues(alpha: 0.70)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      canvas.save();
      canvas.clipRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(13)),
      );
      final textX = left + padX;
      final rawTextWidth = rect.width - padX * 2;
      final textWidth = rawTextWidth > 1 ? rawTextWidth : 1.0;
      var textY = top + (compact ? 8.0 : 12.0);
      textY +=
          drawText(
            course.name,
            textX,
            textY,
            textWidth,
            size: nameSize,
            weight: FontWeight.w700,
            maxLines: span <= 1 ? 2 : 4,
          ) +
          (compact ? 3 : 5);
      textY +=
          drawText(
            formatTimetableWeeks(session.weeks),
            textX,
            textY,
            textWidth,
            size: detailSize,
            color: const Color(0xff1b2434),
            weight: FontWeight.w600,
            maxLines: span > 1 ? 3 : 2,
          ) +
          (compact ? 2 : 3);
      final teacher = session.teacher?.trim().isNotEmpty == true
          ? session.teacher!.trim()
          : course.teacher?.trim();
      final contentBottom = rect.bottom - 6;
      if (showTeacher &&
          teacher?.isNotEmpty == true &&
          textY + detailSize * 1.2 <= contentBottom) {
        textY +=
            drawText(
              teacher!,
              textX,
              textY,
              textWidth,
              size: detailSize,
              color: const Color(0xff48556a),
            ) +
            (compact ? 2 : 3);
      }
      if (showLocation &&
          session.compactLocation?.trim().isNotEmpty == true &&
          textY + detailSize * 1.2 <= contentBottom) {
        drawText(
          session.compactLocation!.trim(),
          textX,
          textY,
          textWidth,
          size: detailSize,
          color: const Color(0xff48556a),
          maxLines: 1,
        );
      }
      canvas.restore();
    }
  }
  drawText(
    '格新校园 · 课表图片',
    margin,
    height - 52,
    width - margin * 2,
    size: 15,
    color: const Color(0xff68758a),
  );

  final image = await recorder.endRecording().toImage(
    width.toInt(),
    height.toInt(),
  );
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('生成课表图片失败');
    return data.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
