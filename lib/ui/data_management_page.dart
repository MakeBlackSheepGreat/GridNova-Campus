/// 数据管理二级页：课表导入导出、密钥说明、备份、迁移与销毁。
library;

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/builtin_electives.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/glass.dart';
import 'widgets/restore_backup.dart';
import 'widgets/settings_kit.dart';
import 'widgets/theme_page_kit.dart';
import 'widgets/timetable_transfer.dart';

class DataManagementPage extends StatelessWidget {
  const DataManagementPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    return ThemePageScaffold(
      title: '数据管理',
      body: ThemePageListView(
        children: [
          const ThemePageSectionLabel('校本内置数据'),
          const ThemePageCard(children: [_BuiltInDataTile()]),
          const ThemePageSectionLabel('本机数据'),
          ThemePageCard(
            children: [
              SettingsTile(
                icon: Icons.swap_horiz_rounded,
                title: '课表导入与导出',
                subtitle: '与系统日历交换 .ics 文件',
                onTap: () => showTimetableTransfer(context),
              ),
              const SettingsDivider(),
              const SettingsTile(
                icon: Icons.key_outlined,
                title: '数据密钥',
                subtitle: '由系统密钥库托管，与这台设备绑定，无法导出',
              ),
            ],
          ),
          const ThemePageSectionLabel('备份与迁移'),
          ThemePageCard(
            children: [
              SettingsTile(
                icon: Icons.save_alt_rounded,
                title: '导出备份',
                subtitle: '导出为明文 JSON，请自己妥善保管',
                onTap: () => _exportBackup(context, state),
              ),
              const SettingsDivider(),
              SettingsTile(
                icon: Icons.enhanced_encryption_outlined,
                title: '加密跨设备迁移',
                subtitle: '口令保护迁移包，不包含登录会话',
                onTap: () => _showMigrationMenu(context, state),
              ),
              const SettingsDivider(),
              SettingsTile(
                icon: Icons.restore_rounded,
                title: '从备份恢复',
                subtitle: '导入后用本机密钥重新加密',
                onTap: () => restoreBackup(context, state),
              ),
            ],
          ),
          const ThemePageSectionLabel('危险操作'),
          ThemePageCard(
            children: [
              SettingsTile(
                icon: Icons.delete_forever_outlined,
                title: '销毁本地数据',
                subtitle: '删除保险库、插件数据与本地密钥，此操作不可撤销',
                danger: true,
                onTap: () => _destroy(context, state),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
            child: Text(
              '备份与迁移文件只在本机读写，请妥善保管导出的明文备份。',
              style: AppTheme.caption.copyWith(
                fontSize: 12.5,
                height: 1.45,
                color: AppTheme.textSecondary.withValues(alpha: 0.78),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _exportBackup(BuildContext context, AppState state) async {
    final text = state.exportBackupText();
    if (text == null) {
      if (context.mounted) _toast(context, '保险库未解锁，无法导出');
      return;
    }
    final stamp = DateTime.now()
        .toIso8601String()
        .substring(0, 19)
        .replaceAll(':', '-');
    final name = 'gridnova-campus-backup-$stamp.json';
    final saved = await FilePicker.saveFile(
      fileName: name,
      bytes: utf8.encode(text),
      mimeType: 'application/json',
      dialogTitle: '保存备份',
    );
    if (saved == null) return;
    if (context.mounted) _toast(context, '已导出 $name');
  }

  Future<void> _showMigrationMenu(BuildContext context, AppState state) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => GlassSheet(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.lock_outline),
              title: const Text('创建加密迁移包'),
              onTap: () => Navigator.pop(context, 'export'),
            ),
            ListTile(
              leading: const Icon(Icons.lock_open_outlined),
              title: const Text('恢复加密迁移包'),
              onTap: () => Navigator.pop(context, 'import'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    if (action == 'export') await _exportMigration(context, state);
    if (action == 'import' && context.mounted) {
      await _importMigration(context, state);
    }
  }

  Future<String?> _migrationPassword(
    BuildContext context, {
    required bool confirm,
  }) async {
    final password = TextEditingController();
    final repeated = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(confirm ? '设置迁移口令' : '输入迁移口令'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: password,
              obscureText: true,
              decoration: const InputDecoration(labelText: '至少 12 个字符'),
            ),
            if (confirm)
              TextField(
                controller: repeated,
                obscureText: true,
                decoration: const InputDecoration(labelText: '再次输入口令'),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final value = password.text;
              if (value.length < 12 || (confirm && value != repeated.text)) {
                _toast(
                  context,
                  value.length < 12 ? '迁移口令至少需要 12 个字符' : '两次输入的口令不一致',
                );
                return;
              }
              Navigator.pop(context, value);
            },
            child: const Text('继续'),
          ),
        ],
      ),
    );
    password.dispose();
    repeated.dispose();
    return result;
  }

  Future<void> _exportMigration(BuildContext context, AppState state) async {
    final password = await _migrationPassword(context, confirm: true);
    if (password == null || !context.mounted) return;
    final bytes = await state.exportMigrationBytes(password);
    if (!context.mounted) return;
    if (bytes == null) {
      _toast(context, '无法读取保险库');
      return;
    }
    final stamp = DateTime.now()
        .toIso8601String()
        .substring(0, 19)
        .replaceAll(':', '-');
    final name = 'gridnova-campus-migration-$stamp.sblk';
    final path = await FilePicker.saveFile(
      fileName: name,
      bytes: bytes,
      mimeType: 'application/octet-stream',
      dialogTitle: '保存加密迁移包',
    );
    if (path != null && context.mounted) _toast(context, '已保存加密迁移包 $name');
  }

  Future<void> _importMigration(BuildContext context, AppState state) async {
    final selected = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['sblk'],
    );
    if (selected.isEmpty || !context.mounted) return;
    final bytes = await selected.single.readAsBytes();
    if (!context.mounted) return;
    if (bytes.isEmpty) {
      _toast(context, '读取迁移包失败');
      return;
    }
    final password = await _migrationPassword(context, confirm: false);
    if (password == null || !context.mounted) return;
    final preview = await state.previewMigrationBytes(bytes, password);
    if (!context.mounted) return;
    if (preview == null) {
      _toast(context, '口令错误、文件损坏或迁移包格式不受支持');
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认恢复迁移数据'),
        content: Text(
          '将覆盖本机课表与学业数据。迁移包不含登录凭据，当前设备账号会保留。'
          '\n${preview.semesters.length} 个学期 · ${preview.courses.length} 门课程 · '
          '${preview.grades.length} 条成绩 · ${preview.exams.length} 场考试 · '
          '${preview.calendarEvents.length} 条日程',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认覆盖'),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    final imported = await state.importMigrationBytes(bytes, password);
    if (context.mounted) {
      _toast(context, imported ? '迁移数据已恢复' : '恢复失败，本机数据保持不变');
    }
  }

  Future<void> _destroy(BuildContext context, AppState state) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('销毁本地数据？', style: TextStyle(fontSize: 17)),
        content: const Text(
          '这会删除保险库及其备份、插件安装与状态、插件登录会话、后台任务记录、'
          'AI 密钥与聊天记录，无法恢复。',
          style: TextStyle(fontSize: 13, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('确认销毁', style: TextStyle(color: AppTheme.danger)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      final result = await state.destroyVault();
      if (context.mounted) {
        _toast(
          context,
          result.complete ? '本地数据已销毁' : '部分数据未能清除：${result.failureSummary}',
        );
      }
    }
  }

  static void _toast(BuildContext context, String message) {
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
      );
  }
}
/// 「校本内置数据」：随包内置、只读的历史数据（来自选课系统的美育标识等）。
///
/// 美育属性只在选课期可见，教务其他入口都没有，所以抓下来随包发布；
/// 这里给用户一个可见入口，说明数据口径与抓取时间。
class _BuiltInDataTile extends StatefulWidget {
  const _BuiltInDataTile();

  @override
  State<_BuiltInDataTile> createState() => _BuiltInDataTileState();
}

class _BuiltInDataTileState extends State<_BuiltInDataTile> {
  BuiltinElectiveDataset? _dataset;
  var _loaded = false;

  @override
  void initState() {
    super.initState();
    BuiltinElectives.load().then((value) {
      if (!mounted) return;
      setState(() {
        _dataset = value;
        _loaded = true;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final dataset = _dataset;
    final subtitle = !_loaded
        ? '读取中…'
        : dataset == null
        ? '未随包提供'
        : '${dataset.term} · 素质选修 ${dataset.electiveCourses.length} 门（美育 '
              '${dataset.aestheticCourses.length}）· 体育项目 ${dataset.peCourses.length} 门 '
              '/ 共 ${dataset.classSectionCount} 个教学班';
    return SettingsTile(
      icon: Icons.menu_book_outlined,
      title: '校本素质选修课（含美育）',
      subtitle: subtitle,
      onTap: dataset == null ? null : () => _showCourses(context, dataset),
    );
  }

  void _showCourses(BuildContext context, BuiltinElectiveDataset dataset) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text(
                '${dataset.term} · ${dataset.round}',
                style: AppTheme.title,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                dataset.note,
                style: AppTheme.caption,
              ),
            ),
            if (dataset.electiveCourses.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 4),
                child: Text('素质选修课'),
              ),
              for (final course in dataset.electiveCourses)
                _BuiltInCourseTile(course: course),
            ],
            if (dataset.peCourses.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 12, 20, 4),
                child: Text('体育项目'),
              ),
              for (final course in dataset.peCourses)
                _BuiltInCourseTile(course: course),
            ],
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
/// 一门内置课程（可展开看教学班）。
class _BuiltInCourseTile extends StatelessWidget {
  const _BuiltInCourseTile({required this.course});

  final BuiltinElectiveCourse course;

  @override
  Widget build(BuildContext context) {
    final first = course.classes.isEmpty ? null : course.classes.first;
    final detail = [
      course.code,
      if (course.credit != null) '${course.credit} 学分',
      if (course.attribute.isNotEmpty) course.attribute,
      if (first != null && first.teachers.isNotEmpty) first.teachers,
      if (first != null && first.time.isNotEmpty) first.time,
      if (first != null && first.place.isNotEmpty) first.place,
      if (course.classes.length > 1) '共 ${course.classes.length} 个教学班',
    ].join(' · ');
    return ListTile(
      dense: true,
      title: Text(course.name),
      subtitle: Text(detail),
      trailing: course.isAesthetic
          ? const Chip(
              label: Text('美育'),
              visualDensity: VisualDensity.compact,
            )
          : null,
    );
  }
}

