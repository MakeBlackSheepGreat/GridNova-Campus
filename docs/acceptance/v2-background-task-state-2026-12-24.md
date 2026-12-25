# D-35 后台任务状态与步骤进度（2026-12-24）

## 范围

- 宿主侧后台任务状态：`lib/plugins/runtime/plugin_background_tasks.dart`。
- 声明式流程只读步骤观察：`lib/plugins/runtime/declarative_flow.dart`、`lib/plugins/runtime/external_plugin.dart`。
- 调度器接线：`lib/plugins/runtime/plugin_background_scheduler.dart`。
- 未触碰 `third_party/`、`docs/probe/captures/`、`output/`、插件 UI/制品、授权策略与模拟器。

## 已验证

- `DeclarativeFlow.run` 与 `ExternalPlugin.runFlow` 接受可选 `onStep`，只暴露已开始步骤数、总步骤数和步骤 id；回调异常不会中断 flow。
- `PluginBackgroundTaskRegistry` 把任务写入 `<dataDir>/plugin_tasks/tasks.json`，不进入插件可写 `plugin_state`；保存时先复制旧主文件到 `.bak`，再 rename/copy 新文件，不先删除主文件；跨实例可读取，主文件损坏时尝试备份，主备均不可用按空状态失败关闭。
- `PluginBackgroundScheduler` 在任务开始、每个步骤和终态更新 `running/succeeded/failed`、进度、当前步骤、错误码与时间；原 `sync.<id>.last/status/error` 继续写入。
- 无有效运行授权时仍跳过且不写任务状态；失败任务在 `intervalMinutes` 内不重复运行。
- 定向命令：`flutter test test/plugin_background_scheduler_test.dart test/plugin_background_tasks_test.dart --no-pub`，调度器 3 条 + 任务状态 1 条，共 4 条通过；`flutter analyze --no-pub` 对改动文件无问题。

## 未覆盖

- 未实现全量/轻量双流程路由、失败重试/退避、任务随卸载清理。
- `cn.swust.campus-v2` 0.1.35 未声明 `background.sync`，本轮不表示真实插件后台同步已接通。
- 未做模拟器、真机、真实账号、校园网或真实教务同步验收；测试全部使用临时目录与合成插件。
