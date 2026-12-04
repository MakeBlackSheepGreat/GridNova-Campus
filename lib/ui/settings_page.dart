/// 设置页：学期锚点、显示偏好、安全与备份。
library;

import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../debug/debug_page.dart';
import '../debug/debug_recorder.dart';
import '../data/vault.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/empty_state.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final sem = state.semester;
    final settings = state.repository?.document.settings ?? const AppSettings();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        // 学业信息
        if (!state.profile.isEmpty) ...[
          const SectionLabel('学籍'),
          _Card(
            children: [
              if (state.profile.name != null) InfoRow(label: '姓名', value: state.profile.name!),
              if (state.profile.studentNo != null) InfoRow(label: '学号', value: state.profile.studentNo!),
              if (state.profile.college != null) InfoRow(label: '学院', value: state.profile.college!),
              if (state.profile.major != null) InfoRow(label: '专业', value: state.profile.major!),
              if (state.profile.className != null) InfoRow(label: '班级', value: state.profile.className!),
            ],
          ),
        ],

        // 学期
        const SectionLabel('学期'),
        _Card(
          children: [
            _Tile(
              icon: Icons.school_outlined,
              title: '当前学期',
              subtitle: sem?.name ?? '未设置',
              onTap: () => _pickSemester(context, state),
            ),
            _Divider(),
            _Tile(
              icon: Icons.event_available_outlined,
              title: '开学日期（第 1 周周一）',
              subtitle: sem == null ? '未设置' : _formatDate(sem.startDate),
              onTap: sem == null ? null : () => _pickStartDate(context, state, sem),
            ),
            _Divider(),
            _Tile(
              icon: Icons.timelapse_rounded,
              title: '学期总周数',
              subtitle: '${sem?.totalWeeks ?? 20} 周',
              onTap: sem == null ? null : () => _pickTotalWeeks(context, state, sem),
            ),
            _Divider(),
            _Tile(
              icon: Icons.today_rounded,
              title: '当前周',
              subtitle: settings.manualWeek != null
                  ? '手动固定为第 ${settings.manualWeek} 周'
                  : '按开学日期自动推算（第 ${state.currentWeek} 周）',
              trailing: settings.manualWeek != null
                  ? TextButton(
                      onPressed: () => state.setManualWeek(null),
                      child: const Text('恢复自动', style: TextStyle(fontSize: 12)),
                    )
                  : null,
            ),
          ],
        ),

        // 显示
        const SectionLabel('显示'),
        _Card(
          children: [
            _SwitchTile(
              icon: Icons.weekend_outlined,
              title: '显示周末',
              subtitle: '课表展示周六、周日两列',
              value: state.showWeekend,
              onChanged: state.toggleWeekend,
            ),
            _Divider(),
            _SwitchTile(
              icon: Icons.view_compact_outlined,
              title: '紧凑密度',
              subtitle: '每个节次占更少高度，一屏看到更多课',
              value: settings.density == 'compact',
              onChanged: (v) => state.updateSettings(
                settings.copyWith(density: v ? 'compact' : 'standard'),
              ),
            ),
          ],
        ),

        // 外观
        const SectionLabel('外观'),
        _Card(
          children: [
            _ThemeModeTile(
              current: state.themeMode,
              onChanged: (m) => state.updateAppearance(themeMode: m),
            ),
            _Divider(),
            _SliderTile(
              icon: Icons.format_size_rounded,
              title: '全局字号',
              subtitle: '影响全应用文字大小',
              value: state.fontScale,
              min: 0.85,
              max: 1.30,
              divisions: 9,
              display: '${(state.fontScale * 100).round()}%',
              onChanged: (v) => state.updateAppearance(fontScale: v),
            ),
            _Divider(),
            _SliderTile(
              icon: Icons.text_fields_rounded,
              title: '课程名字号',
              subtitle: '课表格子里课程名的大小',
              value: state.courseFontSize,
              min: 8,
              max: 16,
              divisions: 16,
              display: state.courseFontSize.toStringAsFixed(1),
              onChanged: (v) => state.updateAppearance(courseFontSize: v),
            ),
            _Divider(),
            _SliderTile(
              icon: Icons.place_outlined,
              title: '地点字号',
              subtitle: '课表格子里地点的大小',
              value: state.locationFontSize,
              min: 7,
              max: 13,
              divisions: 12,
              display: state.locationFontSize.toStringAsFixed(1),
              onChanged: (v) => state.updateAppearance(locationFontSize: v),
            ),
            _Divider(),
            _SwitchTile(
              icon: Icons.location_on_outlined,
              title: '显示上课地点',
              subtitle: '在课表格子里显示教室',
              value: state.showLocation,
              onChanged: (v) => state.updateAppearance(showLocation: v),
            ),
            _Divider(),
            _SliderTile(
              icon: Icons.opacity_rounded,
              title: '课程卡片透明度',
              subtitle: '数值越小卡片越淡',
              value: state.cardOpacity,
              min: 0.3,
              max: 1.0,
              divisions: 14,
              display: state.cardOpacity.toStringAsFixed(2),
              onChanged: (v) => state.updateAppearance(cardOpacity: v),
            ),
          ],
        ),

        // 安全
        const SectionLabel('安全'),
        _Card(
          children: [
            _Tile(
              icon: Icons.lock_clock_outlined,
              title: '自动锁定',
              subtitle: settings.autoLockMinutes <= 0
                  ? '不自动锁定'
                  : '无操作 ${settings.autoLockMinutes} 分钟后锁定',
              onTap: () => _pickAutoLock(context, state, settings),
            ),
            _Divider(),
            _Tile(
              icon: Icons.key_outlined,
              title: '数据密钥',
              subtitle: '由系统密钥库托管，与这台设备绑定，无需输入密码',
              onTap: null,
            ),
            _Divider(),
            _Tile(
              icon: Icons.save_alt_rounded,
              title: '导出备份',
              subtitle: '导出为明文 JSON，请自己妥善保管',
              onTap: () => _exportBackup(context, state),
            ),
            _Divider(),
            _Tile(
              icon: Icons.restore_rounded,
              title: '从备份恢复',
              subtitle: '导入后用本机密钥重新加密',
              onTap: () => _importBackup(context, state),
            ),
            _Divider(),
            _Tile(
              icon: Icons.delete_forever_outlined,
              title: '销毁本地数据',
              subtitle: '删除保险库文件，此操作不可撤销',
              danger: true,
              onTap: () => _destroy(context, state),
            ),
          ],
        ),

        // 调试（仅 debug 版）
        if (kDebugMode) ...[
          const SectionLabel('调试'),
          _Card(
            children: [
              _Tile(
                icon: Icons.bug_report_outlined,
                title: '调试面板',
                subtitle: '导出抓取快照与会话，供 adb 拉取分析',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const DebugPage()),
                ),
              ),
              _Divider(),
              _Tile(
                icon: Icons.folder_open_rounded,
                title: '调试目录',
                subtitle: DebugRecorder.directory?.path ?? '未初始化',
                onTap: null,
              ),
            ],
          ),
        ],
        // 关于
        const SectionLabel('关于'),
        _Card(
          children: [
            _Tile(
              icon: Icons.info_outline_rounded,
              title: 'SWUST Black',
              subtitle: 'v0.1.0 · 完全本地运行',
              onTap: null,
            ),
            _Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Text(
                '这是一款面向西南科技大学的本地课表与校园数据管理工具。\n\n'
                '数据来源是你的教务系统账号，所有内容加密存放在本机，'
                '不上传、不同步云端、不采集任何使用数据。\n\n'
                '因为需要主动连接学校系统，数据存在延迟，请以教务系统原始页面为准。',
                style: AppTheme.caption.copyWith(height: 1.75, fontSize: 11.5),
              ),
            ),
          ],
        ),
      ],
    );
  }

  static String _formatDate(DateTime d) => '${d.year} 年 ${d.month} 月 ${d.day} 日';

  Future<void> _pickSemester(BuildContext context, AppState state) async {
    final semesters = state.semesters;
    if (semesters.isEmpty) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        decoration: BoxDecoration(
          color: AppTheme.surfaceHigh,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 12),
              child: Text('选择学期', style: AppTheme.title.copyWith(fontSize: 16)),
            ),
            ...semesters.map((s) {
              final active = s.id == state.semester?.id;
              return ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                selected: active,
                selectedTileColor: AppTheme.accent.withValues(alpha: 0.1),
                title: Text(s.name, style: AppTheme.body.copyWith(fontSize: 14)),
                subtitle: Text(
                  '第 1 周：${_formatDate(s.startDate)} · 共 ${s.totalWeeks} 周',
                  style: AppTheme.caption.copyWith(fontSize: 11),
                ),
                trailing: active ? Icon(Icons.check_rounded, size: 18, color: AppTheme.accent) : null,
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  await state.setActiveSemester(s.id);
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  Future<void> _pickStartDate(BuildContext context, AppState state, Semester sem) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: sem.startDate,
      firstDate: DateTime(2015),
      lastDate: DateTime(2040),
      helpText: '选择第 1 周周一',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          datePickerTheme: DatePickerThemeData(
            backgroundColor: AppTheme.surfaceHigh,
            surfaceTintColor: Colors.transparent,
          ),
        ),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (picked == null) return;
    // 对齐到当周周一。
    final monday = picked.subtract(Duration(days: picked.weekday - 1));
    await state.updateSemester(sem.copyWith(startDate: DateTime(monday.year, monday.month, monday.day)));
  }

  Future<void> _pickTotalWeeks(BuildContext context, AppState state, Semester sem) async {
    final value = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        decoration: BoxDecoration(
          color: AppTheme.surfaceHigh,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text('学期总周数', style: AppTheme.title.copyWith(fontSize: 16)),
            ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final w in [16, 17, 18, 19, 20, 21, 22, 24])
                  GestureDetector(
                    onTap: () => Navigator.of(sheetContext).pop(w),
                    child: Container(
                      width: 58,
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: w == sem.totalWeeks
                            ? AppTheme.accent.withValues(alpha: 0.18)
                            : AppTheme.surface,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: w == sem.totalWeeks ? AppTheme.accent : AppTheme.outline,
                        ),
                      ),
                      child: Text(
                        '$w',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: w == sem.totalWeeks ? AppTheme.accent : AppTheme.textSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    if (value == null) return;
    await state.updateSemester(sem.copyWith(totalWeeks: value));
  }

  Future<void> _pickAutoLock(BuildContext context, AppState state, AppSettings settings) async {
    final value = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        decoration: BoxDecoration(
          color: AppTheme.surfaceHigh,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in const [(0, '不自动锁定'), (1, '1 分钟'), (5, '5 分钟'), (10, '10 分钟'), (30, '30 分钟')])
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                selected: settings.autoLockMinutes == entry.$1,
                title: Text(entry.$2, style: AppTheme.body.copyWith(fontSize: 14)),
                trailing: settings.autoLockMinutes == entry.$1
                    ? Icon(Icons.check_rounded, size: 18, color: AppTheme.accent)
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(entry.$1),
              ),
          ],
        ),
      ),
    );
    if (value == null) return;
    await state.updateSettings(settings.copyWith(autoLockMinutes: value));
  }

  Future<void> _exportBackup(BuildContext context, AppState state) async {
    final dir = state.dataDir;
    if (dir == null) return;
    final stamp = DateTime.now().toIso8601String().substring(0, 19).replaceAll(':', '-');
    final path = '${dir.path}${Platform.pathSeparator}swust-black-backup-$stamp.json';
    final ok = await state.exportBackup(path);
    if (context.mounted) {
      _toast(context, ok ? '已导出到 $path' : '导出失败');
    }
  }

  Future<void> _importBackup(BuildContext context, AppState state) async {
    final dir = state.dataDir;
    if (dir == null) return;
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'))
        .toList();

    if (files.isEmpty || !context.mounted) {
      _toast(context, '该目录下没有找到 .sbk 备份文件');
      return;
    }

    final chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        constraints: const BoxConstraints(maxHeight: 380),
        decoration: BoxDecoration(
          color: AppTheme.surfaceHigh,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 10),
              child: Text('选择备份文件', style: AppTheme.title.copyWith(fontSize: 16)),
            ),
            ...files.map((f) => ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  leading: const Icon(Icons.description_outlined, size: 18),
                  title: Text(
                    f.uri.pathSegments.last,
                    style: AppTheme.body.copyWith(fontSize: 12.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(f.path),
                )),
          ],
        ),
      ),
    );

    if (chosen == null || !context.mounted) return;
    final done = await state.importBackup(chosen);
    if (context.mounted) {
      _toast(context, done ? '已导入，请用对应主密码解锁' : '导入失败：文件不是有效保险库');
    }
  }

  Future<void> _destroy(BuildContext context, AppState state) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('销毁本地数据？', style: TextStyle(fontSize: 17)),
        content: const Text(
          '这会删除保险库文件及其备份，所有课表、成绩与账号配置都会消失，无法恢复。',
          style: TextStyle(fontSize: 13, height: 1.6),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('确认销毁', style: TextStyle(color: AppTheme.danger)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await state.destroyVault();
      if (context.mounted) {
        _toast(context, '本地数据已销毁');
      }
    }
  }

  static void _toast(BuildContext context, String message) {
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 3)));
  }
}

