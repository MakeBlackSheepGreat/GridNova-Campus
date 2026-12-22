# P3 检查点：外观、更新、调试插件设置贡献迁移

- 日期：2026-12-22
- 状态：**P3 进行中（第一批检查点）**；P3 未结项，长期目标保持 active。
- 范围：设置页首个业务域插件化切片：外观四个子功能入口、更新设置入口与自动检查策略、调试设置分组。课表、学业、综合、抓取、同步、日程、既有助手等尚未迁移。
- 数据：无真实账号或真实保险库参与；自动化只用默认/合成 AppState 与测试保险库。

## 1. 实现内容

| 内容 | 位置 | 结果 |
| --- | --- | --- |
| 类型化设置贡献协议 | `lib/plugins/ui_contracts.dart` | `SettingsEntryContribution`（分区+顺序+构建器）、`SettingsSectionContribution`（完整分组） |
| 内核槽位 | `lib/plugins/plugin_kernel.dart` | 新增 `Slots.settingsEntry`；沿用 `Slots.settingsSection`，字符串占位不会被类型化宿主误渲染 |
| 共享设置控件 | `lib/ui/widgets/settings_kit.dart` | 抽离 `SettingsCard/SettingsDivider/SettingsTile/SettingsFontScaleRow` 给宿主与插件共用 |
| 槽位宿主组件 | `lib/ui/widgets/plugin_slots.dart` | `PluginSettingsEntries` 按 section 过滤、order/id 稳定排序并监听 `appPlugins`；`PluginSettingsSections` 渲染完整分组 |
| 外观插件 | `lib/plugins/modules/appearance_plugin.dart` | 主题、动效、液态玻璃、全局字号各自由对应子功能自己的 `install` 贡献；关闭子功能撤销自己的条目，关闭父级撤销全部外观贡献 |
| 更新插件 | `lib/plugins/modules/update_plugin.dart`、`lib/plugins/contracts/update_contracts.dart` | 贡献「检查更新」状态入口；注册 `update.autoCheckAllowed` 命令回答自身 `autoCheck` 选项，AppState 不再读取更新插件的内部 isEnabled/option，停用或关闭选项时宿主得到明确结果 |
| 调试插件 | `lib/plugins/modules/debug_plugin.dart` | 抓取调试启用且为 debug 构建时贡献「调试工具」分组，面板与目录同卡；默认关闭时不贡献，运行期撤销 |
| 设置页解耦 | `lib/ui/settings_page.dart` | 删除外观/更新/调试的硬编码条目与相关页面、控制器导入；仅调用 `PluginSettingsEntries/PluginSettingsSections`。未迁移的手势、学业、AI、数据管理与关于项仍由宿主渲染 |

### 使用/启停规则

- 外观四个条目由对应子插件安装，贡献归属与撤销粒度正确；`appearance.glass` 关闭后玻璃入口消失，其他外观条目及更新入口仍可用。
- 更新设置入口归属更新大插件，关闭 `update` 即撤销入口和自动检查策略命令；`update.autoCheck` 用户覆盖在停用后保留，重启后随 P2 保险库设置恢复。
- 调试抓取仍由 `_defaultOverrides` 默认关闭；生产 release 即使误开也不贡献调试分组（`kDebugMode` 检查）。
- 宿主渲染器监听 `appPlugins`，无需重启页面即可响应贡献变化；现有 AppState 订阅仍驱动外观状态副标题更新。

## 2. 验证

### 新增 P3 测试

`test/plugin_settings_migration_test.dart` **5/5 通过**：

1. 生产树槽位显式包含四个 appearance 贡献与 update 入口，默认不暴露 debug 完整分组；关闭子功能、父级、更新、启用/关闭调试后贡献集合符合预期。
2. Widget 测试实际渲染设置页：三个插件的入口可见、同一分组仍共用 GlassCard；运行期关闭玻璃/更新/调试后对应 UI 即时消失，其他入口保持；重新开启调试出现完整分组。
3. 宽度矩阵 WidgetTester：紧凑 360×800、三折叠竖屏等效 744×1061、三折叠展开大屏 1062×677；入口均存在、可滚动到「检查更新」、无异常/溢出。此测试只覆盖设置页的布局软件证据，不是最终模拟器验收。
4. 更新策略命令：默认 true，选项关闭后 false，停用插件后命令不可调用，重新启用保留选项覆盖；源码检查 AppState 不再直接读取更新插件内部选项。
5. 源码解耦检查：设置页不再包含外观/更新/调试页面导入、主题/玻璃/动效/更新助手函数、`fetchCaptureEnabled` 或 `DebugRecorder`。

