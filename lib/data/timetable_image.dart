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
