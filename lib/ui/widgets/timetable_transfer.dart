/// 课表导出 / 导入。
///
/// ## 关于加密
///
/// 应用内的数据始终加密（vault.sbk，设备密钥托管在系统密钥库）。
///
/// 导出的 `.ics` 是**明文**——这是它能被第三方日历读取的前提。
/// 导出动作由用户主动发起，面板里明确标注了「明文文件，拿到的人都能看」。
///
/// 想加密分享的话，目前的路径是整库备份（设置 → 数据源），
/// 那份是加密的，但只有本机能解开。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/ics.dart';
import '../../data/models.dart';
import '../../data/timetable_image.dart';
import '../state/app_state.dart';
import '../theme.dart';

/// 打开导出/导入面板。
Future<void> showTimetableTransfer(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => const _TransferSheet(),
  );
}

class _TransferSheet extends StatefulWidget {
  const _TransferSheet();

  @override
  State<_TransferSheet> createState() => _TransferSheetState();
}

class _TransferSheetState extends State<_TransferSheet> {
  bool _busy = false;
  String? _status;

  Future<void> _exportImage() async {
    final state = context.read<AppState>();
    final semester = state.semester;
    final repository = state.repository;
    if (semester == null || repository == null) {
      _say('还没有课表数据');
      return;
    }
    var showTeacher = false;
    var showLocation = false;
    Uint8List? image = await _renderImage(
      state,
      semester,
      showTeacher,
      showLocation,
    );
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('课表图片预览'),
          content: SizedBox(
            width: 360,
            height: 520,
            child: Column(
              children: [
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('显示教师姓名'),
                  value: showTeacher,
                  onChanged: (value) async {
                    showTeacher = value ?? false;
                    setDialogState(() => image = null);
                    image = await _renderImage(
                      state,
                      semester,
                      showTeacher,
                      showLocation,
                    );
                    if (dialogContext.mounted) setDialogState(() {});
                  },
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('显示上课地点'),
                  value: showLocation,
                  onChanged: (value) async {
                    showLocation = value ?? false;
                    setDialogState(() => image = null);
                    image = await _renderImage(
                      state,
                      semester,
                      showTeacher,
                      showLocation,
                    );
                    if (dialogContext.mounted) setDialogState(() {});
                  },
                ),
                Expanded(
                  child: image == null
                      ? const Center(child: CircularProgressIndicator())
                      : InteractiveViewer(
                          child: Image.memory(image!, fit: BoxFit.contain),
                        ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            FilledButton.icon(
              onPressed: image == null
                  ? null
                  : () async {
                      final imageBytes = image;
                      if (imageBytes == null) return;
                      final stamp = DateTime.now().toIso8601String().substring(
                        0,
                        10,
                      );
                      final saved = await FilePicker.saveFile(
                        fileName:
                            '格新校园-${semester.name}-第${state.currentWeek}周-$stamp.png',
                        bytes: imageBytes,
                        mimeType: 'image/png',
                        dialogTitle: '保存课表图片',
                      );
                      if (saved != null && dialogContext.mounted) {
                        Navigator.pop(dialogContext);
                        _say('课表图片已保存');
                      }
                    },
              icon: const Icon(Icons.save_alt_rounded),
              label: const Text('保存图片'),
            ),
            FilledButton.tonalIcon(
              onPressed: image == null
                  ? null
                  : () {
                      final imageBytes = image;
                      if (imageBytes == null) return;
                      _shareImage(dialogContext, imageBytes, semester, state);
                    },
              icon: const Icon(Icons.share_outlined),
              label: const Text('系统分享'),
            ),
          ],
        ),
      ),
    );
  }

  Future<Uint8List> _renderImage(
    AppState state,
    Semester semester,
    bool showTeacher,
    bool showLocation,
  ) {
    final repository = state.repository!;
    return renderTimetableImage(
      semester: semester,
      schedule: state.schedule,
      week: state.currentWeek,
      courses: {for (final course in state.courses) course.id: course},
      sessions: repository.effectiveSessions(semester.id),
      showTeacher: showTeacher,
      showLocation: showLocation,
    );
  }