### 相关既有回归

- `test/ui_feedback_test.dart`：设置页在 320 宽下资料边距、全局字号与手势同卡、培养方案与提醒同卡等既有断言通过。
- `test/plugin_vault_flags_test.dart`：外观子功能开关覆盖写入保险库、重启恢复、保存失败回滚仍通过。
- `test/plugin_kernel_test.dart` 与 `test/plugin_kernel_p2_test.dart`：内核新旧契约继续通过；新增插件模块装配没有破坏依赖、生命周期或贡献撤销。
- 相关静态分析（`lib/plugins`、设置页、状态层、设置控件、槽位组件、迁移测试）无问题；全量 `flutter analyze --no-pub` 仅有既有的 `lib/ui/campus_hub_page.dart:216` `onReorder` 弃用 info。
- 全量回归：`flutter test --no-pub --reporter expanded --timeout 30s`，**576 条中 572 通过、4 失败**。4 条仍是 P2 已归类的既有失败（`app_test.dart` 三条欢迎页旧文案期望、`notification_page_status_test.dart` 一条 Material 断言），失败集合与 P2 相同；新增 5 条 P3 测试全部通过。全量日志在本地忽略目录 `build/p3_full_test.log`。

## 3. 未完成与边界

- **P3 仍有多项未迁出**：课表、成绩/考试/培养方案、综合页、手机号登录与信息抓取、日程提醒与系统日历、同步备份、培养/规划、既有 AI 助手、MCP、平台小组件等仍在宿主/原模块；不得把本检查点当作 P3 完成。
- **外观只完成设置入口与贡献归属**：主题/动效/玻璃的渲染与偏好读写仍在宿主 AppState/theme；关闭外观子功能当前撤销入口，玻璃视觉链路尚未整体迁移到插件，沉浸模式也尚未迁出。
- **更新只完成入口与自动检查策略**：下载、校验、安装、更新源实现仍位于既有的 `lib/update/` 与 `lib/ui/update_page.dart`；后续需将它们归入更新大插件内部并通过宿主契约访问。
- **业务模型/仓储尚未抽为共享领域层**：AppState 仍是聚合门面，插件当前通过 Provider 读取状态；后续迁移需定义只读查询与命令契约，避免让插件依赖宿主私有实现。
- **未覆盖真实发布/鸿蒙 UI 双形态**：WidgetTester 宽度矩阵不等价于鸿蒙模拟器；三折叠外屏/展开大屏最终逐页验收仍归 P11。平板镜像按用户 2026-12-22 确认由三折叠展开大屏替代，不再是前置。

## 追加迁移：扩展功能（AI 工具 / MCP 服务）入口（2026-12-22）

- 新增 lib/plugins/modules/assistant_tools_plugin.dart：生产树新增根模块 assistantTools 与子特性 assistantTools.ai、assistantTools.mcp，默认启用；各通过类型化 SettingsEntryContribution 贡献设置入口，section 为 assistantTools，顺序 10/20。
- lib/ui/settings_page.dart 删除 AiSettingsPage、McpHost、showMcpPage 与旧页面 imports；“扩展功能”标题仍由宿主分组，卡片只消费 PluginSettingsEntries(section: 'assistantTools')。旧用户没有 pluginFlags 时新插件采用默认启用，入口与原行为一致，不丢旧设置。
- 仅迁移入口贡献：规则助手/MCP 页面、状态、MCP 服务生命周期与权限仍留宿主，停用插件撤入口但不等于业务完全卸载。P3 继续 active。
- test/plugin_settings_migration_test.dart 新增交互用例：默认 AI 工具与 MCP 同卡；停用 assistantTools.mcp 后仅 MCP 消失、AI 保留；停用根模块后两项都撤下。并扩充源码解耦断言，禁止设置页再直接引用 AI/MCP 页面/宿主。设置贡献/导航/保险库定向回归 10/10 通过、定向分析干净；全量结果见本轮汇总。
- 真机验证（2026-12-22）：迁移后重新构建 HAP 成功（Hvigor 19.2s、162,314,875 字节），保留数据安装到 127.0.0.1:5555 后启动进入设置并上滑；“扩展功能”卡片实际显示 AI 工具与 MCP 服务两行及原副标题，未出现缺项或崩溃。截图 build/verification/gridnova_assistant_contributions.jpeg。此前升级兼容测试留下的合成课程仍保留，说明本轮迁移未丢旧数据。真实启停插件仅由 Widget 测试验证，真机只读核对默认启用呈现。

