# 插件安装确认、同步保存与状态反馈验收（2026-12-24）

> 版本说明：本记录分两层。〈当前结论〉为本日后续切片完成后的有效状态；〈首轮检查点〉保留早先交付与验证上下文，其中“停用/回滚清理授权”“非 sourceSync 仍逐次确认”等结论已被后续切片替换，不再代表当前实现。

## 当前结论（2026-12-24 后续切片）

- **授权复用与失效**：同一插件、发布者、来源与权限/源快照不变时，停用再启用和同范围回滚复用安装授权；停用仍通过 `PluginStoreService.revision` 触发运行会话清理。权限、来源、发布者变化清理旧范围授权；显式撤回（`PluginStoreService.revokeConsent`）与卸载清除授权并通知宿主清理会话；AI 安装不传 `permissionsConfirmed`，保持独立确认。
- **真实触发来源**：`DeclarativePage` 定义 `DeclarativeActionSource {user, onLoad, onTick, followUp}` 并提供 `onActionWithSource`（兼容旧 `onAction`）。来源由宿主调用点决定，不从插件页面数据或 seed 读取；`ExternalPluginPage` 将明确按钮/表单动作视为 `user`，`onLoad`/`onTick` 分别标记真实来源，仅用户明确触发登录后的同步链标记 `followUp`，其他动作成功后的 `onLoad` 自动刷新仍按 `onLoad` 只读处理。
- **写回边界**：`user` 明确点击的普通写回在有效授权、`data.write`、dryRun 预览与事务保护通过后直接提交，不再弹“确认写回同步结果？”；旧弹窗代码已删除。`onLoad`/`onTick`/`followUp` 的非 `sourceSync` 写回返回 `WRITEBACK_AUTOMATIC_DENIED`；`sourceSync` 绑定 `onLoad`/`onTick` 时在进入编排前拦截，同名显式点击仍按 `user` 执行。其他成功动作后的 `onLoad` 自动刷新不进入 `sourceSync` 写回组、不提交普通写回、不弹出覆盖性错误，也不覆盖用户成功结果及 `StatusLabel/Tone`；仅用户明确触发的登录→同步链保留 `sourceSync` 自动编排。
- **保留的安全边界**：`HostBroker` 按能力与精确 HTTPS origins 拦截越权；`data.write` 校验、dryRun 预览、来源隔离、空结果失败、事务戳/账号戳保护、显式撤回、卸载清理和 AI 独立确认均保留。Cookie 导出/恢复/过期判断统一使用指定时钟，默认仍为真实当前时间。
- **当前验证**：`test/declarative_components_test.dart`、`test/source_sync_flow_test.dart`、`test/declarative_page_sync_writeback_test.dart`、`test/plugin_action_consent_test.dart` 共 53 条通过；`test/io_session_network_transport_test.dart`、`test/plugin_session_persistence_test.dart` 共 11 条通过；最终相关 13 个测试文件合并回归 91 条全部通过，`dart format --set-exit-if-changed` 与 `dart analyze` 无问题。定向测试使用 `build` 下独立 TEMP 并已清理。本轮未做模拟器/真机复验。

## 范围与边界（首轮历史检查点）

- 目标：普通页面/用户主动同步在已安装启用并经商店校验、权限与源已展示确认的插件范围内不再二次询问；用户主动的 `sourceSync`/旧 `source.adapter` 同步直接提交，不再逐源或批次弹「确认写回同步结果？」；反馈改为单次摘要+详情、短状态与详细结果分离。
- 安全边界（首轮历史）：不在全局无条件授权；授权绑定插件 id、发布者 keyId、**实际 registry.source**、规范化权限/精确源与用途；`permissionsConfirmed` 默认 `false`，仅插件商店安装/更新确认入口显式传 `true`，Agent 安装固定不传；权限扩展需新安装/更新确认；当时撤回/停用/卸载/回滚清理授权，后续已改为停用与同范围回滚复用、范围变化/显式撤回/卸载失效；HostBroker 白名单、data.write、来源隔离、dryRun 预览、空结果失败、事务及过期/账号戳保护保留；AI 权限保持独立。
- 数据边界：`plugin_consents.json` 仅保存授权指纹与用途，不含 Cookie/账号/令牌，不进入插件可写 `plugin_state`；验证使用合成插件、临时目录与本地测试，不读取 `output/`、抓取目录或真实用户数据。

## 交互与实现（首轮历史检查点）

