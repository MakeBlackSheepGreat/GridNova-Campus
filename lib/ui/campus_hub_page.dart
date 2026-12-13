/// 综合页：公开数据与常用入口。
///
/// 原来这一格是「数据源」，但它本质是配置页，和「设置」同类。
/// 数据源已移到设置页的二级页面，这里改放不需要登录就能看的内容：
/// 校历、校园地图、常用链接。
///
/// 这些内容即使没登录、没同步也能用，所以不依赖 AppState 的业务数据。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'breakpoints.dart';
import '../data/innovation_classes.dart';
import '../school/school.dart';
import 'calendar_page.dart';
import 'innovation_classes_page.dart';
import 'state/app_state.dart';
import 'theme.dart';

/// 学校官网上的常用链接。
///
/// [intranet] 表示必须连校园网或开 aTrust 才能访问——
/// 这类页面在校外打不开，界面上要明确标出来，
/// 否则用户会以为是应用的问题。
const List<
  ({String title, String subtitle, IconData icon, String url, bool intranet})
>
_campusLinks = [
  // 这里原本还有一条「校历」，指向学校官网的校历页。
  //
  // 但上面已经有一个「查看完整校历」的内置入口，两者在同一个分组里
  // 上下紧挨着，用户看到的是两个「校历」，点进去一个在应用内、一个
  // 跳到浏览器。删掉外链这条，内置的覆盖了同样的信息且能交互。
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
    // 实用信息全部来自学校档案——换学校时这里一行都不用改，
    // 只要新的 SchoolProfile 填了 contacts / shuttles / facilities。
    final school = context.select<AppState, SchoolProfile>(
      (state) => state.school,
    );
    return ListView(
      // 顶部要避开悬浮的玻璃顶栏（extendBodyBehindAppBar 让 body 从
      // 屏幕最顶上开始），底部要避开浮动底栏。
      padding: EdgeInsets.fromLTRB(
        Breakpoint.of(context).pagePadding,
        topBarInset(context) + 8,
        Breakpoint.of(context).pagePadding,
        bottomNavPadding(context),
      ),
      children: [
        // 醒目提示：这些入口大多需要校园网或 aTrust。
        //
        // 用户反馈「点了打不开，不知道要先连 aTrust」——
        // 之前只有每一条后面的小标签，顶部没有整体说明。
        const _AtrustBanner(),
        const SizedBox(height: 18),

        // 三个组，按「用来做什么」分，不再按内容类型分。
        //
        // 原来六段平铺：交叉班 / 校历 / 班车 / 电话 / 生活服务 / 常用入口。
        // 分类维度是混的——「校历」是一种内容，「常用入口」是一种功能，
        // 而里面装的四个东西全是教务系统。真正的核心（教务系统）被塞在
        // 最后一组叫「常用入口」，用户得滚到底才找得到。
        //
        // 现在：学习（校历 + 教务）→ 特色培养 → 校园生活。
        const _SectionLabel('学习', icon: Icons.school_outlined),
        // 学期的开学日、周数、月历、放假安排、我的日程都在校历页里，
        // 这里只留一个入口——之前在这儿又列一遍学期表，日期还不能点，
        // 用户看不出来能进详情。
        _CalendarEntry(),
        const SizedBox(height: 10),
        // 教务系统本来就属于「学习」，从原来的「常用入口」提上来。
        _Card(
          children: [
            for (var i = 0; i < _campusLinks.length; i++) ...[
              if (i > 0) const _Divider(),
              _LinkTile(link: _campusLinks[i]),
            ],
          ],
        ),

        const SizedBox(height: 22),
        const _SectionLabel('特色培养', icon: Icons.auto_awesome_outlined),
        _InnovationEntry(),

        const SizedBox(height: 22),
        const _SectionLabel('校园生活', icon: Icons.location_on_outlined),
        _ShuttleCard(lines: school.shuttles),
        const SizedBox(height: 10),
        _ContactCard(contacts: school.contacts),
        const SizedBox(height: 10),
        _FacilityCard(facilities: school.facilities),

        const SizedBox(height: 20),
        _Note(),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {this.icon});
  final String text;

  /// 分组图标，让三组在滚动时一眼能分开。
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: AppTheme.textTertiary),
            const SizedBox(width: 6),
          ],
          Text(
            text,
            style: AppTheme.caption.copyWith(
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color: AppTheme.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _LinkTile extends StatelessWidget {
  const _LinkTile({required this.link});

  final ({
    String title,
    String subtitle,
    IconData icon,
    String url,
    bool intranet,
  })
  link;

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
          Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: AppTheme.textTertiary,
          ),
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

/// 校园班车时刻。
///
/// 班次多（单程七八班），全部铺开会把综合页拉得很长，所以默认只显示
/// 首末班，点开看全部。
/// 一行的临时提示。几个卡片都要用，抽成顶层函数。
void _say(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

class _ShuttleCard extends StatelessWidget {
  const _ShuttleCard({required this.lines});

  final List<ShuttleLine> lines;

  @override
  Widget build(BuildContext context) {
    if (lines.isEmpty) return const SizedBox.shrink();
    return _Card(
      children: [
        for (var i = 0; i < lines.length; i++) ...[
          if (i > 0) const _Divider(),
          _ShuttleRow(line: lines[i]),
        ],
      ],
    );
  }
}

class _ShuttleRow extends StatelessWidget {
  const _ShuttleRow({required this.line});

  final ShuttleLine line;

  void _showAll(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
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
            Text(
              '${line.from} → ${line.to}',
              style: AppTheme.title.copyWith(fontSize: 15),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in line.times)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.accent.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: AppTheme.accent.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Text(
                      t,
                      style: AppTheme.body.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.accent,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ),
            if (line.note.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                line.note,
                style: AppTheme.caption.copyWith(
                  fontSize: 11,
                  height: 1.6,
                  color: AppTheme.textTertiary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final first = line.times.isEmpty ? '' : line.times.first;
    final last = line.times.isEmpty ? '' : line.times.last;
    return InkWell(
      onTap: () => _showAll(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
        child: Row(
          children: [
            Icon(
              Icons.directions_bus_outlined,
              size: 19,
              color: AppTheme.textSecondary,
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${line.from} → ${line.to}',
                    // 校区名较长（「西山校区（子云路）」），
                    // 单行必然截断，给两行。
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.body.copyWith(fontSize: 13.5, height: 1.3),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '首班 $first · 末班 $last · 共 ${line.times.length} 班',
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.expand_more_rounded,
              size: 18,
              color: AppTheme.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}

/// 常用电话。点了直接拨号。
class _ContactCard extends StatelessWidget {
  const _ContactCard({required this.contacts});

  final List<CampusContact> contacts;

  @override
  Widget build(BuildContext context) {
    if (contacts.isEmpty) return const SizedBox.shrink();
    return _Card(
      children: [
        for (var i = 0; i < contacts.length; i++) ...[
          if (i > 0) const _Divider(),
          _ContactRow(contact: contacts[i]),
        ],
      ],
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.contact});

  final CampusContact contact;

  Future<void> _dial(BuildContext context) async {
    final uri = Uri.parse('tel:${contact.phone}');
    try {
      final ok = await launchUrl(uri);
      if (!ok && context.mounted) {
        _say(context, '拨号失败，号码：${contact.phone}');
      }
    } catch (_) {
      if (context.mounted) _say(context, '号码：${contact.phone}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tint = contact.emergency ? AppTheme.danger : AppTheme.accent;
    return InkWell(
      onTap: () => _dial(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
        child: Row(
          children: [
            Icon(
              contact.emergency
                  ? Icons.local_hospital_outlined
                  : Icons.call_outlined,
              size: 19,
              color: contact.emergency
                  ? AppTheme.danger
                  : AppTheme.textSecondary,
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    contact.name,
                    style: AppTheme.body.copyWith(fontSize: 14),
                  ),
                  if (contact.note.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      contact.note,
                      style: AppTheme.caption.copyWith(
                        fontSize: 10.5,
                        color: AppTheme.textTertiary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Text(
              contact.phone,
              style: AppTheme.caption.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: tint,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 生活服务：图书馆、食堂、场馆这类「知道就好」的信息。
class _FacilityCard extends StatelessWidget {
  const _FacilityCard({required this.facilities});

  final List<CampusFacility> facilities;

  @override
  Widget build(BuildContext context) {
    if (facilities.isEmpty) return const SizedBox.shrink();
    return _Card(
      children: [
        for (var i = 0; i < facilities.length; i++) ...[
          if (i > 0) const _Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      facilities[i].name,
                      style: AppTheme.body.copyWith(fontSize: 14),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        facilities[i].detail,
                        maxLines: 2,
                        style: AppTheme.caption.copyWith(
                          fontSize: 11,
                          color: AppTheme.accent,
                        ),
                      ),
                    ),
                  ],
                ),
                if (facilities[i].note.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    facilities[i].note,
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      height: 1.5,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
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
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppTheme.textTertiary,
            ),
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
