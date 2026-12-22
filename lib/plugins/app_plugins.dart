/// 格新校园的生产插件主干树与插件装配层。
///
/// 主干只持有内核与槽位；外观/更新/调试的实际贡献由 modules/ 装配。
/// 抓取调试默认隐藏，需要时可通过 appPlugins.setEnabled(...) 打开。
library;

import 'modules/appearance_plugin.dart';
import 'modules/debug_plugin.dart';
import 'modules/study_organizer_plugin.dart';
import 'modules/swust_legacy/swust_legacy_plugin.dart';
import 'modules/timetable_plugin.dart';
import 'modules/update_plugin.dart';
import 'plugin_kernel.dart';

/// 调试面板 / 抓取快照落盘的插件 id。
const String fetchCapturePluginId = 'debug.fetchCapture';

/// 调试版里「抓取信息」默认也关闭，避免默认把抓取到的页面与会话写到明文目录。
const Map<String, bool> _defaultOverrides = {
  '$fetchCapturePluginId.enabled': false,
};

/// 已在设置或导航中承接真实贡献的节点；插件管理页只展示这些节点，避免无效开关。
const Set<String> implementedPluginIds = {
  'timetable',
  'swustLegacy',
  'studyOrganizer',
  'appearance',
  'update',
  'studyOrganizer.reminder',
  'appearance.theme',
  'appearance.glass',
  'appearance.motion',
  'appearance.fontScale',
  'appearance.interaction',
};