- `lib/plugins/runtime/plugin_consent.dart`：`hasInstallConsent` / `rememberInstallConsent` / `hasRuntimeAuthorization`；安装授权 purpose `install` 独立于旧版默认 page/run 同意记录，后者继续兼容；`revokePlugin` 清除插件全部授权。
- `lib/plugins/marketplace/plugin_store_service.dart`、`lib/ui/plugin_store_page.dart`、`lib/plugins/agent/agent_plugin_installer.dart`：商店安装/更新确认后写入安装授权（`permissionsConfirmed: true`，来源与 registry.source 一致）；Agent 安装传 `false`，不自动授予用户权限。
- `lib/ui/external_plugin_page.dart`：页面/onLoad 命中安装授权或旧有效同意记录时直接按当前清单构造 HostBroker 白名单授权，无弹窗；无授权时不弹模态框，显示非阻塞提示和「去插件管理启用」入口。`sourceSync` 用户主动同步在 data.write 检查与授权通过后逐源 dryRun→事务自动保存，无逐源确认；首轮时非 `sourceSync` 动作仍保持每次写回确认，后续已按真实触发来源改为明确点击自动保存、自动来源禁止写回。批次完成只显示一次 SnackBar 摘要并提供「详情」底部 sheet；徽章仅短状态（同步成功/需要重新登录/同步失败/未同步），实际写回摘要写入 `sourceSyncResults` 与 `syncResultSummary/Changes`，查询预览文案不进入徽章；只有全批实际提交成功才更新全局 `lastSuccessfulSyncAt`，单源成功/失败/空结果/未提交不提前标记成功。
- `lib/ui/declarative_plugin_run_page.dart`、`lib/plugins/runtime/declarative_runner.dart`：旧 `source.adapter` 用户点击「开始同步」后自动提交（补齐文档/会话戳校验，空结果不提交不标成功）；无授权显示非阻塞提示与管理页启用入口，不弹权限询问。
- `lib/ui/plugin_manager_page.dart`：第三方卡片按授权状态显示「启用运行授权」或「撤回授权」；启用时写入宿主授权指纹，撤回清除安装与旧运行授权。
- `lib/plugins/runtime/plugin_background_scheduler.dart`：仅复用有效安装/旧已同意记录，无授权跳过且不弹窗。
- `lib/plugins/runtime/declarative_views.dart`：`sourceSync` 条目新增可选非空 `label` 作为数据源可读名称；缺省用「数据源 N」，详情与状态优先显示 label。
- `lib/ui/home_page.dart`：导航外部插件页 `ValueKey` 绑定 pluginId/activeVersion/view/商店 revision，热更新/回滚/重装后重建页面 State，避免缓存旧插件实例与旧权限清单。

## 旧版已安装用户升级说明

- 已保存有效 page/run 同意记录（`plugin_consents.json` 旧指纹）继续被 `hasRuntimeAuthorization` 认可，升级后不重复弹窗。
- 通过商店安装/更新确认的插件升级后会写入新的 `install` 授权，页面与用户主动同步零询问；权限/来源/发布者变化时旧指纹失效。
- 仅无任何宿主确认记录的旧安装/Agent 带权限安装会显示非阻塞启用提示，用户在插件管理页点击一次「启用运行授权」后持久生效，不会反复弹窗。

## 验证结果（首轮历史检查点）

- `dart format` / `dart analyze`：变更 lib/test 文件无问题。
- `test/plugin_action_consent_test.dart`：安装授权来源一致、legacy 同意兼容、页面/onLoad/重建/冷启动零弹窗、Agent/无授权非阻塞提示与管理页启用、撤回/权限变化失效、权限扩展安装确认、损坏记录回退、HostBroker 越权拒绝。
- `test/source_sync_flow_test.dart`（首轮）：`sourceSync` 解析与 label、用户主动同步自动保存无逐源弹窗、单次摘要与「详情」可读标签、短状态不含查询预览文案、失败继续、临时映射优先、全禁用提示、递归/重复保护、登录自动动作同入口、缺 data.write/空结果不成功、单源成功不更新全局时间/整批成功才更新；首轮“非 sourceSync 仍需确认”已被后续切片替换为明确点击自动保存及 onLoad/onTick/自动后续拦截。
- `test/declarative_plugin_run_page_test.dart`：用户主动开始同步直接提交、无确认写回、提示表单与结果/培养方案/学籍摘要正确。
- `test/plugin_hot_update_navigation_test.dart`：热更新后导航页重建实例并读取新权限/新页面结果，不再沿用旧实例；未激活/已打开页均覆盖。
- `test/plugin_background_scheduler_test.dart`：有授权后台任务执行，无授权跳过且不写状态；`test/agent_plugin_installer_test.dart`：带权限 Agent 安装不生成运行授权；`test/plugin_store_service_test.dart`、`test/plugin_store_ui_test.dart`、`test/plugin_marketplace_test.dart`、`test/plugin_bundle_import_test.dart`、`test/declarative_plugin_runner_test.dart`、`test/declarative_page_sync_writeback_test.dart`、`test/plugin_session_persistence_test.dart` 同批复跑通过（共 71 条）；AI 工具/工作台与页面组件回归 27 条通过。
- 2026-12-24 模拟器观察（历史问题基线）：0.1.33→0.1.34 热更新后旧导航缓存旧 2 源清单、冷启动后才显示新 4 源的问题已由 `home_page.dart` key 修复并由单测覆盖；最终无二次询问/自动保存交互待模拟器复验后补设备截图证据。

## 未覆盖与风险（首轮记录及当前剩余）

- 本轮未操作设备；真实登录后的三源同步、热更新后即时权限刷新与最终单次反馈 sheet 仍待主代理在模拟器复验。
- 首轮时非 `sourceSync` 通用写回动作保留显式确认；该结论已由后续切片替换：当前明确点击写回直接提交，`onLoad`/`onTick`/`followUp` 与绑定 `onLoad`/`onTick` 的 `sourceSync` 被拦截；仍待后续模拟器/真机复验。