  Future<void> _shareImage(
    BuildContext dialogContext,
    Uint8List imageBytes,
    Semester semester,
    AppState state,
  ) async {
    final fileName = '格新校园-${semester.name}-第${state.currentWeek}周课表.png';
    try {
      final result = await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(imageBytes, mimeType: 'image/png')],
          fileNameOverrides: [fileName],
          text: '格新校园 · ${semester.name} · 第 ${state.currentWeek} 周',
          subject: '课表图片',
        ),
      );
      if (result.status == ShareResultStatus.success && dialogContext.mounted) {
        Navigator.pop(dialogContext);
        _say('已打开系统分享面板');
      }
    } catch (_) {
      if (dialogContext.mounted) {
        _say('系统分享失败，可以保存 PNG 后通过其他应用发送');
      }
    }
  }

  // ── 导出 ──

  Future<void> _exportIcs() async {
    final state = context.read<AppState>();
    final sem = state.semester;
    final schedule = state.schedule;
    if (sem == null) {
      _say('还没有课表数据');
      return;
    }

    setState(() {
      _busy = true;
      _status = null;
    });

    try {
      final courses = {for (final c in state.courses) c.id: c};
      final sessions = state.repository!.effectiveSessions(sem.id);

      final events = expandTimetable(
        semester: sem,
        schedule: schedule,
        courses: courses,
        sessions: sessions,
      );
      if (events.isEmpty) {
        _say('这个学期没有课程可以导出');
        return;
      }

      final text = buildIcs(events: events, calendarName: sem.name);

      final name = '${sem.name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-')}.ics';
      // saveFile 走系统文件选择器，Android 上由 SAF 处理写入权限——
      // 直接拿 getDirectoryPath 返回的路径写文件，在 Android 10+
      // 会因为没有 content:// 权限而失败。
      final saved = await FilePicker.saveFile(
        fileName: name,
        bytes: utf8.encode(text),
        mimeType: 'text/calendar',
        dialogTitle: '保存课表',
      );
      if (saved == null) return;

      _say('已导出 ${events.length} 条课程到 $name');
    } catch (e) {
      _say('导出失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── 导入 ──

  Future<void> _importIcs() async {
    final state = context.read<AppState>();
    final sem = state.semester;
    final schedule = state.schedule;
    if (sem == null) {
      _say('先设置好当前学期再导入');
      return;
    }

    setState(() {
      _busy = true;
      _status = null;
    });

    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: '选择 .ics 文件',
        type: FileType.any,
      );
      final path = picked?.path;
      if (path == null) return;

      final text = await File(path).readAsString(encoding: utf8);
      final events = parseIcs(text);
      if (events.isEmpty) {
        _say('这个文件里没有找到课程事件');
        return;
      }

      final result = groupIcsIntoCourses(
        events: events,
        semester: sem,
        schedule: schedule,
      );

      if (result.courses.isEmpty) {
        _say('没有可导入的课程（${result.skipped.length} 条对不上时间）');
        return;
      }

      // 先给用户看一眼要导入什么，确认了再写。
      if (!mounted) return;
      final ok = await _confirmImport(result.courses, result.skipped.length);
      if (ok != true) return;

      var added = 0;
      for (final c in result.courses) {
        final done = await state.addCustomCourse(
          name: c.name,
          teacher: c.teacher,
          location: c.location,
          weekday: c.weekday,
          startSlot: c.startSlot,
          endSlot: c.endSlot,
          weeks: c.weeks,
        );
        if (done) added++;
      }

      _say(
        '已导入 $added 门课'
        '${result.skipped.isNotEmpty ? '，跳过 ${result.skipped.length} 条' : ''}',
      );
    } catch (e) {
      _say('导入失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool?> _confirmImport(List<ImportedCourse> courses, int skipped) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('导入 ${courses.length} 门课', style: AppTheme.title),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final c in courses.take(30))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '${c.name} · 周${c.weekday} 第 ${c.startSlot}-${c.endSlot} 节'
                      ' · ${c.weeks.length} 周',
                      style: AppTheme.caption.copyWith(fontSize: 12),
                    ),
                  ),
                if (courses.length > 30)
                  Text('…还有 ${courses.length - 30} 门', style: AppTheme.caption),
                if (skipped > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      '另有 $skipped 条事件对不上本学期的时间，会跳过。',
                      style: AppTheme.caption.copyWith(
                        fontSize: 11,
                        color: AppTheme.warning,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('导入'),
          ),
        ],
      ),
    );
  }

  void _say(String msg) {
    if (!mounted) return;
    setState(() => _status = msg);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerLowest,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.outline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(Icons.swap_vert_rounded, size: 18, color: AppTheme.accent),
              const SizedBox(width: 8),
              Text('课表导入导出', style: AppTheme.title.copyWith(fontSize: 15)),
              const Spacer(),
              if (_busy)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '导出成 .ics 可导入系统日历；导入支持任何标准 .ics 文件。',
            style: AppTheme.caption.copyWith(
              fontSize: 11,
              height: 1.5,
              color: AppTheme.textTertiary,
            ),
          ),
          const SizedBox(height: 16),

          _Action(
            icon: Icons.ios_share_rounded,
            title: '导出 .ics',
            subtitle: '标准日历格式，Apple / Google / Outlook 都能导入',
            note: '明文文件，拿到的人都能看',
            onTap: _busy ? null : _exportIcs,
          ),
          const SizedBox(height: 8),
          _Action(
            icon: Icons.image_outlined,
            title: '导出课表图片',
            subtitle: '预览后保存 PNG，可选择隐藏教师和地点',
            onTap: _busy ? null : _exportImage,
          ),
          const SizedBox(height: 8),
          _Action(
            icon: Icons.file_download_outlined,
            title: '导入 .ics',
            subtitle: '从别的日历或课表应用导入',
            onTap: _busy ? null : _importIcs,
          ),

          if (_status != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
              decoration: BoxDecoration(
                color: cs.surfaceContainer,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.outline),
              ),
              child: Text(
                _status!,
                style: AppTheme.caption.copyWith(fontSize: 11.5, height: 1.5),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.note,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(13, 11, 13, 12),
        decoration: BoxDecoration(
          color: cs.surfaceContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.outline),
        ),
        child: Row(
          children: [
            Icon(icon, size: 19, color: AppTheme.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTheme.body.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      height: 1.4,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                  if (note != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      note!,
                      style: AppTheme.caption.copyWith(
                        fontSize: 10,
                        height: 1.4,
                        color: AppTheme.warning,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppTheme.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}
