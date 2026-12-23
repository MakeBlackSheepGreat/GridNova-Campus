/// 西南科技大学校本工具（测试期临时内置兼容包）。
///
/// 该模块从插件仓库归档源码恢复，先提供真实可执行的本地成绩分析；
/// 后续会随其余归档功能一起迁回独立插件，主干只为当前测试临时装配。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../ui/breakpoints.dart';
import '../../../ui/state/app_state.dart';
import '../../../ui/theme.dart';
import '../../../ui/widgets/empty_state.dart';
import '../../../ui/widgets/settings_kit.dart';
import '../../plugin_kernel.dart';
import '../../ui_contracts.dart';
import 'swust_agent_actions.dart';
import 'swust_calendar_page.dart';
import 'swust_campus_services_page.dart';
import 'swust_credit_page.dart';
import 'swust_grade_analytics_page.dart';
import 'swust_records_page.dart';

const String swustLegacyPluginId = 'swustLegacy';

/// 兼容插件提供的主导航：成绩与学业。
class SwustAcademicsTab extends StatelessWidget {
  const SwustAcademicsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return ListView(
      padding: EdgeInsets.fromLTRB(
        Breakpoint.of(context).pagePadding,
        topBarInset(context) + 2,
        Breakpoint.of(context).pagePadding,
        bottomNavPadding(context),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 8, 6, 4),
          child: Text('成绩', style: AppTheme.titleLarge),
        ),
        const SectionLabel('学业数据'),
        SettingsCard(
          children: [
            SettingsTile(
              icon: Icons.receipt_long_outlined,
              title: '成绩与考试',
              subtitle:
                  '已保存 ${state.grades.length} 条成绩 · ${state.exams.length} 场考试',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SwustRecordsPage(),
                ),
              ),
            ),
            const SettingsDivider(),
            SettingsTile(
              icon: Icons.insights_rounded,
              title: '学业分析',
              subtitle: '加权平均分、绩点、学期趋势与成绩分布',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SwustGradeAnalyticsPage(),
                ),
              ),
            ),
            const SettingsDivider(),
            SettingsTile(
              icon: Icons.fact_check_outlined,
              title: '学分进度',
              subtitle: '培养计划总览、通识要求与学期进度',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SwustCreditPage(),
                ),
              ),
            ),
          ],
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(8, 12, 8, 0),
          child: Text(
            '以上为本地已保存数据；账号抓取与教务同步仍由独立的实验式数据源插件提供。',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.55,
              color: Color(0xFF748099),
            ),
          ),
        ),
      ],
    );
  }
}

/// 兼容插件提供的主导航：综合校园服务。
class SwustHubTab extends StatelessWidget {
  const SwustHubTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        Breakpoint.of(context).pagePadding,
        topBarInset(context) + 2,
        Breakpoint.of(context).pagePadding,
        bottomNavPadding(context),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 8, 6, 4),
          child: Text('综合', style: AppTheme.titleLarge),
        ),
        const SectionLabel('校园服务'),
        SettingsCard(
          children: [
            SettingsTile(
              icon: Icons.store_mall_directory_outlined,
              title: '校园入口与实用信息',
              subtitle: '常用系统入口、联系电话、校车时刻与校园设施',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SwustCampusServicesPage(),
                ),
              ),
            ),
            const SettingsDivider(),
            SettingsTile(
              icon: Icons.calendar_month_outlined,
              title: '校历与放假',
              subtitle: '校历、节假日安排与官网校历检查',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SwustCalendarPage(),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

void installSwustLegacyPlugin(PluginInstaller i) {
  if (i.pluginId != swustLegacyPluginId) return;
  for (final action in swustLegacyAgentActions) {
    i.contribute(Slots.aiTool, action);
  }
  i.contribute(
    Slots.navTab,
    NavTabContribution(
      id: 'academics',
      label: '成绩',
      icon: Icons.school_outlined,
      activeIcon: Icons.school_rounded,
      order: 20,
      showAppBar: false,
      useTopSafeArea: true,
      builder: (_) => const SwustAcademicsTab(),
    ),
  );
  i.contribute(
    Slots.navTab,
    NavTabContribution(
      id: 'hub',
      label: '综合',
      icon: Icons.widgets_outlined,
      activeIcon: Icons.widgets_rounded,
      order: 25,
      showAppBar: false,
      useTopSafeArea: true,
      builder: (_) => const SwustHubTab(),
    ),
  );
  i.contribute(
    Slots.settingsSection,
    SettingsSectionContribution(
      id: swustLegacyPluginId,
      order: 35,
      builder: (context) {
        final count = context.select((AppState s) => s.grades.length);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SectionLabel('西南科技大学校本工具'),
            SettingsCard(
              children: [
                SettingsTile(
                  icon: Icons.insights_rounded,
                  title: '学业分析（本地）',
                  subtitle: count == 0
                      ? '本地成绩统计 · 暂无成绩数据'
                      : '本地成绩统计 · 已有 $count 条成绩记录',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SwustGradeAnalyticsPage(),
                    ),
                  ),
                ),
                const SettingsDivider(),
                SettingsTile(
                  icon: Icons.fact_check_outlined,
                  title: '学分进度（本地）',
                  subtitle: '培养计划总览、通识要求与学期进度',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SwustCreditPage(),
                    ),
                  ),
                ),
                const SettingsDivider(),
                SettingsTile(
                  icon: Icons.receipt_long_outlined,
                  title: '成绩与考试（本地）',
                  subtitle: '查看本机已保存的成绩清单与考试安排',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SwustRecordsPage(),
                    ),
                  ),
                ),
                const SettingsDivider(),
                SettingsTile(
                  icon: Icons.store_mall_directory_outlined,
                  title: '校园服务与实用信息',
                  subtitle: '常用入口、联系电话、校车时刻与设施',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SwustCampusServicesPage(),
                    ),
                  ),
                ),
                const SettingsDivider(),
                SettingsTile(
                  icon: Icons.calendar_month_outlined,
                  title: '校历与放假（本地）',
                  subtitle: '内置校历/节假日与官网校历检查',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SwustCalendarPage(),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}