/// 应用级插件内核（单例）。
final PluginKernel appPlugins = PluginKernel(
  roots: [
    gridModule(
      timetablePluginId,
      '课表',
      functionType: PluginFunctionType.page,
      category: PluginCategory.learning,
      group: '学习',
      description: '课表网格、节次时钟与课程卡片',
      install: installTimetablePlugin,
    ),
    gridModule(
      'debug',
      '调试',
      functionType: PluginFunctionType.developer,
      category: PluginCategory.development,
      group: '开发',
      description: '仅调试构建可见的开发工具',
      children: [
        gridFeature(
          fetchCapturePluginId,
          '抓取信息',
          functionType: PluginFunctionType.developer,
          category: PluginCategory.development,
          description: '调试面板：把抓取快照与会话导出，供 adb 拉取分析',
          install: installDebugPlugin,
        ),
        gridFeature(
          'debug.fetchCapture.directory',
          '调试目录',
          functionType: PluginFunctionType.developer,
          category: PluginCategory.development,
          requires: [fetchCapturePluginId],
          description: '把调试录制目录地址显示在设置页',
        ),
      ],
    ),
    gridModule(
      swustLegacyPluginId,
      '西南科技大学校本工具（临时内置）',
      functionType: PluginFunctionType.settings,
      category: PluginCategory.academics,
      group: '学习',
      description: '测试期临时内置的校本兼容功能：本地成绩分析；后续随插件运行时外置',
      install: installSwustLegacyPlugin,
    ),
    gridModule(
      'studyOrganizer',
      '学习组织',
      functionType: PluginFunctionType.settings,
      category: PluginCategory.learning,
      group: '学习',
      description: '通用提醒设置入口',
      children: [
        gridFeature(
          studyReminderPluginId,
          '提醒',
          functionType: PluginFunctionType.settings,
          category: PluginCategory.learning,
          description: '上课、考试、日程提醒入口',
          install: installStudyOrganizerPlugin,
        ),
      ],
    ),
    gridModule(
      'appearance',
      '外观与交互',
      functionType: PluginFunctionType.settings,
      category: PluginCategory.appearance,
      group: '外观',
      description: '主题、字号、动效与玻璃效果',
      children: [
        gridFeature(
          'appearance.theme',
          '主题与配色',
          functionType: PluginFunctionType.settings,
          category: PluginCategory.appearance,
          description: '主题模式、配色方案与自定义主题',
          install: installAppearancePlugin,
        ),
        gridFeature(
          'appearance.fontScale',
          '字号缩放',
          functionType: PluginFunctionType.settings,
          category: PluginCategory.appearance,
          description: '全局字号与布局缩放',
          install: installAppearancePlugin,
        ),
        gridFeature(
          'appearance.motion',
          '动效',
          functionType: PluginFunctionType.settings,
          category: PluginCategory.appearance,
          description: '页面转场与动画速度',
          install: installAppearancePlugin,
        ),
        gridFeature(
          'appearance.glass',
          '玻璃效果',
          functionType: PluginFunctionType.settings,
          category: PluginCategory.appearance,
          description: '毛玻璃与透明度',
          install: installAppearancePlugin,
        ),
        gridFeature(
          'appearance.interaction',
          '手势与触感',
          functionType: PluginFunctionType.settings,
          category: PluginCategory.appearance,
          description: '长按菜单、下拉刷新与触感反馈',
          install: installAppearancePlugin,
        ),
        gridFeature(
          'appearance.immersive',
          '沉浸式模式',
          functionType: PluginFunctionType.settings,
          category: PluginCategory.appearance,
          description: '隐藏系统栏与底栏的沉浸浏览',
        ),
      ],
    ),
    gridModule(
      'browser',
      '内置浏览器',
      functionType: PluginFunctionType.integration,
      category: PluginCategory.tools,
      group: '工具',
      description: '基于 WebView 的极简内置浏览器',
      options: [
        toggle('allowJs', '启用 JavaScript', defaultValue: true),
        toggle('incognitoDefault', '默认无痕模式', defaultValue: false),
        toggle('desktopMode', '桌面版网站', defaultValue: false, risky: true),
      ],
      children: [
        gridFeature(
          'browser.home',
          '极简主页',
          functionType: PluginFunctionType.page,
          category: PluginCategory.tools,
          requires: ['browser'],
          description: '收藏入口与搜索框',
        ),
        gridFeature(
          'browser.tabs',
          '多标签页',
          functionType: PluginFunctionType.page,
          category: PluginCategory.tools,
          requires: ['browser'],
          description: '多标签切换与关闭',
        ),
        gridFeature(
          'browser.history',
          '历史与书签',
          functionType: PluginFunctionType.page,
          category: PluginCategory.tools,
          requires: ['browser'],
          description: '浏览历史与书签',
        ),
        gridFeature(
          'browser.downloads',
          '下载管理',
          functionType: PluginFunctionType.page,
          category: PluginCategory.tools,
          requires: ['browser'],
          description: '下载任务列表',
        ),
        gridFeature(
          'browser.reader',
          '阅读模式',
          functionType: PluginFunctionType.page,
          category: PluginCategory.tools,
          requires: ['browser'],
          description: '正文提取与沉浸阅读',
        ),
        gridFeature(
          'browser.blocker',
          '广告与元素拦截',
          functionType: PluginFunctionType.page,
          category: PluginCategory.tools,
          requires: ['browser'],
          description: '广告拦截规则与元素隐藏',
        ),
      ],
      install: (i) => i.contribute(Slots.settingsSection, 'browser.settings'),
    ),
    gridModule(
      'update',
      '应用更新',
      functionType: PluginFunctionType.automation,
      category: PluginCategory.system,
      group: '系统',
      description: '检查、下载与安装新版本',
      options: [toggle('autoCheck', '启动时自动检查更新', defaultValue: true)],
      children: [
        gridFeature(
          'update.source',
          '更新源',
          functionType: PluginFunctionType.integration,
          category: PluginCategory.system,
          requires: ['update'],
          description: 'AtomGit / GitHub 更新源探测与切换',
        ),
        gridFeature(
          'update.install',
          '安装更新包',
          functionType: PluginFunctionType.automation,
          category: PluginCategory.system,
          requires: ['update'],
          description: '下载校验并调用系统安装',
        ),
      ],
      install: installUpdatePlugin,
    ),
  ],
  defaults: _defaultOverrides,
);

/// 抓取信息相关入口是否可见 / 录制器是否启用。
bool get fetchCaptureEnabled => appPlugins.isEnabled(fetchCapturePluginId);

/// 打开或关闭抓取信息功能（开发者选项 / 后续设置页开关调用）。
Future<void> setFetchCaptureEnabled(bool value) =>
    appPlugins.setEnabled(fetchCapturePluginId, value);
