import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../data/vault.dart';
import '../state/app_state.dart';

/// 系统文件选择器会触发后台锁定，返回时原来的设置页可能已销毁。
Future<void> restoreBackup(BuildContext context, AppState state) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);
  void notify(String message) {
    if (!messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  final browsing = state.browsing;
  late final String text;
  try {
    final file = await FilePicker.pickFile(dialogTitle: '选择格新校园备份');
    if (file == null) return;
    final path = file.path;
    if (path == null) throw const FileSystemException();
    text = await File(path).readAsString();
  } catch (_) {
    notify('无法读取所选文件，请选择可访问的 JSON 备份');
    return;
  }
  late final VaultDocument preview;
  try {
    preview = VaultDocument.parseBackup(text);
  } catch (_) {
    notify('无法识别此备份，请检查文件是否完整、版本是否兼容');
    return;
  }
  if (!navigator.mounted || !identical(browsing, state.browsing)) return;
  final confirmed = await confirmRestore(navigator.overlay!.context, preview);
  if (!confirmed ||
      !navigator.mounted ||
      !identical(browsing, state.browsing)) {
    return;
  }
  if (state.busy || state.syncProgress != null) {
    notify('正在处理本地数据，请稍后再恢复');
    return;
  }
  final ok = await state.importBackupText(text);
  notify(ok ? '已恢复，数据已用本机密钥重新加密' : '恢复失败，请检查存储空间后重试');
}

Future<bool> confirmRestore(BuildContext context, VaultDocument preview) async {
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('从备份恢复？'),
          scrollable: true,
          content: Text(
            '备份中有 ${preview.courses.length} 门课程、${preview.grades.length} 条成绩、'
            '${preview.exams.length} 场考试和 ${preview.calendarEvents.length} 条日程。'
            '\n\n恢复会覆盖本机当前数据和设置。请确认已保留需要的内容。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认恢复'),
            ),
          ],
        ),
      ) ??
      false;
}
