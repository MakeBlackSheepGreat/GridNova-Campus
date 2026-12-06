/// 综合页：公开数据与常用入口。
///
/// 原来这一格是「数据源」，但它本质是配置页，和「设置」同类。
/// 数据源已移到设置页的二级页面，这里改放不需要登录就能看的内容：
/// 校历、校园地图、常用链接。
///
/// 这些内容即使没登录、没同步也能用，所以不依赖 AppState 的业务数据。
library;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/swust_time.dart';
import 'breakpoints.dart';
import '../data/innovation_classes.dart';
import 'calendar_page.dart';
import 'innovation_classes_page.dart';
import 'theme.dart';

/// 学校官网上的常用链接。
///
/// [intranet] 表示必须连校园网或开 aTrust 才能访问——
/// 这类页面在校外打不开，界面上要明确标出来，
/// 否则用户会以为是应用的问题。
const List<({
  String title,
  String subtitle,
  IconData icon,
  String url,
  bool intranet,
})> _campusLinks = [
  (
    title: '校历',
    subtitle: '每学期的开学日与教学周安排',
    icon: Icons.calendar_month_outlined,
    url: 'https://www.swust.edu.cn/11130/list.htm',
    intranet: false,
  ),
  (
    title: '校园地图',
    subtitle: '查看校区分布与楼栋位置',
    icon: Icons.map_outlined,
    url: 'https://gis.swust.edu.cn/',
    intranet: false,
  ),
  (
    title: '新教务系统',
    subtitle: '正方 jwglxt · 课表 / 成绩 / 考试',
    icon: Icons.school_outlined,
    url: 'https://jwxt.swust.edu.cn/',
    intranet: true,
  ),
  (
    title: '老教务系统',
    subtitle: '矩阵教务 · 成绩与学籍',
    icon: Icons.history_edu_outlined,
    url: 'https://matrix.dean.swust.edu.cn/acadmicManager/',
    intranet: true,
  ),
  (
    title: '实验教务系统',
    subtitle: '正方 AEXP · 实验课表',
    icon: Icons.science_outlined,
    url: 'https://sjjx.dean.swust.edu.cn/aexp/',
    intranet: true,
  ),
  (
    title: '一站式服务大厅',
    subtitle: '各类校内办事入口',
    icon: Icons.apps_outlined,
    url: 'https://soa.swust.edu.cn/',
    intranet: true,
  ),
];

class CampusHubPage extends StatelessWidget {
  const CampusHubPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      // 底部要避开浮动底栏。
      padding: EdgeInsets.fromLTRB(Breakpoint.of(context).pagePadding, 8,
          Breakpoint.of(context).pagePadding, bottomNavPadding(context)),
      children: [
        // 醒目提示：这些入口大多需要校园网或 aTrust。
        //
        // 用户反馈「点了打不开，不知道要先连 aTrust」——
        // 之前只有每一条后面的小标签，顶部没有整体说明。
        const _AtrustBanner(),
        const SizedBox(height: 18),
        const _SectionLabel('交叉培养创新实践班'),
        _InnovationEntry(),
        const SizedBox(height: 20),
        const _SectionLabel('校历'),
        _CalendarCard(),
        const SizedBox(height: 8),
        // 点开看月历与放假安排
        _CalendarEntry(),
        const SizedBox(height: 20),
        const _SectionLabel('常用入口'),
        _Card(
          children: [
            for (var i = 0; i < _campusLinks.length; i++) ...[
              if (i > 0) const _Divider(),
              _LinkTile(link: _campusLinks[i]),
            ],
          ],
        ),
        const SizedBox(height: 20),
        _Note(),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        text,
        style: AppTheme.caption.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
          color: AppTheme.textTertiary,
        ),
      ),
    );
  }
}

/// 内置校历表：列出已知学期的开学日与周数。
class _CalendarCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // 按学年倒序，最近的排前面
    final entries = swustCalendar.entries.toList()
      ..sort((a, b) => b.key.compareTo(a.key));

    if (entries.isEmpty) {
      return _Card(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              '暂无校历数据',
              style: AppTheme.caption.copyWith(color: AppTheme.textTertiary),
            ),
          ),
        ],
      );
    }

    return _Card(
      children: [
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) const _Divider(),
          _TermRow(id: entries[i].key, info: entries[i].value),
        ],
      ],
    );
  }
}

class _TermRow extends StatelessWidget {
  const _TermRow({required this.id, required this.info});

  final String id;
  final ({int year, int month, int day, int weeks}) info;

