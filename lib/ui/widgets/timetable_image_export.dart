/// 课表图片导出。
///
/// 从课表页设置进入的独立入口：先生成并预览 PNG，再保存或调用系统分享。
/// 预览可以在「整学期」和「当前选中周」之间切换，默认整学期。
/// 单周模式使用 [AppState.selectedWeek]，而不是按日期推算的当前周。
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/campus_time.dart';
import '../../data/models.dart';
import '../../data/timetable_image.dart';
import '../state/app_state.dart';
import '../theme.dart';

part 'timetable_image_export_data.dart';

/// 图片导出的时间范围。
enum TimetableImageScope { semester, week }

/// 系统分享的结果，用来区分成功、用户取消和平台不可用。
enum TimetableImageShareOutcome { success, dismissed, unavailable }

/// 打开预览时冻结的一份课表数据。
///
/// 渲染、文件名和分享文案都只读这份快照，避免异步过程中外部状态变化
/// 导致「预览是一个学期、保存文件名却是另一个周次」。
class TimetableImageExportData {
  const TimetableImageExportData({
    required this.semester,
    required this.schedule,
    required this.courses,
    required this.sessions,
    required this.selectedWeek,
  });

  final Semester semester;
  final Schedule schedule;
  final Map<String, Course> courses;
  final List<CourseSession> sessions;

  /// 课表页当前选中的周次（不是按日期推算的当前周）。
  final int selectedWeek;

  static TimetableImageExportData? fromState(AppState state) {
    final semester = state.semester;
    final repository = state.repository;
    if (semester == null || repository == null) return null;
    return TimetableImageExportData(
      semester: semester,
      schedule: state.schedule,
      courses: Map<String, Course>.unmodifiable({
        for (final course in state.courses) course.id: course,
      }),
      sessions: List<CourseSession>.unmodifiable(
        repository.effectiveSessions(semester.id),
      ),
      selectedWeek: state.selectedWeek,
    );
  }
}

typedef TimetableImageRenderCallback =
    Future<Uint8List> Function(
      TimetableImageScope scope,
      TimetableImageExportData data,
      bool showTeacher,
      bool showLocation,
    );

typedef TimetableImageSaveCallback =
    Future<String?> Function({
      required String fileName,
      required Uint8List bytes,
    });

typedef TimetableImageShareCallback =
    Future<TimetableImageShareOutcome> Function({
      required Uint8List bytes,
      required String fileName,
      required String text,
    });

/// 去掉文件名 / 路径里的非法字符；全部被清掉时退回「课表」。
String sanitizeTimetableImageName(String name) {
  final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-').trim();
  return cleaned.isEmpty ? '课表' : cleaned;
}

/// 保存与分享共用的文件名主体（不含扩展名和日期）。
String timetableImageFileBaseName({
  required String semesterName,
  required TimetableImageScope scope,
  required int week,
}) {
  final safeName = sanitizeTimetableImageName(semesterName);
  if (scope == TimetableImageScope.week) {
    return '格新校园-$safeName-第$week周课表';
  }
  return '格新校园-$safeName-整学期课表';
}

/// 保存和分享使用同一个文件名，保证两处命名一致。
String timetableImageFileName({
  required String semesterName,
  required TimetableImageScope scope,
  required int week,
  DateTime? now,
}) {
  final stamp = (now ?? DateTime.now()).toIso8601String().substring(0, 10);
  return '${timetableImageFileBaseName(semesterName: semesterName, scope: scope, week: week)}-$stamp.png';
}

/// 系统分享时附带的文案，与当前预览范围保持一致。
String timetableImageShareText({
  required String semesterName,
  required TimetableImageScope scope,
  required int week,
}) {
  if (scope == TimetableImageScope.week) {
    return '格新校园 · $semesterName · 第 $week 周';
  }
  return '格新校园 · $semesterName · 整学期';
}

/// 打开课表图片导出预览。
Future<void> showTimetableImageExport(
  BuildContext context, {
  TimetableImageRenderCallback? renderer,
  TimetableImageSaveCallback? saver,
  TimetableImageShareCallback? sharer,
  DateTime Function()? clock,
}) async {
  final state = context.read<AppState>();
  final data = TimetableImageExportData.fromState(state);
  if (data == null || data.sessions.isEmpty) {
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(const SnackBar(content: Text('还没有课表数据')));
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (_) => TimetableImageExportDialog(
      data: data,
      renderer: renderer,
      saver: saver,
      sharer: sharer,
      clock: clock,
    ),
  );
}

Future<Uint8List> _renderTimetableImage(
  TimetableImageScope scope,
  TimetableImageExportData data,
  bool showTeacher,
  bool showLocation,
) {
  if (scope == TimetableImageScope.semester) {
    return renderSemesterTimetableImage(
      semester: data.semester,
      schedule: data.schedule,
      courses: data.courses,
      sessions: data.sessions,
      showTeacher: showTeacher,
      showLocation: showLocation,
    );
  }
  return renderTimetableImage(
    semester: data.semester,
    schedule: data.schedule,
    week: data.selectedWeek,
    courses: data.courses,
    sessions: data.sessions,
    showTeacher: showTeacher,
    showLocation: showLocation,
  );
}

Future<String?> _saveTimetableImage({
  required String fileName,
  required Uint8List bytes,
}) async {
  final uri = await FilePicker.saveFile(
    fileName: fileName,
    bytes: bytes,
    mimeType: 'image/png',
    dialogTitle: '保存课表图片',
  );
  return uri?.toString();
}

Future<TimetableImageShareOutcome> _shareTimetableImage({
  required Uint8List bytes,
  required String fileName,
  required String text,
}) async {
  final result = await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, mimeType: 'image/png')],
      fileNameOverrides: [fileName],
      text: text,
      subject: '课表图片',
    ),
  );
  if (result.status == ShareResultStatus.success) {
    return TimetableImageShareOutcome.success;
  }
  if (result.status == ShareResultStatus.dismissed) {
    return TimetableImageShareOutcome.dismissed;
  }
  return TimetableImageShareOutcome.unavailable;
}

/// 课表图片预览对话框。
