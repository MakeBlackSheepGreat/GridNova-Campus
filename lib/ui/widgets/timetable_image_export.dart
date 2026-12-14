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
class TimetableImageExportDialog extends StatefulWidget {
  const TimetableImageExportDialog({
    super.key,
    required this.data,
    this.renderer,
    this.saver,
    this.sharer,
    this.clock,
  });

  final TimetableImageExportData data;
  final TimetableImageRenderCallback? renderer;
  final TimetableImageSaveCallback? saver;
  final TimetableImageShareCallback? sharer;
  final DateTime Function()? clock;

  @override
  State<TimetableImageExportDialog> createState() =>
      _TimetableImageExportDialogState();
}

class _TimetableImageExportDialogState
    extends State<TimetableImageExportDialog> {
  TimetableImageScope _scope = TimetableImageScope.semester;
  bool _showTeacher = false;
  bool _showLocation = false;

  int _renderId = 0;
  Uint8List? _image;
  Object? _renderError;
  bool _rendering = true;

  bool _saving = false;
  bool _sharing = false;
  String? _actionError;

  bool get _busy => _saving || _sharing;
  bool get _canUseImage =>
      _image != null && !_rendering && _renderError == null && !_busy;

  @override
  void initState() {
    super.initState();
    _startRender(notify: false);
  }

  @override
  void dispose() {
    // 让还在路上的渲染结果在返回后直接作废。
    _renderId++;
    super.dispose();
  }

  void _startRender({bool notify = true}) {
    final id = ++_renderId;
    final scope = _scope;
    final showTeacher = _showTeacher;
    final showLocation = _showLocation;
    void reset() {
      _rendering = true;
      _image = null;
      _renderError = null;
      _actionError = null;
    }

    if (notify) {
      setState(reset);
    } else {
      reset();
    }
    unawaited(_runRender(id, scope, showTeacher, showLocation));
  }

  Future<void> _runRender(
    int id,
    TimetableImageScope scope,
    bool showTeacher,
    bool showLocation,
  ) async {
    final renderer = widget.renderer ?? _renderTimetableImage;
    try {
      final bytes = await renderer(
        scope,
        widget.data,
        showTeacher,
        showLocation,
      );
      // 期间又切换了范围 / 选项，或对话框已经关闭：丢弃过期结果。
      if (!mounted || id != _renderId) return;
      setState(() {
        _image = bytes;
        _renderError = null;
        _rendering = false;
      });
    } catch (error) {
      if (!mounted || id != _renderId) return;
      setState(() {
        _image = null;
        _renderError = error;
        _rendering = false;
      });
    }
  }

  void _setScope(TimetableImageScope scope) {
    if (_busy || scope == _scope) return;
    _scope = scope;
    _startRender();
  }

  void _setShowTeacher(bool value) {
    if (_busy || value == _showTeacher) return;
    _showTeacher = value;
    _startRender();
  }

  void _setShowLocation(bool value) {
    if (_busy || value == _showLocation) return;
    _showLocation = value;
    _startRender();
  }

  String _fileName() {
    return timetableImageFileName(
      semesterName: widget.data.semester.name,
      scope: _scope,
      week: widget.data.selectedWeek,
      now: (widget.clock ?? DateTime.now)(),
    );
  }

  void _cancel() {
    _renderId++;
    Navigator.of(context).maybePop();
  }

  void _finishWithMessage(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.of(context).pop();
    messenger?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    final bytes = _image;
    if (bytes == null || !_canUseImage) return;
    final fileName = _fileName();
    final saver = widget.saver ?? _saveTimetableImage;
    setState(() {
      _saving = true;
      _actionError = null;
    });
    try {
      final saved = await saver(fileName: fileName, bytes: bytes);
      if (!mounted) return;
      if (saved != null) {
        _finishWithMessage('课表图片已保存');
      }
      // saved == null 说明用户在系统文件选择器里取消了，保留预览。
    } catch (_) {
      if (!mounted) return;
      setState(() => _actionError = '保存课表图片失败，请重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _share() async {
    final bytes = _image;
    if (bytes == null || !_canUseImage) return;
    final data = widget.data;
    final fileName = _fileName();
    final text = timetableImageShareText(
      semesterName: data.semester.name,
      scope: _scope,
      week: data.selectedWeek,
    );
    final sharer = widget.sharer ?? _shareTimetableImage;
    setState(() {
      _sharing = true;
      _actionError = null;
    });
    try {
      final outcome = await sharer(
        bytes: bytes,
        fileName: fileName,
        text: text,
      );
      if (!mounted) return;
      if (outcome == TimetableImageShareOutcome.success) {
        _finishWithMessage('已打开系统分享面板');
      } else if (outcome == TimetableImageShareOutcome.unavailable) {
        setState(() => _actionError = '系统分享不可用，可以保存 PNG 后通过其他应用发送');
      }
      // dismissed：用户取消了分享，留在预览里，不提示成功。
    } catch (_) {
      if (!mounted) return;
      setState(() => _actionError = '系统分享失败，可以保存 PNG 后通过其他应用发送');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Widget _buildPreview(ColorScheme cs) {
    if (_rendering) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text('正在生成课表图片…', style: AppTheme.caption.copyWith(fontSize: 11.5)),
          ],
        ),
      );
    }
    if (_renderError != null) {
      return Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 28,
                color: AppTheme.warning,
              ),
              const SizedBox(height: 8),
              Text('生成课表图片失败', style: AppTheme.body.copyWith(fontSize: 13.5)),
              const SizedBox(height: 4),
              Text(
                '请稍后重试',
                style: AppTheme.caption.copyWith(
                  fontSize: 11,
                  color: AppTheme.textTertiary,
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _startRender(),
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: const Text('重试'),
              ),
            ],
          ),
        ),
      );
    }
    final image = _image;
    if (image == null) return const SizedBox.shrink();
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InteractiveViewer(
        minScale: 0.8,
        maxScale: 4,
        child: Center(
          child: Image.memory(
            image,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            errorBuilder: (context, error, stackTrace) => Center(
              child: Text(
                '图片预览失败',
                style: AppTheme.caption.copyWith(fontSize: 11.5),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final screen = MediaQuery.sizeOf(context);
    // 用屏幕尺寸算对话框大小，窄屏下也不用固定 360×520 把内容挤爆。
    final dialogWidth = math.max(200.0, math.min(400.0, screen.width - 32));
    final dialogHeight = math.max(480.0, math.min(640.0, screen.height - 48));
    final week = widget.data.selectedWeek;
    final controlsEnabled = !_busy;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      backgroundColor: cs.surfaceContainerLowest,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: SingleChildScrollView(
        child: SizedBox(
          width: dialogWidth,
          height: dialogHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 8, 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '课表图片预览',
                        style: AppTheme.title.copyWith(fontSize: 17),
                      ),
                    ),
                    IconButton(
                      tooltip: '取消',
                      onPressed: _cancel,
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<TimetableImageScope>(
                      segments: [
                        const ButtonSegment(
                          value: TimetableImageScope.semester,
                          label: Text(
                            '整学期',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        ButtonSegment(
                          value: TimetableImageScope.week,
                          label: Text(
                            '第 $week 周',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      selected: {_scope},
                      showSelectedIcon: false,
                      onSelectionChanged: controlsEnabled
                          ? (selection) {
                              if (selection.isEmpty) return;
                              _setScope(selection.first);
                            }
                          : null,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        padding: WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 8),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        FilterChip(
                          label: const Text('显示教师姓名'),
                          selected: _showTeacher,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          onSelected: controlsEnabled ? _setShowTeacher : null,
                        ),
                        FilterChip(
                          label: const Text('显示上课地点'),
                          selected: _showLocation,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          onSelected: controlsEnabled ? _setShowLocation : null,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_actionError != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
                  child: Text(
                    _actionError!,
                    style: AppTheme.caption.copyWith(
                      fontSize: 11,
                      height: 1.4,
                      color: AppTheme.warning,
                    ),
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
                  child: _buildPreview(cs),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    TextButton(onPressed: _cancel, child: const Text('取消')),
                    FilledButton.icon(
                      onPressed: _canUseImage ? _save : null,
                      icon: _saving
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_alt_rounded, size: 18),
                      label: const Text('保存图片'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: _canUseImage ? _share : null,
                      icon: _sharing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.share_outlined, size: 18),
                      label: const Text('系统分享'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