// ─────────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Divider(height: 1, indent: 16, endIndent: 16, color: AppTheme.outline);
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.trailing,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 18, color: danger ? AppTheme.danger : AppTheme.textSecondary),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTheme.body.copyWith(
                      fontSize: 14,
                      color: danger ? AppTheme.danger : AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: AppTheme.caption.copyWith(fontSize: 11, color: AppTheme.textTertiary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            ?trailing,
            if (onTap != null && trailing == null)
              Icon(Icons.chevron_right_rounded, size: 18, color: AppTheme.textTertiary),
          ],
        ),
      ),
    );
  }
}

class _SwitchTile extends StatelessWidget {
  const _SwitchTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppTheme.textSecondary),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTheme.body.copyWith(fontSize: 14)),
                  const SizedBox(height: 3),
                  Text(subtitle, style: AppTheme.caption.copyWith(fontSize: 11, color: AppTheme.textTertiary)),
                ],
              ),
            ),
            Switch.adaptive(
              value: value,
              activeThumbColor: AppTheme.accent,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}

/// 主题模式选择（深色 / 浅色 / 跟随系统）。
class _ThemeModeTile extends StatelessWidget {
  const _ThemeModeTile({required this.current, required this.onChanged});

  final String current;
  final ValueChanged<String> onChanged;