  @override
  Widget build(BuildContext context) {
    final start = DateTime(info.year, info.month, info.day);
    final end = start.add(Duration(days: info.weeks * 7 - 1));
    // 当前是否处于这个学期
    final now = DateTime.now();
    final isCurrent = !now.isBefore(start) && !now.isAfter(end);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.calendar_today_rounded,
            size: 17,
            color: isCurrent ? AppTheme.accent : AppTheme.textTertiary,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        _termName(id),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.body.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (isCurrent) ...[
                      const SizedBox(width: 7),
                      Container(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: AppTheme.accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '当前',
                          style: AppTheme.caption.copyWith(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.accent,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${_fmt(start)} 开学 · 共 ${info.weeks} 周 · '
                  '${_fmt(end)} 结束',
                  style: AppTheme.caption.copyWith(
                    fontSize: 10.5,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _termName(String id) {
    final m = RegExp(r'(\d{4})-(\d{4})-(\d)').firstMatch(id);
    if (m == null) return id;
    final idx = int.tryParse(m.group(3)!) ?? 1;
    return '${m.group(1)}-${m.group(2)}学年'
        '${idx == 1 ? '第一' : idx == 2 ? '第二' : '第三'}学期';
  }

  static String _fmt(DateTime d) => '${d.year} 年 ${d.month} 月 ${d.day} 日';
}

class _LinkTile extends StatelessWidget {
  const _LinkTile({required this.link});

  final ({
    String title,
    String subtitle,
    IconData icon,
    String url,
    bool intranet,
  }) link;

  Future<void> _open(BuildContext context) async {
    final uri = Uri.parse(link.url);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        _toast(context, '打不开浏览器，链接：${link.url}');
      }
    } catch (_) {
      if (context.mounted) _toast(context, '链接：${link.url}');
    }
  }

  static void _toast(BuildContext context, String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _open(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
        child: Row(
          children: [
            Icon(link.icon, size: 19, color: AppTheme.textSecondary),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          link.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body.copyWith(fontSize: 14),
                        ),
                      ),
                      if (link.intranet) ...[
                        const SizedBox(width: 6),
                        _IntranetTag(),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    link.subtitle,
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.open_in_new_rounded,
              size: 15,
              color: AppTheme.textTertiary.withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 16, color: AppTheme.textTertiary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '这里的内容都是公开信息，不需要登录。'
              '校历数据内置在应用里，离线也能看。',
              style: AppTheme.caption.copyWith(
                fontSize: 11,
                height: 1.65,
                color: AppTheme.textTertiary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(children: children),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 0.5,
      indent: 16,
      endIndent: 16,
      color: AppTheme.outline,
    );
  }
}

/// 「需校园网 / aTrust」标签。
///
/// 教务、实验、一站式大厅都部署在内网，校外打不开。
/// 不标出来的话用户会以为是应用坏了。
class _IntranetTag extends StatelessWidget {
  const _IntranetTag();

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: c.withValues(alpha: AppTheme.isDark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: c.withValues(alpha: 0.4)),
      ),
      child: Text(
        '需校园网 / aTrust',
        style: AppTheme.caption.copyWith(
          fontSize: 8.5,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: c,
        ),
      ),
    );
  }
}

/// 顶部提示条：说明这些入口需要校园网或 aTrust。
class _AtrustBanner extends StatelessWidget {
  const _AtrustBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppTheme.warning.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppTheme.warning.withValues(alpha: 0.32)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.wifi_off_rounded, size: 17, color: AppTheme.warning),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '以下入口需先连接校园网或 aTrust',
                  style: AppTheme.caption.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.warning,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '在校外时先打开学校的 aTrust VPN 客户端登录，'
                  '再点下面的链接。校园网内可直接访问。',
                  style: AppTheme.caption.copyWith(
                    fontSize: 10.5,
                    height: 1.55,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 创新实践班入口（综合页）。
class _InnovationEntry extends StatelessWidget {
  const _InnovationEntry();

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => showInnovationClassesPage(context),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(15, 13, 13, 13),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.outline),
        ),
        child: Row(
          children: [
            Icon(Icons.groups_2_outlined, size: 20, color: AppTheme.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '2026 年创新实践班',
                    style: AppTheme.body.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${kInnovationClasses.length} 个班 · 负责人、师资、培养模式',
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded,
                size: 20, color: AppTheme.textTertiary),
          ],
        ),
      ),
    );
  }
}

/// 校历详情入口。
class _CalendarEntry extends StatelessWidget {
  const _CalendarEntry();

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => showCalendarPage(context),
      borderRadius: BorderRadius.circular(13),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: AppTheme.outline),
        ),
        child: Row(
          children: [
            Icon(Icons.event_note_outlined, size: 17, color: AppTheme.accent),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '查看完整校历',
                    style: AppTheme.body.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '月历 · 放假安排 · 我的日程',
                    style: AppTheme.caption.copyWith(
                      fontSize: 10,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded,
                size: 18, color: AppTheme.textTertiary),
          ],
        ),
      ),
    );
  }
}