## 追加迁移：学习组织（培养方案 / 提醒）入口（2026-12-22）

- 新增 lib/plugins/modules/study_organizer_plugin.dart：生产树根模块 studyOrganizer 与子特性 studyOrganizer.plan、studyOrganizer.reminder 默认启用；通过类型化 SettingsEntryContribution 贡献“培养方案”“提醒”入口，section 为 studyOrganizer，顺序 10/20，共用“课表与通知”卡片。培养方案副标题逻辑随入口移动，仍使用 AppState.pdfPlan / pdfPlanIssue；提醒状态与点击仍走既有 AppState 和通知页面。
- lib/ui/settings_page.dart 移除 PlanPage、showNotificationPage、plan_page.dart、notification_page.dart 及私有 _planSubtitle 引用，卡片只消费 PluginSettingsEntries(section: 'studyOrganizer')。旧用户没有 pluginFlags 时新插件默认启用，与原入口一致，不丢旧设置。
- test/plugin_settings_migration_test.dart 新增交互测试：默认两项同卡显示；停用 studyOrganizer.reminder 只撤提醒；停用根模块后两项均撤下。源码解耦断言新增旧页面/函数引用必须消失。设置贡献/导航/保险库定向回归 11/11 通过、定向分析干净；全量结果见交付汇总。
- 仍只迁移入口/外壳；培养方案解析、提醒计划、系统排程与通知权限业务仍在宿主，P3 继续 active。
- 最新构建：学习组织迁移后 Hvigor 18.9s 成功生成 162,317,523 字节调试 HAP；全量 637/637、全项目 analyze No issues found、diff 检查通过。新 HAP 尚未安装到模拟器，真机界面呈现仍待下一轮核对；设备侧的升级兼容数据保持上一版。
- 真机验证补齐（2026-12-22 06:43）：将 162,317,523 字节新 HAP 保留数据安装到 127.0.0.1:5555，启动后课表仍显示升级兼容测试课程 UpgradeCompatTest；进入设置并上滑，“课表与通知”卡片实际由贡献显示培养方案（全量同步时从教务系统获取 PDF）与提醒（未开启），下方 AI 工具/MCP 仍正常。截图 build/verification/gridnova_study_migration_home.jpeg 与 gridnova_study_organizer_contributions.jpeg。只读核对默认启用的界面呈现，未点击培养方案或提醒；启停撤入口仍由 Widget 测试验证。

## 追加迁移：手势与触感并入外观插件（2026-12-22）

- appearance 插件树新增默认启用特性 appearance.interaction，由 installAppearancePlugin 分发并贡献 SettingsEntryContribution（section appearance、order 50），使用 SettingsTile 显示手势与触感及触感反馈状态，点击仍打开既有交互页。
- lib/ui/settings_page.dart 移除 showInteractionPage/interaction_page.dart；外观与交互整张卡片现在只由 PluginSettingsEntries(section: 'appearance') 渲染（主题/玻璃质感/动效/全局字号/手势与触感），不再混入宿主硬编码 tile。
- 迁移测试更新期望顺序与源码解耦断言，并在实际渲染用例中停用 appearance.interaction 后确认“手势与触感”即时消失、“全局字号”保留。设置贡献/导航/保险库定向回归 11/11 通过、分析无问题；全量结果见交付汇总。
- 交互页内部状态、触感设置与手势业务仍在宿主；停用撤入口及设置项，不等于交互行为已迁入插件。P3 继续 active。
- 真机验证（2026-12-22 06:56）：构建当前最新调试 HAP（19.4s、162,317,539 字节）并保留数据安装到 127.0.0.1:5555 后启动。截图显示旧合成课程仍在；进入设置后，外观与交互卡片实际依次渲染主题、玻璃质感、动效、全局字号滑杆、手势与触感，卡片内无空隙/重复分隔；下方培养方案、提醒贡献也正常。证据 build/verification/gridnova_r32_home.jpeg 与 gridnova_r32_settings.jpeg。真机仅只读核对默认呈现，未点击交互项或改开关。

