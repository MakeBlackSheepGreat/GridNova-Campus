# D-35 后台同步档位路由、退避与卸载清理（2026-12-25）

## 范围

- 清单校验：`lib/plugins/contracts/plugin_manifest.dart`。
- 任务状态与登记表：`lib/plugins/runtime/plugin_background_tasks.dart`。
- 调度器档位路由与退避：`lib/plugins/runtime/plugin_background_scheduler.dart`。
- 测试：`test/plugin_background_routing_test.dart`、`test/plugin_background_scheduler_test.dart`、`test/plugin_background_tasks_test.dart`。
- 未触碰 UI 页面、`third_party/` 插件仓、`docs/probe/captures/`、`output/`、授权策略与模拟器。

## 实现

- `background.sync` 贡献新增可选 `mode: light|full`，缺省按 `light`；`mode` 在其他槽位声明直接 `MANIFEST_INVALID`；同一插件同一档位只允许一项；`background.sync` 必须声明稳定 `id`。`toJson` 往返保留 `mode`。
- 新增 `PluginBackgroundSyncRoute.fromManifest`，把贡献折算为 `id/flow/mode/interval` 并按 `id` 去重。
- 调度器每插件每轮只执行一个到期档位，到期集合中轻量优先；全量在轻量刚跑完的下一轮变为到期后执行，避免同轮双跑与全量饥饿。
- 失败按指数退避：默认 5 分钟起步、每次翻倍、上限 60 分钟；可根据宿主需要注入 `retryBaseDelay`/`retryMaxDelay`。任务状态新增 `attempts` 与 `nextAttemptAt`，成功清零、旧 `tasks.json` 缺字段时按 0 与空值读取。到期判定先看 `nextAttemptAt`，再回落到 `intervalMinutes`。
- 每轮调度先把登记表收敛到已安装插件集合（`pruneToInstalled`），卸载残留任务不再长期占用 `plugin_tasks/tasks.json`；`removePlugin` 按插件整体清理，`clearMemory` 只清进程内缓存。
- 「销毁本地数据」路径（`destroyVault`）会停止并丢弃调度器实例，登记表随之重建并重新读盘，因此不需要额外调用 `clearMemory`；`LocalDataWipe` 已把 `plugin_tasks` 列为待清理目录。
- 单轮请求预算由 `background.sync` 的可选 `maxRequests`（1..32）声明，缺省 8；超预算以 `FLOW_BUDGET_EXCEEDED` 失败。页面交互预算仍为 16，二者分开。
- 后台只读上下文由宿主通过 `PluginBackgroundScheduler(hostContext: ...)` 注入，`AppState.startPluginBackgroundTasks()` 传入 `pluginHostContext`；缺失或回调抛错时流程按无这些变量运行，不伪造学期与登录态。

## 已验证

- `flutter test test/plugin_background_routing_test.dart test/plugin_background_scheduler_test.dart test/plugin_background_tasks_test.dart --no-pub`：11/11 通过（路由 7 条 + 调度器 3 条 + 任务状态 1 条）。
- 覆盖点：双档位同轮不双跑与轻量优先、两档位各自写入 `sync.<id>.last`、卸载残留清理且保留已安装插件、`mode` 四类清单校验（非 background.sync、非法值、同档位重复、缺 `id`）、`maxRequests` 三类非法值与显式声明解析、预算不足 `FLOW_BUDGET_EXCEEDED` 且默认 8、`default_var` 验证上下文注入与未注入、`attempts`/`nextAttemptAt` 跨实例持久化与旧记录兼容、失败退避（+4 分钟不跑、+5 分钟跑、二次失败退避 10 分钟）。
- `flutter analyze --no-pub`：无问题。

## 未覆盖

- `cn.swust.campus-v2` 0.1.36 尚未声明 `background.sync` 的轻量/全量流程，本轮不表示真实插件后台同步已接通；需要插件侧在 0.1.36 增加两条 `background.sync` 贡献（分别 `mode: light`/`mode: full`）后，宿主侧路由才有真实对象。
- 插件侧契约依赖：0.1.36 的全量后台流程若沿用 0.1.35 的 6 请求量级可保持缺省 8；若接入历史学期枚举或多页抓取，须显式声明 `maxRequests`（上限 32），并在插件验收里说明实际请求数。
- 未做模拟器、真机、真实账号或真实教务后台同步验收；全部证据来自合成插件与临时目录。
- 退避参数只按默认值验证，未验证长时间运行的退避上限衰减与多插件并发排队。

## 补充：卸载即清理与退避封顶（2026-12-25，第 28 切片）

### 缺口

- `PluginBackgroundTaskRegistry.removePlugin` 此前没有任何调用方；`plugin_tasks/tasks.json` 也不在卸载 purge 根目录内（`_purgeRoots` 只含 marketplace 数据与 `plugin_state`），卸载后的任务记录只能等下一轮 `runDue` 的 `pruneToInstalled` 兜底。
- 商店没有 revision 订阅，安装/卸载/回滚/授权变化不会触发即时收敛。
- 退避有 60 分钟上限，但没有 40 → 60 与封顶后稳定的测试。

### 实现

- `lib/plugins/runtime/plugin_background_scheduler.dart`：新增 `pruneTasksForInstalled()`；`start()` 与 `runDue()` 建立 `PluginStoreService.revision` 订阅（商店实例变化时自动换绑），`stop()` 解绑；revision 变化后立即按已安装集合收敛任务记录，读取失败时保留记录并等下一轮。
- 未改数据语义：只删除「插件已不在已安装集合」的任务记录；停用插件的记录继续保留（清理会丢失历史状态）。

### 验证

- `flutter test test/plugin_background_routing_test.dart test/plugin_background_scheduler_test.dart test/plugin_background_tasks_test.dart test/d38_background_task_cleanup_test.dart --no-pub`：**16/16 通过**。
  - 新增「卸载后商店 revision 变化立即清理该插件任务记录，不等下一轮调度」：内存与重新读盘的 `tasks.json` 都为空。
  - 新增「连续失败退避按指数翻倍并封顶 60 分钟」：attempts 4→40 分钟、5→60 分钟、6→60 分钟。
- `flutter analyze --no-pub`：`No issues found!`。

### 仍未覆盖

- 真实插件 `background.sync` 声明与真实后台同步、设备验收。
- 停用插件的 `running` 记录不会被清理，重新启用时按 `TASK_INTERRUPTED` 收口。
