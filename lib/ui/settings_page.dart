/// 设置页：学期锚点、显示偏好、安全与备份。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'state/app_state.dart';
import 'breakpoints.dart';
import '../core/app_version.dart';
import 'about_page.dart';
import 'data_management_page.dart';
import 'agent_workbench_page.dart';
import 'plugin_manager_page.dart';
import 'plugin_store_page.dart';
import 'theme.dart';
import 'widgets/glass.dart';
import 'widgets/installed_plugin_entries.dart';
import 'widgets/plugin_slots.dart';
import 'widgets/settings_kit.dart' show SettingsIconBadge;
import 'widgets/schedule_history_section.dart';
import 'widgets/empty_state.dart';

part 'settings_widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    context.select((AppState s) => (s.settings, s.profile, s.openCount));
    return ListView(
      // 顶部要避开悬浮的玻璃顶栏（extendBodyBehindAppBar 让 body 从
      // 屏幕最顶上开始），底部要避开浮动底栏。
      padding: EdgeInsets.fromLTRB(
        Breakpoint.of(context).pagePadding,
        topBarInset(context) + 2,
        Breakpoint.of(context).pagePadding,
        bottomNavPadding(context),
      ),
      children: [
        const SectionLabel('插件'),
        _Card(
          children: [
            _Tile(
              icon: Icons.storefront_outlined,
              title: '插件商店',
              subtitle: '浏览可选第三方插件 · 功能、权限与隐私声明',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const PluginStorePage(),
                ),
              ),
            ),
            _Divider(),
            _Tile(
              icon: Icons.extension_outlined,
              title: '插件管理',
              subtitle: '查看并启停已接入的内置模块与设置入口',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const PluginManagerPage(),
                ),
              ),
            ),
          ],
        ),

        const InstalledPluginEntries(),

        const SectionLabel('AI 助手'),
        _Card(
          children: [
            _Tile(
              icon: Icons.auto_awesome_outlined,
              title: 'AI 助手（实验）',
              subtitle: 'BYOK 模型 · 受控校园动作与声明式插件创作',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AgentWorkbenchPage(),
                ),
              ),
            ),
          ],
        ),

        const ScheduleHistorySection(),

        // 默认纯核心只展示通用个人能力；扩展入口由第三方插件提供。

        // 学期配置（当前学期/开学日期/总周数/当前周）已移到
        // 课表页设置里——它直接决定课表怎么排，和课表是一体的。

        // ── 外观：只放「看起来什么样」────────────────────
        //
        // 之前这一张卡片塞了六项：主题、交互、AI 工具、点空白处沉浸、
        // 通知、全局字号。后四项跟「外观」没关系，混在一起导致找一个
        // 开关得先猜它归哪类。
        //
        // 现在按性质拆开：外观只管视觉，交互/通知/AI 各归各位。
        //
        // 分组名下面的所有条目共用一个卡片（用分隔线切开）。之前「全局字号」
        // 和「手势与触感」是两张卡片、中间没有间距，贴成一条缝。
        const SectionLabel('外观与交互'),
        _Card(children: [const PluginSettingsEntries(section: 'appearance')]),

        // ── 学习组织：提醒入口由插件贡献 ──
        const SectionLabel('课表与通知'),
        _Card(
          children: [const PluginSettingsEntries(section: 'studyOrganizer')],
        ),

        // 安全与备份收拢到独立二级页，设置首页只保留单一入口。
        const SectionLabel('数据管理'),
        _Card(
          children: [
            _Tile(
              icon: Icons.folder_copy_outlined,
              title: '数据与备份',
              subtitle: '课表导入导出 · 数据密钥 · 备份恢复 · 加密迁移 · 销毁数据',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const DataManagementPage(),
                ),
              ),
            ),
          ],
        ),

        // 调试（仅 debug 版；抓取信息由插件开关控制，默认隐藏）
        // 完整设置分组由插件贡献，宿主不判断具体业务 id。
        const PluginSettingsSections(),

        // 关于聚合到二级页，设置页只保留一个入口，避免长列表占满页面。
        const SectionLabel('关于'),
        _Card(
          children: [
            _Tile(
              icon: Icons.info_outline_rounded,
              title: '格新校园',
              subtitle: '关于、版本、更新、开源许可与作者 · ${AppVersion.display}',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const AboutPage()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
      ],
    );
  }
}