## 应用内插件管理页（2026-12-22）

- 新增 lib/ui/plugin_manager_page.dart，设置→关于与反馈新增宿主系统入口“插件管理”。页面只展示 app_plugins.dart 的 implementedPluginIds 中已承接实际贡献的模块/子特性，明确提示迁移中的业务仍由宿主执行、停用只撤入口或页面。开关调用 appPlugins.setEnabled，继续写保险库 pluginFlags；根模块停用时子开关置灰。
- plugin_manager_page_test 2 条：管理页模块/默认状态/迁移提示渲染；从真实 SettingsPage 点击入口导航到 PluginManagerPage。开关 UI 回调未纳入 widget 交互测试（fake async 下异步内核写入测试会挂起），底层启停/持久化由 P2 内核、plugin_settings_migration、plugin_vault_flags 测试覆盖。全量 Flutter 649/649 通过（重跑排除一次 plan_pdf 资源性超时）。
- 真机（2026-12-22 07:28–07:32）：当前 HAP 162,327,947 字节构建成功（Hvigor 25.6s），保留数据安装到 127.0.0.1:5555；启动后旧合成课程仍在，设置底部实际显示“插件管理”入口；点击后实际进入管理页，可见课表/学业/综合页/学习组织（培养方案、提醒）/AI 与扩展工具（AI 工具等）及默认启用开关，页面提示清晰，无溢出。截图 build/verification/gridnova_r41_settings_bottom2.jpeg 与 gridnova_r41_plugin_manager.jpeg。真机只读查看，未拨动任何开关。
- 真机启停交互与恢复（2026-12-22 07:40–07:42，未签名 release AOT 包）：在插件管理页实际点击“综合页”根开关，开关即时变灰关闭（gridnova_r45_hub_disabled.jpeg）；返回后设置页仍可操作，但左侧主导航只剩课表、成绩、设置，“综合”tab 按贡献规则撤下（gridnova_r45_hub_nav_removed.jpeg）。再次进入插件管理将“综合页”重新启用，开关恢复打开（gridnova_r45_hub_restored.jpeg）；force-stop 并重新启动后，综合导航恢复、合成课程 UpgradeCompatTest 仍在（gridnova_r45_restart_restored.jpeg）。验证了真实 UI → appPlugins.setEnabled → 保险库覆盖写入 → 重启读取的完整路径；设备最终恢复综合页启用，仅多了一条显式 true 用户覆盖，不影响默认行为。
- 运行时补充（2026-12-22）：插件管理页 AppBar 在有 flagOverrides 时提供“恢复默认”。点击先确认，说明只清除插件启停/选项覆盖与设置入口排序，不删课程、成绩、插件业务数据或其他设置；确认后调用 appPlugins.resetOverrides（写空覆盖、增量生命周期、通知 UI），失败保留原状态并 SnackBar。按钮由 appPlugins 监听即时启用/禁用。本轮未构建安装新 HAP；恢复默认交互需后续真机复验。
- 恢复默认真机闭环（2026-12-22 07:47–07:50）：重建 release AOT 包 43,856,327 字节成功（Hvigor 48.5s），保留数据安装到 release 设备；插件管理页确实显示可用的“恢复默认”（gridnova_r47_manager_reset_available.jpeg）。点击后出现确认框，文案明确只清插件覆盖不删课程/成绩/数据（gridnova_r47_reset_confirm.jpeg）。确认后按钮立即置灰，因为 flagOverrides 已清空，所有模块按默认启用（gridnova_r47_reset_done.jpeg）。force-stop 并重启后课表仍显示 UpgradeCompatTest，综合tab恢复且课程数据保留（gridnova_r47_after_reset_restart.jpeg）。设备最终无用户插件覆盖，行为全部默认。
