# P3 检查点：课表、学业、综合页的主导航与页面贡献迁移

- 日期：2026-12-22
- 状态：**P3 进行中（第二个检查点）**；P3 未结项，长期目标 active。
- 范围：主壳导航与页面壳贡献；把课表、成绩/考试、综合页从 `HomePage` 硬编码页面改为插件提供的导航贡献。内部业务算法、状态和同步仍沿用现有实现，后续检查点继续搬迁。
- 数据：仅临时保险库、内存密钥与默认/合成状态；未连接真实教务或采集个人数据。

## 1. 实现

| 内容 | 位置 | 结果 |
| --- | --- | --- |
| 导航贡献协议 | `lib/plugins/ui_contracts.dart` | 新增 `NavTabContribution`：稳定 id、label、图标、order、页面 builder、是否显示宿主顶栏、是否使用顶栏安全区、动态标题 builder |
| 课表插件 | `lib/plugins/modules/timetable_plugin.dart` | `timetable` 大插件贡献 `timetable` 导航页，label 课表，order 10，无宿主顶栏并使用顶部安全区 |
| 学业插件 | `lib/plugins/modules/academics_plugin.dart` | `academics` 大插件贡献成绩页，order 20，动态标题按浏览分段显示成绩/考试 |
| 综合页插件 | `lib/plugins/modules/hub_plugin.dart` | `hub` 大插件贡献综合页，order 30 |
| 生产插件树 | `lib/plugins/app_plugins.dart` | 注册 timetable / academics / hub 三个大插件 root，默认全部启用，导航贡献归属对应插件；停用即撤销页面贡献 |
| 主壳动态导航 | `lib/ui/home_page.dart` | 删除对 `TimetablePage`、`GradesPage`、`CampusHubPage` 的直接 import 与固定页面列表；按 `Slots.navTab` 类型化贡献构建 IndexedStack、底栏与侧栏；设置页作为宿主保留标签放在末位；监听 appPlugins 变更即时重排 |
| 标题与顶栏 | `lib/ui/home_page.dart` | 删除硬编码 tabId 标题分支；由贡献的 showAppBar/useTopSafeArea/headerBuilder 决定顶栏和安全区，宿主只负责玻璃样式 |
| 稳定导航 id | `lib/ui/state/browsing_state.dart`、`lib/ui/widgets/home_intent.dart` | BrowsingState 增加 tabId；兼容旧 tab 整数，直接写 tab 时清除旧 id 按默认顺序解析；HomePageIntent 增加 goToTabId 持久导航；grade/exam/timetable 的设置跳转改用 `goToTabId(kSettingsTabId)` |
| 深链与 widget 入口 | `lib/main.dart` | /campus、/timetable 深链同时设置 tab 与稳定 tabId；旧整数入口继续可用 |
| 停用后的回退 | `HomePage._resolveTabIndex` | 当前插件页被停用时回退首个可用页；设置壳永不被业务插件关闭；旧版本启用的 tab 顺序仍 0 课表 / 1 成绩 / 2 综合 / 3 设置 |

## 2. 验证

新增 `test/plugin_navigation_migration_test.dart` **2/2 通过**：

1. 生产导航槽位按 order 为 timetable / academics / hub；设置不来自插件槽位。停用 hub 或 timetable 时只撤销对应页面贡献，设置及其他插件不受影响。
2. WidgetTester 挂载真实 HomePage + 临时保险库：
   - 默认 IndexedStack 子页类型依次 `TimetablePage, GradesPage, CampusHubPage, SettingsPage`，稳定 key 为 plugin-tab-*；4 个底栏标签可见；
   - 点击「成绩」「综合」后 index 与 tabId、legacy tab 同步更新；
   - 停用 hub 后当前页回退 timetable，页面列表即时移除综合页且底栏不再显示综合；重开 hub 恢复；
   - 停用 timetable 后页面列表为 Grades/Hub/Settings，当前稳定 id 回退 academics；
   - `HomePageIntent.goToTabId('settings')` 在课表隐藏、设置索引从 3 变 2 后仍能正确跳到设置；
   - 展开大屏等效宽度 1062×677 下出现 NavigationRail，底栏形态切换为侧栏，无溢出异常。

相关回归：

- `test/app_test.dart` 中「无关通知不重建应用与主导航」通过，验证原性能不变量保留；其余三条既有欢迎页失败集合不变。
- `test/schedule_regression_test.dart`、`test/ui_feedback_test.dart`、`test/plugin_settings_migration_test.dart`、`test/plugin_vault_flags_test.dart` 全部通过。
- 导航、设置、P1/P2 内核相关定向 `flutter analyze --no-pub` 无问题；全量分析仍仅既有 `campus_hub_page.dart:216 onReorder` info。
- 全量回归：**578 条中 574 通过、4 失败**；失败集合与 P2、P3 设置检查点相同（app_test 旧欢迎文案 3 条 + 通知页 Material 断言 1 条）。新增 2 条导航测试全部通过；本地日志在 `build/p3_nav_full_test.log`。

## 3. 尚未完成 / 后续

- 课表、学业、综合的**页面文件仍在 `lib/ui/`**，当前仅完成拥有者与主壳贡献层迁移；其内部数据查询、算法、同步触发、状态写入仍在 `AppState` 与现有模块，没有变成插件私有服务。因此停用页面插件只撤销页面与导航贡献，后台同步/状态仍可能运行，尚未达到“关闭业务大插件后对应全部行为停用”的最终 P3 目标。
- 设置的其余分组（手势交互、培养方案、提醒、AI、MCP、数据管理、关于等）仍由宿主硬编码；AI 精灵球入口仍由 HomePage 控制。它们属于后续 P3 检查点。
- 手势与触感仍暂留在外观同卡，待交互大插件迁移；外观业务内部搬迁、更新下载安装内部搬迁、共享领域服务抽取仍未完成。
- 本检查点未重新构建/安装鸿蒙 HAP；宽度和侧栏切换为 WidgetTester 证据，最终三折叠外屏/展开大屏实机验收仍归 P11。