  static const _options = [
    ('dark', '深色', Icons.dark_mode_outlined),
    ('light', '浅色', Icons.light_mode_outlined),
    ('system', '跟随系统', Icons.brightness_auto_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.palette_outlined, size: 18, color: AppTheme.textSecondary),
              const SizedBox(width: 12),
              Text('主题模式', style: AppTheme.body.copyWith(fontSize: 14)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final (value, label, icon) in _options) ...[
                Expanded(
                  child: GestureDetector(
                    onTap: () => onChanged(value),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: current == value
                            ? AppTheme.accent.withValues(alpha: 0.14)
                            : AppTheme.surfaceHigh,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: current == value ? AppTheme.accent : AppTheme.outline,
                        ),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            icon,
                            size: 17,
                            color: current == value ? AppTheme.accent : AppTheme.textTertiary,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: current == value ? FontWeight.w600 : FontWeight.w400,
                              color: current == value ? AppTheme.accent : AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (value != _options.last.$1) const SizedBox(width: 8),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// 带数值显示的滑块行。
class _SliderTile extends StatelessWidget {
  const _SliderTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.display,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String display;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppTheme.textSecondary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTheme.body.copyWith(fontSize: 14)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: AppTheme.caption.copyWith(fontSize: 11)),
                  ],
                ),
              ),
              Text(
                display,
                style: AppTheme.body.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.accent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}