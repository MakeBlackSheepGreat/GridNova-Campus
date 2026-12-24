# 插件页面动作授权复用与撤回（2026-12-24）

## 范围

- 目标：修复已安装通用插件进入成绩/综合等页面时，每次页面动作（含 `onLoad`）都重复弹「允许运行…的页面动作？」。
- 边界：只在宿主插件商店私有目录保存授权指纹；不改保险库结构，不把授权写入插件可写 `plugin_state`，不保存 Cookie/账号/令牌；保留每次写回确认；不硬编码学校。
- 验证方式：仓库内合成插件 Widget/单元测试；未读取 `docs/probe/captures/`、`output/` 或真实用户数据，未操作设备。

## 实现要点

- `lib/plugins/runtime/plugin_consent.dart`：`PluginConsentStore` 持久化按插件 id、发布者 keyId、安装来源与规范化权限/精确源生成的 sha256 指纹；损坏记录失败关闭，支持 `revokePlugin` 清理。
- `lib/plugins/marketplace/plugin_marketplace.dart`：`loadActive`/`describeActive` 把验签得到的发布者 keyId 与登记来源附加到 `ExternalPlugin`，仅用于授权指纹匹配。
- `lib/plugins/marketplace/plugin_store_service.dart`：暴露 `consentStore`；停用、卸载、回滚清理该插件授权记录；安装确认本身不写入运行授权。
- `lib/ui/external_plugin_page.dart`：安装记录不自动授权；首次动作明确同意后写入指纹，页面重建/换页/冷启动命中记录直接复用；每次动作重新核对授权，撤回后同页下一次动作重新确认；多页面并发确认按指纹共享同一结果；对话框动作打开表单前预检权限。
- `lib/ui/declarative_plugin_run_page.dart`：运行同步页接入同一授权记录与并发确认保护，空权限不再弹窗。
- `lib/plugins/runtime/declarative_page.dart`：新增可选 `onBeforeAction`，在打开 v2 对话框/管理表单前预检授权，避免权限弹窗叠在表单上。
- `lib/ui/plugin_manager_page.dart`：第三方插件卡片增加用户可见「撤回授权」入口并提示下次运行将重新确认。

## 验证结果

- `dart format`：变更文件已格式化；`dart analyze` 对变更 lib/test 文件无问题。
- `flutter test --no-pub test/plugin_action_consent_test.dart --reporter expanded --timeout 45s`：**11/11 通过**。
  - 授权指纹按插件/发布者/来源/权限快照隔离，可重启复用与撤回；损坏记录失败关闭后重新确认可恢复。
  - 安装记录不自动授权；首次明确同意后页面重建、切换页面与冷启动复用。
  - 取消不记同意；同页撤回后下一次动作重新确认；新增权限或源重新确认。
  - 并发打开两个同插件页面只出现一次权限弹窗；`HostBroker` 仍拒绝越权源与未授权能力。
  - 已有运行授权时写回仍每次弹「确认写回同步结果？」；运行页复用授权并受撤回影响；插件管理页「撤回授权」可见可用；动作表单先完成授权确认且不叠加弹窗。
- 既有相关回归：`plugin_store_service_test`、`plugin_store_ui_test`、`plugin_marketplace_test`、`plugin_bundle_import_test`、`agent_plugin_installer_test`（30 条）与 `declarative_plugin_run_page_test`、`declarative_page_sync_writeback_test`、`declarative_views_v2_test`、`declarative_manage_test`、`declarative_group_article_test`、`plugin_manager_page_test`（27 条）全部通过。

## 未覆盖与风险

- 本轮未做模拟器/真机验收；后续设备验收按 `docs/ANDROID_EMULATOR_RUNBOOK.md` 使用合成插件执行安装→首次动作确认→重开/切页/重启复用→撤回/权限变更重问。
- 后台 `background.sync` 自动调度目前仍按既有实现自动构造清单授权，未纳入本轮的页面动作授权指纹校验；若纳入需同步补调度器测试与旧安装迁移策略。
- 多源顺序同步编排在同日补充任务中接入，见下节。

## 补充：页面多源同步 `sourceSync`（同日）

- `lib/plugins/runtime/declarative_views.dart`：v2 页面解析可选 `sourceSync`（对象键为全局动作 id，值 1..3 项，每项 `action/sourceId/enabledField` 非空字符串；v1 严格拒绝）。
- `lib/ui/external_plugin_page.dart`：命中 `sourceSync` 的全局动作按启用顺序串行执行各源；每源独立 dryRun→确认写回→事务提交，失败/取消继续后续源，结果写入 `sourceSyncResults` 与 `<sourceId>StatusLabel/Tone`；全部禁用提示「没有启用的数据源」；整组 `syncBusy=true` 并在结束/异常后复位；递归与重复项受保护；登录后自动动作进入同一入口。
- `test/source_sync_flow_test.dart`：**6/6 通过**（解析边界；顺序执行、失败/取消继续、逐源写回来源隔离与聚合结果；临时同名映射优先编排；全部禁用提示；递归拒绝与重复去重；登录后自动动作进入同一编排入口）。
- 相关声明式页面/运行/授权回归同批运行 **48/48 通过**。
