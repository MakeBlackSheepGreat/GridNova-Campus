# 插件 SDK 与发布来源

> 状态（2026-12-24 核对）：`.gnplugin` 确定性打包、Ed25519 签名验签、CLI、GitHub/AtomGit 来源解析、离线 `.gnplugin.zip` 导入与 catalog@2 字段已在主仓与插件发布链路落地；最新已签名验签的插件制品为 `cn.swust.campus-v2` 0.1.35（见 [v2-0.1.35 验收](acceptance/v2-0.1.35.md)）。本文第 1–5 节为 SDK/来源规范与边界；其后按日期追加的「插件运行时 v2」记录是 runtime v2 的历史切片与协议补充，当前状态以 [PLUGIN_RUNTIME_V2.md](PLUGIN_RUNTIME_V2.md)、[SWUST_V2_RUNTIME_GAPS.md](plans/SWUST_V2_RUNTIME_GAPS.md) 与验收记录为准。
- 历史检查点（P4 时点）：规范化打包、Ed25519 签名验签、CLI 与 GitHub/AtomGit 来源解析模型已实现并通过离线测试；当时真实远端仓库发布与拉取冒烟、模板仓库、信任策略接入尚未完成。
- 范围：外部声明式插件制品。内置 `GridPlugin` 随主包编译，不使用此制品格式。
- 实现：`lib/plugins/sdk/plugin_package.dart`、`plugin_signing.dart`、`plugin_source.dart`、`plugin_cli.dart`、`tool/plugin_sdk.dart`；宿主侧装载桥 `lib/plugins/runtime/plugin_package_bridge.dart`；测试 `test/plugin_sdk_test.dart`。

## 1. .gnplugin 制品 v1

制品是 UTF-8 canonical JSON（键递归按字典序排序、无多余空白、数组保序），扩展名约定 `.gnplugin`：

```json
{
  "digest": "<64位小写hex>",
  "files": {
    "flows.json": "<规范化 JSON 文本的 Base64>",
    "manifest.json": "<规范化 JSON 文本的 Base64>",
    "views.json": "<规范化 JSON 文本的 Base64>"
  },
  "format": "gridnova.plugin",
  "formatVersion": 1
}
```

- 目录输入必须恰好包含 `manifest.json` 与其 `entry.flows`、`entry.views` 两个普通文件；符号链接、目录、缺文件、入口重叠与不合法 JSON 失败。多余源码文件不进入制品。
- SDK 负责规范化与制品校验：文件集合、清单（`ExternalPluginManifest.parse`）与宿主兼容（`manifest.supportsHost`）在打包期判定，通过后才计算 digest；声明式组件与流程的深度校验不由 SDK 承担，而由宿主装载器在安装、启用与运行时判定（`runtime/plugin_package_bridge.dart`）。摘要计算对象只有 `format`、`formatVersion`、`files` 三个字段的 canonical JSON；`digest` 字段本身不参与。制品解析重新计算摘要并要求每个内嵌文件本身是 canonical JSON，任何空白再格式化都会被识别。
- 单个内嵌 JSON 上限 2 MiB，制品上限 6 MiB；路径只允许单层安全 JSON 文件名，拦截 `../`、绝对路径、额外顶层字段与未知格式版本。
- 同一语义、不同缩进或键顺序的目录输入产生完全相同的字节与摘要。`toExternalPlugin()` 是宿主侧扩展（`extension PluginPackageBridge on PluginPackage`），交给 P1 宿主运行时按目标 hostVersion 现场校验 flows/views 并返回运行时对象；`lib/plugins/sdk/` 不再引用 `lib/plugins/runtime/`。

## 2. 发布者密钥与签名

- 算法 `ed25519`；`keyId = "ed25519:" + sha256(publicKeyBytes).hex.substring(0,16)`，公钥 32 字节，种子 32 字节，签名 64 字节。采用 root 已依赖的 `cryptography` 纯 Dart 实现。
- 公钥描述 `publisher.json`：`format:"gridnova.publisher", formatVersion:1, algorithm:"ed25519", keyId, publicKey(Base64)`；解析时校验 keyId 与公钥指纹。
- 私钥文件 `signing-key.json`：`format:"gridnova.private-key", formatVersion:1, algorithm:"ed25519", keyId, seed(Base64)`。CLI 只在 keygen 指定新目录生成，不把种子输出到标准输出。私钥属于离线/受控签名材料，应放在版本库外并使用最小文件权限；本轮未创建任何生产密钥。
- 分离签名 `*.sig.json`：`format:"gridnova.signature", formatVersion:1, algorithm:"ed25519", keyId, artifactDigest, signature(Base64)`。签名消息是制品规范化字节；验签检查 keyId 对应发布者公钥、artifactDigest 等于制品 digest、Ed25519 数学验签成功。改制品、改摘要、改签名位、换错公钥均以确定错误码失败。
- 这是完整性/来源认证原语；信任哪个发布者、首次信任、密钥轮换与吊销属于 P5 市场策略。当前发布描述内嵌公钥只证明“与所给公钥匹配”，尚未绑定用户信任库。

## 3. CLI

```powershell
dart run tool/plugin_sdk.dart keygen --out <keys-directory>
dart run tool/plugin_sdk.dart validate <plugin-directory>
dart run tool/plugin_sdk.dart pack <plugin-directory> --key <keys-directory>/signing-key.json --out <dist>/<plugin>.gnplugin
dart run tool/plugin_sdk.dart verify <dist>/<plugin>.gnplugin --signature <dist>/<plugin>.gnplugin.sig.json --publisher <keys-directory>/publisher.json
dart run tool/plugin_sdk.dart help
```

实测 `dart run tool/plugin_sdk.dart validate prototypes/p1_runtime/fixtures/demo_school` 退出码 0，输出插件 id/version/digest；`pack` 默认把签名写到 `<artifact>.sig.json`，`--signature` 可覆盖。CLI 失败返回非零并输出 `ERROR <code>: ...`；用法错误 64，协议/IO 错误 2。`runPluginSdkCli(args,out:,err:)` 可直接在测试中调用。

## 4. 仓库链接与发布描述

支持的链接（仅 https，不接受 userinfo、query、fragment、点段遍历、其他路由）：

- `https://github.com/<owner>/<repo>[.git]`
- `https://atomgit.com/<owner>/<repo>[.git]`
- `https://<host>/<owner>/<repo>/tree/<ref>[/<subdir>/...]`（ref 单段）
- `https://<host>/<owner>/<repo>/releases/tag/<tag>`

规范化来源以 `PluginSourceRef(provider,owner,repo,ref,subdirectory)` 表示。仓库根或省略 ref 时：GitHub 读取 `https://raw.githubusercontent.com/<owner>/<repo>/HEAD/<path>/gridnova-release.json`；AtomGit 使用公开文档的 raw API `https://api.atomgit.com/api/v5/repos/<owner>/<repo>/raw/<path>/gridnova-release.json`，带 ref 时加 `?ref=<ref>`。AtomGit raw 接口格式依据 atomgit-api-doc《获取 raw 文件》，本机尚无真实仓库联网验证。

发布描述 `gridnova-release.json`（`schemaVersion: 1`）：

```json
{
  "schemaVersion": 1,
  "artifact": {"path": "dist/demo.gnplugin", "sha256": "<制品文件原始字节的 sha256>"},
  "signature": {"path": "dist/demo.gnplugin.sig.json"},
  "publisher": {"format": "gridnova.publisher", "formatVersion": 1, "algorithm": "ed25519", "keyId": "ed25519:...", "publicKey": "..."}
}
```

- 相对路径只允许包内安全段，禁止绝对路径、`..`、反斜杠、冒号；解析时保留平台 raw API 的 ref 查询参数。
- `PluginSourceResolver(transport).resolve(ref)` 顺序读取描述、制品、签名：先比文件原始字节 sha256 与描述，再解析制品内部 digest，最后用描述内发布者公钥验签。任一环节错误对应 `RELEASE_DIGEST_MISMATCH`、`ARTIFACT_*`、`SIGNATURE_*` 等确定错误码。
- 传输接口 `PluginSourceTransport.get(uri,maxBytes)` 可注入；`HttpPluginSourceTransport` 改为 `dart:io HttpClient` 流式查询：默认只允许无凭据、无片段的 HTTPS，20 秒超时；关闭自动重定向（`followRedirects=false`、`maxRedirects=0`），3xx 返回 `SOURCE_HTTP_3xx` 且不访问目标；响应分块累计，超过调用方 `maxBytes` 立即报 `SOURCE_RESPONSE_TOO_LARGE`，不先载入整包；网络/TLS 错误固定为 `SOURCE_NETWORK_ERROR`，不回显底层异常。`allowInsecureLoopback` 仅供本地回环测试。未实现重试/镜像回退、GitHub API 限流头处理、真实远端验证或缓存，这些仍归 P4/P5 余项。

## 5. 本轮验证与边界

- `test/plugin_sdk_test.dart` 8/8 通过：规范输入字节稳定/重排等价、内容变化摘要变化、缺文件；摘要篡改/非规范内嵌 JSON/额外字段/非法路径/未知版本拦截；Ed25519 密钥重建与签名正反例；CLI keygen→pack→verify 闭环与种子不泄露；两平台 URL/tree/tag/raw 地址映射与非法链接拦截；两平台离线发布描述解析到同一候选包、文件摘要与签名防篡改、越界路径拦截。
- 定向 `flutter analyze --no-pub lib/plugins/sdk tool/plugin_sdk.dart` 无问题；真实 CLI `validate` 冒烟通过。
- **未完成**：创建并推送真实 GitHub/AtomGit 插件模板仓库和 CI；对两平台真实 raw/release URL 拉取制品冒烟；镜像一致性、限流、离线缓存与发布者信任绑定。P4 保持 active，市场安装/更新/授权仍归 P5。

### 只读来源有限重试（2026-12-22 增补）

- 新增 RetryingPluginSourceTransport 包装 PluginSourceTransport：默认 maxAttempts=3、baseDelay=250ms（可注入 sleep 供测试与宿主调度）。仅对 SOURCE_NETWORK_ERROR、SOURCE_HTTP_429、500/502/503/504 重试，重试之间按 baseDelay × 已失败次数线性退避；安全拒绝、3xx、404/400、响应超限等确定性错误立即抛出、不重试。尝试耗尽后返回最后一次错误。
- test/plugin_source_retry_test.dart 3/3：网络/429 后第三次成功核对调用3次与100ms、200ms退避；五类确定性错误仅1次且无延迟；持续503三次后返回最后错误、仅2次退避。与传输3条及SDK8条合并14/14通过、定向分析干净。
- 仍属本地合成策略验证；没有真实GitHub/AtomGit在线故障演练，也未接入镜像回退、限流响应头 Retry-After、缓存或 P5 生产来源选择；默认不重试超时/连接失败以外的无法判定错误，生产调用需显式包装。

## 清单可选子功能

`manifest.json` 可包含可选字段 `features`：1..20 项不重复字符串，每项 1..80 字（超过时校验失败）；用于插件管理页展示子功能名称。旧版清单不含该字段时兼容为空列表。`features` 仅作为展示元数据，不授予任何宿主权限，也不改变执行能力；未接入的能力应显式标注「待接入」。

## 离线签名压缩包 .gnplugin.zip（2026-12-23）

- 容器：标准 zip（deflate），根目录或单一顶层目录内仅允许 `plugin.gnplugin`、`plugin.sig.json`、`publisher.json`、可选 `README.md`。实现位于 `lib/plugins/sdk/plugin_bundle.dart`。
- 边界：输入 zip ≤ 8 MiB；制品 ≤ 6 MiB；README ≤ 256 KiB；签名/发布者各 ≤ 16 KiB。仅内存解包，拒绝绝对路径、盘符、点段遍历、重复条目和未知条目；解包后仍重算制品摘要并执行 keyId 绑定、artifactDigest 绑定与 Ed25519 验签。
- 入口：插件商店「导入压缩包」选择 `.zip`，`PluginStoreService.prepareLocalBundle` 构造 `ResolvedPluginCandidate`，复用 `installOrUpdate` 的确认、首次信任、安装/更新/回滚。已安装来源记录为 `local://bundle/<文件名>`，不伪造 GitHub/AtomGit 来源。
- 测试：`test/plugin_bundle_import_test.dart` 覆盖离线安装与重启持久化、单层顶层目录、缺文件/路径遍历/未知条目/重复条目/空包/非 zip 拒绝、篡改签名与错误发布者拒绝。
- 说明：`.gnplugin` 原始制品仍是规范化 JSON；不带签名的裸 `.gnplugin` 不能单独导入，需提供签名与发布者信息的签名 zip 包。

## 插件运行时 v2 第一切片（2026-12-23）

外部插件运行时不再只能渲染纯文本/菜单，开始支持可贡献真实复杂页面的结构化 UI 与导航：

- **manifest schemaVersion 2**：向后兼容 v1；v2 的 `contributes[]` 可为 `ui.navTab` 等槽位声明 `id`、`label`、`icon`、`order`、`showAppBar`。v1 清单仍严格只允许旧字段。
- **声明式视图 schemaVersion 2**：v1 节点保持原限制；v2 新增以下宿主渲染节点（均为纯数据，不执行插件脚本）：
  - 布局：`column`、`row`、`panel`（色调 surface/warm/primary/accent/success/warning/danger/neutral）、`spacer`、`divider`
  - 展示：`styledText`（display/headline/title/subtitle/body/caption/label + tone）、`metric`、`progress`、`badge`
  - 交互：`segmented`（本地分段切换）、`collapsible`（折叠区）、`button`（`action` 回调；无宿主处理器时禁用）
  - 继续复用 `text`、`card`、`list`、`menu`
- **外部插件主导航**：已安装且启用的外部插件，若 manifest v2 声明 `ui.navTab`，HomePage 会动态加入主导航标签并直接渲染该插件 `views.json` 中指定页面；安装/更新/启停/回滚/卸载通过 `PluginStoreService.revision` 即时刷新；停用后标签撤下。
- **实现位置**：`lib/plugins/runtime/declarative_views_v2.dart`、`declarative_page.dart`、`plugin_manifest.dart`、`lib/plugins/marketplace/plugin_store_service.dart`、`lib/ui/home_page.dart`、`lib/ui/external_plugin_page.dart`。
- **本切片测试**：`test/declarative_views_v2_test.dart` 验证 v2 AST/渲染/折叠/分段/动作回调与 v1 严格性；`test/plugin_store_ui_test.dart` 验证外部插件的 `ui.navTab` 动态出现与停用撤下。
- **仍待下一阶段**：page action 与 flow 的双向绑定、插件状态/存储命名空间、后台同步任务、登录/验证码会话 API、外部插件 settingsEntry/AI 工具注册、v2 插件仓库与校务插件重制。当前 v2 是运行时能力地基，不等于原版页面迁移完成。

### 运行时 v2 第二切片：页面动作绑定（2026-12-23）

- 视图 v2 的页面可声明 `actions: {actionId: flowId}`；`button.action` 通过该映射执行插件只读 flow，不直接写保险库。
- `ExternalPlugin` 会加载贡献流程与页面动作引用的流程；`runFlow` 经同一 HostBroker/权限/会话/预算运行并返回 emit 输出。
- `ExternalPluginPage` 将动作输出合并进当前页面数据并重新渲染；需要权限时先弹宿主确认，页面内 prompts 暂未提供表单 UI，遇到 prompt 会明确报 `FLOW_PROMPT_UNSUPPORTED`，不静默伪造输入。
- v2 顶层 `{field: ...}` 绑定可直接读取当前页面数据，列表行字段仍优先从行读取。
- 新增测试覆盖按钮→flow(set+emit)→数据合并→重新渲染。

### 运行时 v2 第三切片：页面动作表单与验证码交互（2026-12-23）

- 新增共享对话框 `lib/ui/widgets/plugin_interaction_dialogs.dart`：动态 prompt 字段（text/secret/phone/otp）与图形验证码输入。
- `ExternalPluginPage` 的页面动作不再固定报 FLOW_PROMPT_UNSUPPORTED：flow 的 `prompt`/`captcha` 步骤会弹宿主对话框；用户取消返回 `FLOW_PROMPT_CANCELLED`，不把取消当成功。
- 页面动作仍通过 HostBroker、权限确认、会话隔离与请求预算运行，输出只合并到页面显示，不直接写保险库。
- 新增测试：按钮→prompt 输入姓名→flow emit→页面回填。

### 运行时 v2 第四切片：插件独立存储（2026-12-23）

- 新增 `lib/plugins/runtime/plugin_storage.dart`：`MemoryPluginStorage` 与 `FilePluginStorage`；按 pluginId 隔离，单文件 `plugin_state/<pluginId>/state.json` 原子写入，JSON 值，最多 128 键 / 256 KiB。
- `HostBroker` 增加 `storageRead/storageWrite/storageRemove`；必须持有 `storage.plugin` 权限，键名须为安全标识，访问其他插件命名空间被拒绝。
- flow v2 新增 `storage_read`（支持标量 default）、`storage_write`、`storage_remove` 操作码；`ExternalPluginPage` 页面动作注入数据目录下的文件存储（测试/无数据目录回退内存实现），输出仍只回填页面。
- 测试 `test/plugin_storage_runtime_test.dart`：内存/文件隔离持久化、权限拒绝、非法键拒绝、flow 写读删与无存储错误。

### 运行时 v2 第五切片：外部设置条目贡献（2026-12-23）

- manifest v2 的 `settings.entry` 贡献现在会由设置页 `InstalledPluginEntries` 渲染为独立设置行；支持 `label`、`icon` token、`order` 与目标 `view`。
- 点击设置行通过 `ExternalPluginPage(viewId: ...)` 渲染插件 v2 视图；插件停用/卸载后条目消失。
- 没有 settings.entry 的旧式插件继续回退到单行插件入口（运行同步/打开插件页面）。
- 测试：外部插件设置入口出现、显示版本与插件名、点击进入 ExternalPluginPage。

### 运行时 v2 第五切片续：同步运行器共享插件存储（2026-12-23）

- `DeclarativePluginRunner` 新增可选 `PluginStorage` 并注入 HostBroker；`DeclarativePluginRunPage` 使用应用数据目录的 `plugin_state` 文件存储（测试回退内存实现）。
- 因此同步/登录 flow 与 v2 页面动作读写同一插件隔离命名空间，后续可保存会话索引、上次同步时间、增量游标等状态。

### 运行时 v2 第六切片：应用级共享认证会话（2026-12-23）

- `AppState.pluginSessionTransport` 在应用生命周期内复用同一个 `IoSessionNetworkTransport`；Cookie 仍由 HostBroker 以 `pluginId#session` 隔离在不同 Cookie 罐中。
- `ExternalPluginPage`（外部 v2 页面动作）与 `DeclarativePluginRunPage`（同步运行）默认使用共享会话传输；测试注入 `pluginOverride`/`transportOverride` 时仍可隔离。
- 效果：登录动作取得的宿主 Cookie 可在随后同步运行/其它插件页面中复用（同插件），页面销毁不再自动丢失登录态；应用 dispose 时关闭清理。本切片仅覆盖进程内共享；跨重启持久化由 D-32 后续补充（见〈持久会话安全约束〉）。

### 运行时 v2 第七切片：外部只读 ai.tool 贡献（2026-12-23）

- manifest v2 contribution 新增可选 `description`（1..200 字）与 `inputSchema`（JSON Schema 对象）；`id` 可为 AI 工具名（允许点/下划线/连字符）。
- 新槽位 `ai.tool`：声明的 `id` 作为模型可见工具名、`flow` 为只读执行流程、`description`/`inputSchema` 暴露给模型。
- 新 `ExternalAgentTool implements ReadOnlyAgentTool`：调用时把模型参数作为 flow 初始变量传入，经 HostBroker 执行并返回 emit 输出；不接受 prompt 交互式输入。
- `AgentWorkbenchPage` 在依赖就绪时加载已启用外部插件的 ai.tool；首切片只暴露 `permissions` 为空的工具，避免模型调用绕过网络/存储等逐次授权。内置校园工具与插件安装工具不受影响。
- 新增 `test/external_agent_tools_test.dart` 验证 manifest 元数据、只读标记、参数传入与输出。

### 运行时 v2 第八切片：后台同步任务（2026-12-23）

- manifest v2 contribution 新增可选 `intervalMinutes`（1..1440）；新槽位 `background.sync` 以 `id` 为任务名、`flow` 为只读同步流程。
- 新增 `PluginBackgroundScheduler`：`tickInterval` 周期扫描已启用插件，按插件私有存储里的 `sync.<id>.last` 判断是否到期；相同周期内不重复运行。
- 后台 flow 经 HostBroker/共享会话/隔离存储执行，不支持交互 prompt（明确 `FLOW_PROMPT_UNSUPPORTED`），不直接写保险库；结果状态写 `sync.<id>.status`（ok/error）、`sync.<id>.error`（稳定错误码）、`sync.<id>.last`（UTC ISO 时间）。
- `AppState.startPluginBackgroundTasks()` 在真实 main 初始化后启动一次，dispose 停止；测试环境不自动开启定时器。新增 `test/plugin_background_scheduler_test.dart` 验证到期执行、未到期跳过和状态持久化。

### 运行时 v2 后台任务状态与进度（2026-12-24 增补）

- `DeclarativeFlow.run` 与 `ExternalPlugin.runFlow` 新增可选 `onStep` 只读观察回调，参数为已开始步骤数、总步骤数和插件声明的步骤 id；回调异常被隔离，不影响 flow 执行，也不记录 URL、请求体、Cookie 或账号。
- 新增宿主侧 `PluginBackgroundTaskRegistry`，状态写入 `<dataDir>/plugin_tasks/tasks.json`，不进入插件可写的 `plugin_state`。记录 `pluginId/taskId/flowId`、`running/succeeded/failed`、已完成/总步骤、当前步骤、错误码与开始/结束时间；保存先复制旧主文件到 `.bak` 再替换，不先删除主文件；主文件损坏时尝试备份，主备均不可用、超限或不可读时按空状态失败关闭。
- `PluginBackgroundScheduler` 在任务开始时登记 `running`，每个步骤更新进度，成功/失败写入终态；原 `sync.<id>.last/status/error` 继续写入，兼容既有插件与界面读取。`taskRegistry` 可由宿主注入，`onTaskStateChanged` 可供 UI 后续订阅。
- 本轮未增加全量/轻量双流程路由、失败重试/退避、任务随卸载清理或真实插件 `background.sync` 声明；这些仍归 D-35 后续。新增 `test/plugin_background_tasks_test.dart`，并扩展 `test/plugin_background_scheduler_test.dart` 验证进度、终态和失败错误码。

### 运行时 v2 后台同步档位、退避与卸载清理（2026-12-25 增补）

- `background.sync` contribution 新增可选 `mode`：`light`（默认，轻量同步）与 `full`（全量同步）；`mode` 只在该槽位允许，其他槽位声明直接 `MANIFEST_INVALID`。同一插件同一档位只能声明一项，`background.sync` 必须声明稳定 `id`。插件可用两个贡献分别指向轻量流程与全量流程，两者各自维护 `sync.<id>.last/status/error`。
- 调度器按 `PluginBackgroundSyncRoute.fromManifest` 构造档位；每个插件每轮只执行一个到期档位，到期档位中轻量优先，避免全量/轻量在同一轮双跑并让全量在下一轮获得执行机会。
- 失败重试改为指数退避：默认 5 分钟起步、每次翻倍、上限 60 分钟（`retryBaseDelay`/`retryMaxDelay` 可注入）。任务状态新增 `attempts` 与 `nextAttemptAt`，成功时清零；退避到点即重试，未到点按未到期跳过。旧 `tasks.json` 缺少这两个字段时按 0 与空值读取。
- 每轮调度先按已安装插件集合 `pruneToInstalled` 清理卸载残留任务；`removePlugin` 可按插件整体清理，`clearMemory` 只清进程内缓存并下一轮重新读盘。
- 新增 `test/plugin_background_routing_test.dart` 7 条（档位路由与轻量优先、卸载残留清理、`mode`/`id` 清单校验、`maxRequests` 清单校验、请求预算与 `FLOW_BUDGET_EXCEEDED`、宿主只读上下文注入、`attempts` 持久化与旧记录兼容），调度器失败用例改为退避语义（+4 分钟不跑、+5 分钟跑、二次失败退避 10 分钟）。

### 运行时 v2 后台请求预算与只读上下文（2026-12-25 增补）

- `background.sync` contribution 新增可选 `maxRequests`（1..32，仅该槽位允许）。缺省按宿主默认 `PluginBackgroundSyncRoute.backgroundDefaultMaxRequests = 8` 执行；插件按自身流程需要显式声明，宿主不再硬编码单一预算。超过预算的流程以 `FLOW_BUDGET_EXCEEDED` 失败，任务终态记录该错误码，不会半途写入部分结果。
- 预算只约束单轮 HTTP 请求次数，不改变 `permissions.network.request` 的来源白名单、会话隔离或 `16` 请求的页面交互上限（`ExternalPluginPage` 仍用 16）。
- 后台流程可拿到宿主注入的只读上下文，键与页面 `pluginHostContext` 一致：`activeSemesterId`、`activeSemesterName`、`activeSemesterStartDate`、`activeSemesterTotalWeeks`、`recommendedFull`、`hasSuccessfulSync`、`lastSuccessfulSyncText`、`lastSuccessfulSyncAt`，以及插件会话字段（`authState`/`authenticated`/`needsReauth`/`authPhoneMasked`/`authLastAtText`/`authLastAtIso`）。宿主通过 `PluginBackgroundScheduler(hostContext: ...)` 注入，`AppState.startPluginBackgroundTasks()` 传入 `pluginHostContext`。
- 未注入或注入回调抛错时流程按无这些变量运行（插件应使用 `default_var` 兜底），宿主不会伪造学期或登录态；上下文不包含 Cookie、令牌、账号或抓取数据，也不写入插件可写 `plugin_storage`。
- 新增测试：`maxRequests` 清单校验三类非法值、预算不足时 `FLOW_BUDGET_EXCEEDED` 与默认 8、`default_var` 验证注入与未注入两种上下文行为。

### 运行时 v2 第九切片：data.read 只读课表数据快照（2026-12-23）

- 新增 `PluginCapability.dataRead('data.read')`（不接源）；外部插件 v2 页面声明该权限后，`ExternalPluginPage` 自动把当前课表只读快照绑定到页面数据。
- `buildPluginDataSnapshot(AppState)` 提供：gradeCount/examCount/courseCount/sessionCount、gpa/weightedAverage/totalCredit/earnedCredit/failedCount，以及 grades/exams/courses/sessions 的脱敏中性字段列表（用于 v2 视图绑定，不包含 Cookie/账号）。
- 只有 manifest 声明 data.read 的插件才能获得快照，仍受安装时权限确认。
- 新增 test/plugin_data_snapshot_test.dart 验证快照结构与聚合类型。

### v2 progress 动态绑定与学分快照（2026-12-23）

- `progress.value` 可为 0..1 数值或 `{field: "creditRate"}`；渲染时从行/页面数据解析并 clamp 到 0..1。
- `data.read` 快照新增 `planTotalCredit`、`planEarnedCredit`、`remainingCredit`、`creditRate`、`creditProgressText`、`hasPlan`；v2 校务成绩页已绑定真实学分进度。

### 运行时 v2 校务插件模拟器验收（2026-12-23）

- `cn.swust.campus-v2@0.1.0` 已使用既有发布者密钥签名并生成 `plugin.gnplugin.zip`；通过设置→插件商店→导入压缩包离线导入，宿主校验签名后成功安装。
- 安装后外部插件通过 `ui.navTab` 贡献成绩/综合页；`HomePage` 在外部插件提供同名页时隐藏过渡内置 swustLegacy 的同名标签，停用/卸载后回退。模拟器截图确认主导航恢复为 课表/成绩/综合/AI/设置。
- 模拟器实际打开外部插件成绩页：成绩/考试分段、暖色总览、GPA/加权分指标、学分进度（绑定 data.read）、成绩分析折叠、成绩空态列表均渲染；实际点按考试与成绩分析、切到综合页，无崩溃。当前为合成空课表数据，不含真实账号/成绩。
- 验收证据在 `build/emulator-smoke/v2-home-dedup.png`、`v2-grades-page.png`、`v2-grades-interact.png`、`v2-hub-page.png`。

### v2 页面暖色背景（2026-12-23）

- `PageDefinition.background` v2 可选 `warm`/`surface`：`warm` 渲染暖色纸张底与透明顶栏，朝 v5.1.1 校本琥珀暖色靠近；v1 仍严格拒绝额外字段。
- 校务 v2 草稿 0.1.1 已把成绩/综合页设为 background=warm，并重新签名（摘要 1d55e2f8...）。

### 运行时 v2 collection 组件与校务草稿 0.1.2（2026-12-23）

- v2 新节点 `collection`：绑定数组、`searchHint` 本地课程名搜索、字段筛选 chips（`filters:[{label,field,value}]`）、排序菜单（`sorts:[{label,field,numeric,descending}]`）、逐行 item 模板。
- 校务 v2 草稿 0.1.2 成绩明细改用 collection：可搜索课程、按必修/限选/任选/体育筛选、按分数/学分/课程名排序；每行用 panel/row/styledText/badge 模板。
- 草稿已重新签名，仍不是完整 v5.1.1 对齐版本。

### 累计成绩快照与校务草稿 0.1.3（2026-12-23）

- `data.read` 快照的 grades/exams/stats 改为累计全部修读（与 v5.1.1 默认「全部修读记录」一致），新增 `requiredGpa/requiredGpaText`、`numericGradeCount`、`analysisSummary` 与 90+/80+/70+/60+/<60 分段文本。
- 校务草稿 0.1.3：总览新增必修绩点；成绩分析折叠区改为显示累计课程数、数值成绩数、五档分布徽标；已重新签名。

### v2 when 条件节点与校务草稿 0.1.4（2026-12-23）

- 新节点 `when: {segment, equals, children}`：依据 `segmented.id` 当前选中下标条件渲染子树；支持嵌套布局/集合/文本。
- 校务草稿 0.1.4 成绩/考试分段真实联动：成绩选中显示总览/分析/成绩集合；考试选中显示考试安排暖色面板与考试集合（搜索、按日期排序、课程/类型/地点/时间行模板与空态），重新签名摘要 ad996d9b...。

### v2 页面内 routes 导航与校务草稿 0.1.6（2026-12-23）

- `PageDefinition.routes` v2 可选：动作 id -> 目标页面 id；按钮命中 routes 时在插件页面内部切换视图，不执行网络 flow；目标不存在时提示。
- 校务草稿 0.1.6：综合页校历/老教务/实验教务/一站式大厅/创新实践班/校园班车卡片带按钮可真实进入子页面并可返回综合；子页面目前为草稿骨架。重新签名摘要 f65073b7...。

### data.read 日历事件与校务草稿 0.1.7（2026-12-23）

- `data.read` 快照新增 `calendarEventCount` 与 `calendarEvents`（id/title/startAt/endAt/location/note/completed），来自本地当前日程，不包含 Cookie/账号。
- 校务 0.1.7 的「查看完整校历」路由目标页改为真实数据页面：日程数量指标、搜索日程、按开始时间排序、日程卡片模板（标题/地点/时间/备注）与空态，并保留返回综合。重新签名摘要 aaae8881...。

### 培养方案数据快照与校务草稿 0.1.8（2026-12-23）

- `data.read` 新增 `planCourseCount/completedPlanCourseCount` 与 `planCourses`（课程名/学分/计划学分/类型/类别/状态/成绩/实际与建议学期/是否计划内等中性字段）。
- 校务 0.1.8 成绩总览新增「查看学分进度」按钮路由；学分页显示已获/需修/未修学分、进度条、培养方案课程搜索、已修完/未修完筛选、按学分/课程名排序与行模板，并可返回成绩。摘要 0cbef621...。

### v2 绩点试算与校务草稿 0.1.9（2026-12-23）

- flow v2 新操作 `gpa_projection`：由当前 GPA/学分、目标绩点、预计学分与分数，按原版五分制公式（<60 为0，否则 score/10-5）计算试算后绩点、达标所需预计最低分数与是否可达；参数超范围明确拒绝。
- `ExternalPluginPage` 执行页面动作 flow 时把当前 `data.read` 快照作为 `initialVars` 传入，供试算读取当前累计 GPA/学分。
- 校务 0.1.9 成绩页新增「预计成绩与目标绩点试算」按钮，动态 prompt 三个字段，动作 emit 结果回填试算后绩点/所需预计分数；重新签名摘要 81235aaf...。

### 校务草稿 0.1.10：设置入口与实验认证抓取（2026-12-23）

- 新 settings.entry「登录与同步」贡献，打开 auth 页面；manifest 增加 network.request 源 https://cas.swust.edu.cn / https://jwxt.swust.edu.cn。
- 复用已有实验 flow loginAndTimetable：CAS 密码登录 + 指定学期课表抓取（不含验证码/成绩/考试/培养方案/写回）；auth 页按钮执行动作，动态 prompt 收集账号密码与学期输入，结果仅在页面预览 courses/sessions collection；明确尚未写回保险库。未真实账号验收。摘要 5410db54...。

### data.read 旧版保险库兼容投影（2026-12-25）

- 声明 `data.read` 的插件快照新增可选 `legacy` 键，仅在保险库存在旧版字段（`pdfPlan`、`sources`、`campus`）时出现。构建入口 `lib/data/legacy_vault_view.dart`，只读、不写入保险库或插件状态。
- `legacy.plan`：`sourceKey`（实际读取的 `allCourses`/`courses`/`degreeCourses`）、`courseCount`、`unparsedCount`、`duplicateCount`、`gradeMatchedCount`、`gradeMatchedCredit`、`adopted`，以及 `major/college/version/totalCredits/fetchedAt/issue` 与 `courses`（`name/code/credit/semester/hours/isDegree`）。`semester` 保留旧版「第 N 学期」序号，不换算学年；修读状态与成绩不做推断。
- `legacy.sources`：旧 `SourceAccount` 的 `id/kind/label/baseUrl/enabled/status/lastSyncAt/hasError`，供插件按自己的规则映射为自己的源开关。
- `legacy.campus`：`hasSession/cookieCount/phoneMasked/lastAuthAt/smsAvailable/rememberedServiceCount/hasStudentNo/hasDisplayName`。Cookie 原文、原始手机号、学号与姓名不进入快照。
- `legacy.notes`：机器可读说明码。`legacy.session.not_restorable` 表示旧 Cookie 没有服务端明确有效期，无法转成宿主持久会话（见 [DATA_COMPATIBILITY.md](DATA_COMPATIBILITY.md) D-32 规则），需要重新登录；`legacy.plan.not_adopted` 表示保险库尚无插件写入的 `planCourses`，旧方案仍以 `pdfPlan` 原样保存，插件可自行决定展示或采用。
- 宿主不把旧 `pdfPlan` 自动写入 `planCourses`：旧数据没有可核对的状态、学年与绩点字段，自动写入会让 `hasPlan`/已修学分显示为无依据的数值，并与插件后续同步产生的带来源记录并存重复。采用动作由插件按其来源规则发起，写回走既有 `data.write` 事务。

### data.read 学位课最小投影与成绩课程号（2026-12-26，C-41 数据面）

- `grades[]` 新增 `courseCode`（可为 `null`），其余字段与顺序不变，供插件做「代码优先、名称回退」的匹配，不需要再自行解析备注或课程名。
- 新增 `planDegreeCourseCount` 与 `planDegreeCourses`：从当前保险库**已存在**的旧培养方案里挑出 `isDegree == true` 的课程，只输出 `{courseCode, courseName}` 两个字段（去首尾空白；没有课程号写 `""`），按「课程号 + 课程名」去重，最多 2000 条；没有旧方案、没有学位课标记或课程名为空时跳过。空库下为 `0` 与 `[]`。
- 边界：不新增权限、不新增存储、不跨会话缓存；快照仍只对声明 `data.read` 的插件开放，构建时一次性生成，只读，不写保险库或插件状态。学分、学时、学期、备注、成绩等字段不进入该数组，避免扩大可识别信息面。
- 典型接线（`.47`）：`planDegreeCourses` 直接作为 `degree_match.degreeCourses`，`grades` 已带 `courseCode`，两边默认字段名都是 `courseName`/`courseCode`，不需要额外 `nameField`/`codeField`。
- 回归：`test/plugin_data_snapshot_test.dart` 新增 4 条（空快照含 `planDegreeCourseCount/planDegreeCourses`、空旧库、最小字段与去空白、无课程号/重复/空名、2000 条上限）。

### v2 when/routes 回归测试（2026-12-23）

- 新增 test/declarative_when_route_test.dart：验证 segmented 选中下标驱动 when 子树真实切换成绩/考试视图；验证 routes 可解析动作到目标页面且与 actions flow 映射保持独立。

### collection 回归测试（2026-12-23）

- 新增 test/declarative_collection_test.dart：真实 widget 渲染成绩列表，验证输入搜索只保留匹配课程、选择必修筛选只保留必修、打开排序菜单选择分数从高到低并正常重排，无异常。

### 外部 settings.entry 隐藏过渡内置校本设置分组（2026-12-23）

- `PluginSettingsSections` 现在监听插件商店 revision，检查是否存在已启用外部插件贡献 settings.entry；若是则隐藏 id=swustLegacy 的原生过渡设置分组，仅展示外部插件设置行；停用/卸载后自动回退内置于分组。设置页旧测试全部通过。

### 设置分组避让回归断言（2026-12-23）

- test/plugin_store_ui_test.dart 设置贡献用例新增断言：外部设置贡献存在时「西南科技大学校本工具」分组不渲染，同时外部「演示设置入口」正常显示并可打开。

### 绩点试算边界回归（2026-12-23）

- test/gpa_projection_flow_test.dart 追加：当前 GPA 4.0/20 学分、预计 2 学分 50 分时预计绩点 3.64，目标 4.5 返回「不可达」；预计分数 101 越界返回 FLOW_INPUT_INVALID。

### 数据快照扩充字段回归（2026-12-23）

- test/plugin_data_snapshot_test.dart 追加断言：calendarEventCount/calendarEvents、planCourseCount/completedPlanCourseCount/planCourses、requiredGpa/requiredGpaText、numericGradeCount/analysisSummary、bucket90Text 等只读字段存在且为空数据默认值正确。

### 绩点试算可达状态与校务草稿 0.1.11（2026-12-23）

- gpa_projection 的 reachable 输出变量改为可读文本「可达」/「不可达」；校务 0.1.11 试算结果行新增「目标是否可达」指标绑定 trialReachable，结果面板三列显示试算后绩点、所需预计分数、目标是否可达。摘要 078f030e...。

### 通用成绩统计/分析动作与 bars 图表节点（2026-12-24，A1 第 1 切片）

- flow v2 新增 `grade_stats`：输入 `input`（成绩记录数组变量，来自 `data.read` 的 `grades`）；可选输出 `saveGpaAs`、`saveGpaTextAs`、`saveWeightedAverageAs`、`saveWeightedAverageTextAs`、`saveRequiredGpaAs`、`saveRequiredGpaTextAs`、`saveTotalCreditAs`、`saveTotalCreditTextAs`、`saveEarnedCreditAs`、`saveEarnedCreditTextAs`、`saveFailedCountAs`、`saveCourseCountAs`。口径与 v5.1.1 一致：原始绩点优先；`effectiveGradePoint > 0` 才进入绩点分母；加权均分只统计有分数且学分 > 0 的记录；必修按 `courseType + nature` 包含「必修」匹配；通过规则同 v5.1.1；GPA 保留 2 位、加权均分 1 位、学分 1 位。
- flow v2 新增 `grade_analysis`：输入同上；输出 `saveBucket90As`、`saveBucket80As`、`saveBucket70As`、`saveBucket60As`、`saveBucketFailAs`、`saveNonNumericAs`、`saveTrendAs`、`saveTrendCountAs`。分桶：90–100（含 100）、80–89、70–79、60–69、0–59，空分数与越界分数计入非数值；`trend` 按 `semesterId` 升序，每项含 `semesterId`、`count`、`credit`、`creditText`、`gpa`、`gpaText`、`weightedAverage`、`weightedAverageText`。
- 视图 v2 新增 `bars` 节点：`{"type":"bars","items":[{"label":…,"value":…,"max":…}]}`，1..12 项；`label`/`value` 必填、`max` 可选（缺省按各项最大值归一），支持变量引用与字面量。
- 数据快照 `grades` 记录新增只读 `nature` 字段。
- 测试：`test/grade_metrics_test.dart` 5 条（统计、原始绩点优先、分布与趋势、越界与空数据、flow runFlow 集成）、`test/declarative_bars_test.dart` 2 条。

### 学分模型、考试总览与模板文本（2026-12-24，A1 第 2 切片）

- flow v2 新增 `credit_summary`：输入 `input`（培养方案课程数组变量，如 `planCourses`）；输出 `saveEarnedAs/TextAs`、`saveOngoingAs/TextAs`、`savePendingAs/TextAs`、`saveRequiredTotalAs/TextAs`、`saveRequiredEarnedAs/TextAs`、`saveElectiveEarnedAs/TextAs`、`saveElectiveTotalAs/TextAs`、`savePlanEarnedAs/TextAs`、`saveRemainingAs/TextAs`、`saveRatioAs/TextAs`、`saveCourseCountAs`。口径同 v5.1.1 `CreditSummary`： completed=status '4'，ongoing=status '1'，pending 只统计 inPlan；`planEarned=必修已修+选修已修`；学分 1 位小数，`ratioText` 为百分比（如 `68.5%`）。
- flow v2 新增 `exam_overview`：输入 `exams`（必填）、`semesters`（可选，用于周次/学期范围）、`now`（可选 ISO 时间变量，缺省取当前时间）、`scope`（可选学期变量）；输出 `saveAllAs`、`saveNextAs`、`saveHasNextAs`、`saveOngoingAs`/`saveUpcomingAs`/`savePendingAs`/`saveFinishedAs` 与对应 `save*CountAs`、`saveSemesterOptionsAs`、`saveSemesterScopeAs`，以及下一场的扁平字段 `saveNextIdAs`、`saveNextCourseNameAs`、`saveNextCountdownAs`、`saveNextDetailAs`、`saveNextStartsAtAs`、`saveNextDateAs`、`saveNextSemesterLineAs`、`saveNextWeekTextAs`。每条考试保留原字段并追加 `phase`、`phaseLabel`、`isNext`、`dateShort`、`dateFull`、`dateIso`、`weekdayName`、`weekText`、`semesterName`、`timeRange`、`locationLine`、`nextDetail`、`dayText`、`countdownText`、`nextSemesterLine`；`semesterOptions` 仅含「全部考试」和真有考试的学期并按开始日期倒序，无效 scope 回退全部；分组排序与 v5.1.1 一致（已结束倒序，其余升序；最近一场从 upcoming 组移除）。
- 数据快照新增 `semesterCount`、`semesters`（id/name/startDate/totalWeeks）；`planCourses` 记录新增 `status`、`score`。
- 视图 v2 `ValueRef` 文本支持 `{{变量名}}` 模板插值（page data 与 collection 行字段），用于组合文案（如 `还剩 {{remaining}} 学分`）；非法占位符在解析期拒绝。
- 测试：`test/credit_exam_metrics_test.dart` 5 条、`test/declarative_bars_test.dart` 新增 2 条（模板插值与非法模板）。

### 通用界面组件 dialog / sheet / link / calendar（2026-12-24，A1 第 3 切片）

- v2 视图新增 `dialog` 节点：`{"type":"dialog","label":"…","title":"…","fields":[{"name","label","default","keyboard"}],"children":[…],"action":"…","confirmLabel":"…","cancelLabel":"…","tone":"accent"}`。点击打开宿主 AlertDialog：最多 8 个字段（`keyboard` 取 `text`/`number`/`decimal`，2026-12-24 起扩展 `date`/`time`）；「确认」把字段当前文本作为种子变量（`{字段名: 文本}`）传给 action 对应的 flow，`children` 用页面数据与字段值渲染结果，可反复点按刷新；「取消」关闭并释放输入控制器。外部插件页已接线：`initialVars` 合并 seed，flow 输出与 seed 一并写回页面数据。
- 新增 `sheet` 节点：`{"type":"sheet","label":"…","title":"…","children":[…]}`，点击弹出底部 sheet 渲染 `children`。
- 新增 `link` 节点：`{"type":"link","label":"…","url":"…","tone":"accent"}`，用外部浏览器打开 http(s) 链接，失败提示「无法打开链接」；字面量 URL 非 http(s) 在解析期拒绝。
- 新增 `calendar` 节点：`{"type":"calendar","month":"{{month}}","marks":"marksVar","id":"cal"}`。周一为每周首日，支持上下月切换、点击选中日期与标记点；`marks` 指向 page data 中的 `[{date:'YYYY-MM-DD', tone}]` 列表（tone：accent/success/warning/danger/neutral）。
- `DeclarativePage` 新增可选 `onSeededAction(action, seed)`；原有 `onAction` 保持不变。
- 测试：`test/declarative_components_test.dart` 5 条（dialog 种子变量 + 弹窗内刷新结果 + 关闭、sheet、link 与非法 URL、calendar 切换月份与标记、非法字段名）。

### 页面 onLoad、when 变量条件与校务 0.1.12 接线（2026-12-24，A1 第 4 切片）

- v2 页面新增可选 `onLoad` 字段（动作 id）：页面首次展示或切到该页后自动执行一次该动作（经宿主 `onActionWithSource`/兼容 `onAction`，走正常的权限与流程执行），用于本地统计/刷新类计算；同一页面实例不会重复触发。真实触发来源的后续收敛见〈普通动作授权复用与真实触发来源〉。
- v2 `when` 节点新增按页面数据变量条件渲染：`{"type":"when","var":"trialReachable","varEquals":"不可达","children":[…]}`；`varEquals` 支持文本、数字、布尔；原有 `segment/equals` 用法不变。
- `grade_stats` 新增输出 `saveSimGpaAs`、`saveSimCreditsAs`、`saveSimCreditsTextAs`，与 v5.1.1 `simulateGpa` 的输入口径一致（学分 > 0 且 score/gradePoint 非空的课程计入，挂科学分也进入分母）。
- 校务插件 `cn.swust.campus-v2` 0.1.12（插件仓库提交 `09d01ba`）：成绩页 `onLoad=refresh` 驱动 `refreshAcademics`（grade_stats / grade_analysis / credit_summary），总览绑定 3.37/80.3/3.29 与 37.0 / 54.0；成绩分析改用 `bars` + 学期趋势 `collection`；试算改为 `dialog` 节点，确认后以字段文本为种子运行 `gpaTrial`，弹窗内显示「试算后绩点 3.01」与不可达文案。
- 验收记录：[v2-0.1.12-grades.md](acceptance/v2-0.1.12-grades.md)。

### toggle 节点与校务 0.1.13（2026-12-24，A2/A3 切片）

- v2 视图新增 `toggle` 节点：`{"type":"toggle","id":"hideGrades","label":"隐藏成绩","altLabel":"显示成绩"}`；渲染为带眼睛图标的文本按钮，在页面内状态切换；`when` 节点新增 `{"type":"when","toggle":"hideGrades","equals":true,"children":[…]}` 按开关状态条件渲染（默认 false，`equals` 缺省 true）。
- 校务插件 `cn.swust.campus-v2` 0.1.13（插件仓库提交 `1e811f6`）：成绩隐藏开关（隐藏总览/学分进度/明细并显示「绩点、均分和成绩已隐藏」「成绩明细已隐藏」）；考试分段接 `exam_overview`（最近一场考试卡与「即将开始 / 时间待确认 / 已结束」分组计数、三组 `collection` 行模板）；`gpaTrial` 增加 `trialDone` 输出并用 `when` 包住结果区，打开弹窗只显示字段。
- 验收记录：[v2-0.1.13.md](acceptance/v2-0.1.13.md)。

### filter_list 动作与校务 0.1.14（2026-12-24，A2 成绩页切片）

- flow v2 新增 `filter_list`：`{"op":"filter_list","input":"grades","field":"passed","equals":false,"saveAs":"failedGrades"}` 或 `contains`（文本包含）；在数组变量中保留满足条件的原始对象（最少 1 项条件，`equals` 支持文本/数字/布尔）。缺字段的记录不会匹配，非对象项跳过。
- 数据快照 `grades` 记录新增 `scoreDisplay`（`scoreText ?? score?.toString() ?? '--'`），与 v5.1.1 成绩行分数文本一致。
- 校务插件 `cn.swust.campus-v2` 0.1.14（插件仓库提交 `85764a8`）：`refreshAcademics` 用 `filter_list` 生成 `failedGrades`；`onlyFailed` toggle 在两套成绩列表间切换（只看不及格 / 显示全部）；成绩行模板改为「课程名 + 性质 · 学分 · 绩点」左栏与大号分数右栏。
- 验收记录：[v2-0.1.14.md](acceptance/v2-0.1.14.md)。

### styledText 颜色绑定与成绩行色调（2026-12-24，A2 细化）

- v2 `styledText.color` 除色调名外，支持绑定变量：`"color": {"field": "scoreTone"}`；渲染时先取 collection 行字段、再取页面数据，取值映射到宿主色调（success/warning/danger/accent/neutral/warm 等）。
- 成绩快照 `grades` 记录新增 `scoreTone`（不及格 danger、有分数时 ≥85 success、≥70 accent、其余 warning、无分数 onSurface）与 `metaLine`（`性质 · 学分 · 绩点`，绩点为空时不拼接）。
- 校务插件 `cn.swust.campus-v2` 0.1.15（插件仓库提交 `916b542`）：成绩行分数按 `scoreTone` 着色，副标题改绑 `metaLine`。
- 验收记录：[v2-0.1.15.md](acceptance/v2-0.1.15.md)。

### data.write、日历写入动作与校务 0.1.16（2026-12-24，A3 复习任务）

- 清单能力新增 `data.write`（`PluginCapability.dataWrite`）：须用户批准；该能力不声明网络源。
- `HostBroker` 新增可选 `calendar`（`HostCalendarBridge`：`addEvent(args)` / `removeEvent(id)`）；未授权抛 `PERMISSION_DENIED`，宿主未注入抛 `HOST_DATA_UNAVAILABLE`。外部插件页注入 `_AppStateCalendarBridge`，调用 `AppState.addCalendarEvent` / `removeCalendarEvent`（校验标题非空、start/end 合法且 end > start）。
- flow v2 新增 `calendar_add_event`（`title`/`startAt`/`endAt` 变量名 + 可选 `relatedExamId`、`relatedExamAt`、`saveOkAs`）与 `calendar_remove_event`（`input` 变量名 + 可选 `saveOkAs`）。
- `filter_list` 新增 `equalsVar`（以另一变量作比较值，如按 `nextExamId` 过滤 `calendarEvents`）。
- 视图 `button` 新增 `seed` 对象（局部变量 → 行字段）：collection 行内按钮点击时把行字段作为种子变量经 `onSeededAction` 传给动作。
- `exam_overview` 新增扁平输出 `saveNextStartsAtAs`；`calendarEvents` 快照新增 `relatedExamId`、`relatedExamAt`、`startShort`（`M/d HH:mm`）、`doneText`（待完成/已完成）。
- 外部插件页动作完成后重新读取 `buildPluginDataSnapshot` 合并进页面数据，并在 `page.onLoad` 与本次动作不同时自动重跑 `onLoad` 刷新派生数据；后续切片将该自动刷新与显式登录同步链分离：自动刷新使用 `onLoad` 来源且只能只读更新，拒绝进入 `sourceSync` 写回组、拒绝普通写回，并保留用户已产生的成功结果与状态字段。
- 校务 0.1.16（插件仓库 `26a7a66`）：最近考试卡展示 `reviewTasks`（`filter_list` + `relatedExamId == nextExamId`）、行内删除按钮（seed `eventId`）、安排复习对话框 → `addReview` / `removeReview` 流程。
- 验收记录：[v2-0.1.16.md](acceptance/v2-0.1.16.md)。

### closeOnConfirm、match_requirements 与校务 0.1.17（2026-12-24，A4 学分页首切片）

- v2 `dialog` 新增 `closeOnConfirm`（布尔，默认 false）：为 true 时动作完成后自动关闭弹窗（安排复习保存后关闭）；false 时保持打开以便展示结果（试算弹窗）。
- flow v2 新增 `match_requirements`：输入 `input`（课程数组变量）与 `requirements`（1..12 项 `{name, credit, note?, matchers:[…]}`）；只统计已完成课程（`completed` 或 `status == '4'`），在「课程名 + 类别」中做关键词包含匹配；输出 `saveItemsAs`（每项 `name/credit/creditText/note/earned/earnedText/satisfied/matchedText/matchedCount`）与可选合计 `saveEarnedTotalAs/TextAs`、`saveRequiredTotalAs/TextAs`、`saveRemainingTextAs`（逐项满足按 `min(earned, credit)` 求和，即 v5.1.1 的 3 / 5）。
- `match_requirements` 字段白名单：步骤只接受 `id`/`op`/`input`/`requirements`/`saveItemsAs`/`saveEarnedTotalAs`/`saveEarnedTotalTextAs`/`saveRequiredTotalAs`/`saveRequiredTotalTextAs`/`saveRemainingTextAs`，且必须提供 `saveItemsAs`；每个要求项只接受 `name`/`credit`/`note`/`matchers`，出现其它键解析期以 `FLOW_INVALID`（「含未知字段」）拒绝。
- `match_requirements` 校验（解析期，失败均为 `FLOW_INVALID`）：`requirements` 须为 1..12 项数组；`name` 为非空字符串且 ≤40 字符；`credit` 为 0..100 的数值（转 double）；`matchers` 为 ≤12 项的字符串数组，每项非空且 ≤20 字符；`note` 可选，`null`/缺省按空串处理，声明时须为字符串且 ≤120 字符，非字符串或超长报 `requirements[i].note 无效`。
- `note` 语义：只透传到输出列表项的 `note` 字段，缺省为 `''`；不参与关键词匹配（只比较 `matchers`），也不影响学分统计与满足判定。
- **回归**：`test/requirement_match_op_test.dart` 5 条（v5.1.1 通识选修 3/5 与命中课程、flow 输出列表与合计、`note` 缺省空串且不参与匹配、flow 接受可选 `note` 并透传、flow 拒绝非字符串/超 120 字符 `note`），本轮实跑 5/5。
- `credit_summary` 新增输出 `saveMandatoryTotalAs`、`saveMandatoryTotalTextAs`（必修要求总学分，54 − 10.5 = 43.5）。
- 数据快照新增 `planRequirementCount`、`planRequirements`（id/name/requiredCredit/earnedCredit/passed）。
- 校务 0.1.17（插件仓库 `9aba098`）：学分页 `onLoad=refreshCredit`（credit_summary + match_requirements）重建总览（37.0/54.0、68.5%、必修 30.5/43.5、选修 6.5/10.5、在修 7.0、还差 17.0）、通识选修区（3/5、逐项与命中课程、说明）与教务培养方案要求区；安排复习对话框启用 `closeOnConfirm` 并修正标题空格。
- 验收记录：[v2-0.1.17.md](acceptance/v2-0.1.17.md)。

### 校历算子与校务 0.1.18/0.1.19（2026-12-24，A5 校历页）

- flow v2 新增 `semester_overview`：输入 `semesters`（快照）、可选 `builtin`（插件内置校历）、`now`、`activeId`、`monthIn`（保留用户已选月份）；按开始日期倒序合并同步学期与内置补充学期，输出 `saveListAs`（id/name/startDate/startShort/endShort/totalWeeks/synced/isActive/isNow/tagText/subtitle/startMonth）与 `saveMonthAs`（沿用 `monthIn` 或取 now 月份）。
- flow v2 新增 `holiday_overview`：输入 `holidays`（`{name,start,end}`）、`month`（YYYY-MM）；输出 `saveMarksAs`（该月放假日 `{date,tone:'danger'}`）与 `saveUpcomingAs`（今天之后未结束的假期，最多 8 条，`rangeText`/`daysText`，跨年标年份）。
- `calendar` 节点新增今日高亮（primary 边框）；`when var` 在 collection 行内优先取行字段、再取页面数据。
- 数据快照新增 `activeSemesterId`。
- 校务 0.1.18/0.1.19（插件仓库 `110c588`）：校历页 `onLoad=refreshCalendar` 重做（学期列表 + 「查看」跳月 + 月历 + 放假安排 + 我的日程）；0.1.19 修复切换月份时 holidays 变量缺失。
- 验收记录：[v2-0.1.19.md](acceptance/v2-0.1.19.md)。

### 页面滚动与校务 0.1.20（2026-12-24，A6 综合页）

- v2 页面：根节点为 `column`（`V2ColumnSpec`）时，`DeclarativePage` 自动用 `SingleChildScrollView`（padding 16/8/16/24）包裹，修复长页面下方内容无法滚动触达的问题；v1 `ListView` 根与 `menu` 等自带视口的节点保持原样。
- 校务 0.1.20（插件仓库 `ea72f0b`）：综合页对齐 v5.1.1（学习区四外链 `link` + 「需校园网 / aTrust」徽标、查看完整校历、特色培养 25 班、校园班车两卡 + 查看全部班次、校园电话 4 条、校园服务 4 条）；班车页重建两条线路的全部时刻与说明。
- 验收记录：[v2-0.1.20.md](acceptance/v2-0.1.20.md)。

### 分组集合、带参路由、段落与校务 0.1.21（2026-12-24，A7 创新班）

- `collection` 新增 `header`（搜索/筛选区之后、列表之前的节点数组，可读取 `count`/`groups`/`query` 统计变量）、`groupField`（按字段分组，组间班级数降序、同数按组名升序，组内保持数据原序）、`groupCountTemplate`（默认 `{{count}} 个`）、`searchFields`（1..8 个标识符，任一字段包含匹配），以及 `emptyText` 中的 `{{query}}`/`{{count}}` 替换。
- 新增 `tap` 节点：`action` + `seed`（局部变量 → 行字段）+ `children` + `radius`；行内字段（含数组对象）通过种子传给 `onSeededAction`。外部插件页在路由切换时把 seed 合并进当前页面数据，详情页可读取 `{{name}}`、段落数组等。
- 新增 `paragraphs` 节点：`bind` 指向 `{title,text}` 数组；有 `title` 渲染 accent 竖条 3px + 14px 加粗标题，正文 13px 行高 1.75、下边距 10；无 `title` 按正文渲染；空数组显示 `emptyText`。
- 新增 `icon`（白名单 Material 图标名、`size`、`tone`）、`padding`（左右上下 0..64）；`styledText` 支持 `maxLines`（1..8，超出省略）与 `cardTitle`/`meta`/`tiny` 文本样式；`panel` 支持 `paddingLeft`、`radius`；新增色调 `card`、`muted`。
- 页面 `title` 支持 `{{变量}}` 模板（`titleRef`）与 `titleSize`（12..28）；AppBar 背景跟随页面背景，`routes.back` 存在时 AppBar 返回按钮走页面内返回路由。
- `link` 新增 `variant: button|card`、`subtitle`、`icon`、`reportFailure`（默认 true；false 时打开失败静默，不显示宿主错误提示）。卡片样式对齐 v5.1.1 招生简章入口。
- 校务 0.1.21（插件仓库 `1c83cbf`）：`innovationData` flow 迁入 25 个班（14 个依托单位）的完整 name/host/summary/body/paragraphs 数据；创新班列表/搜索/分组/空态、招简卡、详情页与返回按 v5.1.1 实现；验收见 [v2-0.1.21-innovation.md](acceptance/v2-0.1.21-innovation.md)。全量 `flutter test --no-pub` 653/653。

### 综合页管理与校务 0.1.22（2026-12-24，A6 剩余）

- 新增 `manage` 节点：`label/title/hint/action/orderField/pinnedField/hiddenField/items[{id,label}]`；渲染右对齐「管理综合页」按钮并弹出 ReorderableListView 管理对话框（拖动排序、固定/取消固定、显示/隐藏、恢复默认、取消、保存）；保存时通过 `onSeededAction` 传入 `{orderField: [...], pinnedField: [...], hiddenField: [...]}` 三个列表种子。
- 新增 `managedSections` 节点：`orderField/pinnedField/hiddenField/items[{id,title,icon,children}]`；按顺序字段渲染区块，固定项优先且保持顺序，隐藏项过滤，缺失项补齐；每个区块自动渲染带图标的标题。
- `storage_read.default` 允许 JSON 标量/数组/对象（仍校验模板值）；`styledText` 新增 `small`、`bannerTitle` 样式；图标白名单补充 wifiOff/autoAwesome/directionsBus/call/locationOn/tune/pushPin/visibility 等通用名称；对话框使用与 v5.1.1 对齐的浅色 surface 叠色背景。
- 校务 0.1.22（插件仓库 `7ccf975`）：综合页 `onLoad=refreshHub` 从插件存储读取 `hub_order`/`hub_pinned`/`hub_hidden`，`saveHub` 写入三键；页面改用 `managedSections`，新增右上管理按钮、warning 访问说明图标/文案、页尾公开信息说明；模拟器验证固定/隐藏/恢复默认/跨重启；验收见 [v2-0.1.22-hub-manage.md](acceptance/v2-0.1.22-hub-manage.md)。全量 `flutter test --no-pub` 657/657。

### 综合页行级交互与校务 0.1.23（2026-12-24，A6 尾）

- 新增 `actionRow` 节点：`label/subtitle/icon/iconTone/badge/badgeTone/trailingText/trailingTone/trailingIcon/url/action`；整行可点击，`url` 支持 `http(s)`（外部浏览器）与 `tel:`（系统拨号盘）：打开失败提示「打不开浏览器，链接：<url>」，异常提示「链接：<url>」，拨号失败「拨号失败，号码：<phone>」，异常「号码：<phone>」，与 v5.1.1 一致；不声明 url 时触发 `action`。
- `sheet` 节点新增 `variant: button|row`、`subtitle`、`icon`、`trailingIcon`、`maxLines`：`row` 渲染图标+标题+副标题+尾部图标整行触发器；底部 sheet 改为透明 Scrim + 顶圆角 22、36×4 拖拽条、标题 15px 加粗、内容 gap 12，符合 v5.1.1 班车时刻样式。
- 新增 `chips` 节点（`items` 1..32 项、`tone`）：accent 10% 底/28% 边框/圆角 9/13px 600；新增 `divider` 的 `indent/endIndent/thickness`；`panel` 支持 `padding: 0` 与 `gap`；`row` 支持 `flex`（与 children 等长的 1..8 权重，Icon 仍不参与 Expanded）；通用图标补充 `openInNew`、`expandMore`、`historyEdu` 等。
- 校务 0.1.23（插件仓库 `a07b6a9`）：学习区校历入口 + 四行教务链接单卡（图标/内网徽标/副标题/open_in_new/缩进分割线）；特色培养整卡创新班入口；班车两行分别打开底部 sheet（chips 时刻与备注）；校园电话四条 `tel:` 拨号行（急诊 localHospital danger/其余 call、右侧号码）；校园服务单卡四行（名称 + accent detail + muted note + 分割线）。模拟器实测拨号跳转系统拨号盘并显示 `08162419120`；验收见 [v2-0.1.23-hub-rows.md](acceptance/v2-0.1.23-hub-rows.md)。全量 `flutter test --no-pub` 661/661。

### 分组列表与校务 0.1.24（2026-12-24，A4 学分页）

- 新增 `groupedCollection` 节点：`bind/id/dimensions[{label,field,order,tones}]/defaultDimension/initialExpanded/countTemplate/sumField/sumTemplate/emptyText/filterAllLabel/showControls/sumDecimals/sumTrimZeros/summaryTemplate/item`；自带维度分段控件（选中 accent、160ms 动画）、二级筛选 chips（`全部` + `组名 · 数量`，切换维度清空筛选）、分组折叠头（颜色圆点/标题/门数/组内 `sumField` 合计/展开箭头，初始仅 `initialExpanded` 组展开）、空态文本与逐行 item 模板渲染。`showControls`（默认 `true`）为 `false` 时隐藏这两层过滤控件（见 1.14.0 小节）；合计小数位、去尾零与组头单条 summary 见 1.15.0 小节。
- 新增 `tag` 节点（`label`、`tone` 或 `tone: {field:…}`、`toneField`；紧凑 8.5px 600/圆角 3/13% 底色，空 label 自动不渲染）与 `wrap` 节点（`children`、`spacing`、`runSpacing`，标签/metadata 行内流式布局）；`row` 新增 `flex`（与 children 等长 1..8，Icon 不参与 Expanded）；`styledText` 新增 `tileTitle`（12.5 w500）与 `micro`（9.5）样式。
- 快照 `planCourses` 新增 `natureGroup`（必修/限选/任选/其他）、`studyStatus`（已修/在修/未修）、`semesterGroup`（建议学期→实际学期→未安排）、`statusTag`、`courseTypeTone`、`creditText`、`planMetaLine`。根列为 `column` 时滚动底部使用 `bottomNavPadding(context)`，避免悬浮底栏遮挡最后内容。
- 校务 0.1.24（插件仓库 `dd4e72f`）：学分页标题「学分修读进度」19px、移除旧「返回成绩」按钮、底色默认；课程列表替换为 `groupedCollection`（按性质/按状态/按学期三维度 + 二级 chips + 折叠分组 + 课程瓦片：课程名/性质 tag/未修状态 tag/建议学期·类别/学分/成绩）。模拟器实测 20 门合成课程：性质 14/2/4、状态 14/2/4、未修组展开显示 软件工程/编译原理，切换维度清空筛选；验收见 [v2-0.1.24-credit-groups.md](acceptance/v2-0.1.24-credit-groups.md)。全量 `flutter test --no-pub` 663/663。

### 日期/时段选择器与 `date_math`（2026-12-24，A1 D-09 + 插件 0.1.25）

- `dialog.fields[]` 新增可选 `keyboard: date|time`、`min`/`max`（ValueRef 日期范围）与 `help`（选择器 helpText）；`default` 改为 ValueRef，可在弹窗打开时解析页面变量。日期字段只读并通过 `showDatePicker` 选择，范围外日期禁用，回填 `YYYY-MM-DD`；时间字段通过 24 小时 `showTimePicker` 回填 `HH:mm`；确认前校验日期/时间格式与范围。
- flow v2 新增 `date_math`：`input` 可选（缺省当前时间）、`offsetDays`（-3650..3650）、`clampMinToday`、`format: isoDate|isoDateTime`、`saveAs`；空输入输出空串，非法输入抛 `FLOW_INPUT_INVALID`。
- `exam_overview` 新增扁平输出 `saveNextDateAs` 与每条记录 `dateIso`。
- 校务插件 0.1.25：安排复习日期默认考试日前 3 天并钳制到今日，可选范围今日至考试日；开始/结束时间使用系统时间选择器。模拟器实测范围禁用、24 小时表盘、保存新增复习任务与删除清理；验收见 [v2-0.1.25-exam-date-time.md](acceptance/v2-0.1.25-exam-date-time.md)。全量 694/694。

### 通用 select 与考试学期范围（2026-12-24，A1 D-08 + 插件 0.1.26）

- 新增 `select` 节点：`label?/bind/valueField/labelField/selected/action/seedField`；从 `bind` 页面数组渲染下拉选项，允许空值选项（例如「全部考试」值为 `""`），当前值取自 `selected` 对应的页面数据，选择后以 `{seedField: value}` 调用 `onSeededAction`。
- `exam_overview` 在计算前按 `scope` 过滤考试；`semesterOptions` 与规范化 `semesterScope` 一并输出，供插件保存当前范围。
- 校务 0.1.26：考试页顶部接入「考试范围」下拉，新增 `setExamSemester` 动作；模拟器实测选项为全部 + 两学期，切换后只显示对应学期考试。验收见 [v2-0.1.26-exam-semester.md](acceptance/v2-0.1.26-exam-semester.md)。全量 696/696。

### 声明式链接内置目标与极简内置浏览器（2026-12-24）

- `link`、`actionRow` 新增可选 `target`：支持 `builtIn` 与 `external`，省略时保持 `external` 外部浏览器行为；非法值在解析期以 `VIEW_INVALID` 拒绝。`actionRow` 的 `tel:` 始终交给系统拨号盘，不受 `target` 影响；字面量 URL 的原协议校验和失败提示保持不变。
- `target: builtIn` 通过 `BrowserLinkLauncher` 打开内置浏览器，不自动跳转外部浏览器；Android 使用系统 `android.webkit.WebView`。内置浏览器提供紧凑标题/域名、加载进度、错误重试、后退、前进、刷新、关闭与右上角外部打开入口；系统返回键优先网页后退，关闭按钮直接退出浏览器路由。
- 验证：`test/declarative_hub_rows_test.dart` 覆盖 `target` 解析与非法值、默认外部、`builtIn` 内置打开及 `tel:` 拨号；`test/browser_link_policy_test.dart` 覆盖紧凑标题/域名、加载状态、工具栏、错误重试与关闭。

### 通用视图组件与 formSheet 表单（2026-12-24）

- `panel` 新增 `toneField`、`borderToneField`、`gradient`：`toneField` 从行/页面字段读取有效 tone 覆盖填充与边框；`borderToneField` 可在保持 `card`/`surface`/`neutral` 填充时，用 `accent`/`success`/`warning`/`danger`/`warm` 覆盖边框色；`gradient: true` 按 tone 生成主题渐变（`accent`/`primary` 为 hero 渐变，`card`/`surface`/`neutral` 为浅灰渐变）。`badge` 新增 `toneField`；`icon` 新增 `boxed`（38×38 圆角图标盒）；`progress` 新增 `height`（1..12，默认 8）。
- `button` 新增可选 `icon`、`enabledField`、`disabledField`、`loading`（默认 false）、`loadingField`、`height`（32..64）。`enabledField` 为 true 才可用，`disabledField` 为 true 禁用；`loading`/`loadingField` 为 true 时显示 spinner 并禁用。`tone` 为 `surface`/`neutral` 渲染 outlined，其余渲染 filled。
- 新增 `switchRow` 节点：`label`（ValueRef）、`subtitle?`、`icon?`/`iconField?`、`iconTone?`（默认 `accent`）/`iconToneField?`、`badge?`（ValueRef）、`badgeTone?`（默认 `neutral`）/`badgeToneField?`、`value?`（bool，默认 false）/`valueField?`、`enabled?`（默认 true）/`enabledField?`、`action`、`seed`（局部种子名 → 行/页面字段）、`valueKey`（默认 `value`）。切换时通过 `onSeededAction` 传入 `seed` 映射字段及 `{valueKey: 新 bool}`；没有种子回调时回退 `onAction`。`icon` 自动渲染为 38×38 圆角图标盒。
- 新增 `formSheet` 底部表单节点：触发字段 `label`、`icon?`/`iconField?`、`tone?`（默认 `accent`，`surface`/`neutral` 为 outlined）；头部 `title`、`subtitle?`；`fields`（1..8）支持 `name`/`label`/`default?`/`keyboard?`（`text`/`phone`/`number`/`otp`）/`maxLength?`（1..32）/`secret?`/`prefixIcon?`/`hint?`，页面数据更新时保留用户输入；`actions`（1..6）支持 `label?`/`labelField?`/`action`/`icon?`/`tone?`/`enabledField?`/`loadingField?`/`seedFields?`/`closeOnSuccess?`/`closeOnSuccessField?`/`countdownSeconds?`/`countdownLabel?`；反馈区支持 `infoTextField?`/`infoTone?`、`errorTextField?`/`errorTone?`、`progressField?`/`progressTextField?`、`footerText?`。`seedFields` 省略时提交全部表单字段，指定时把种子名映射到表单字段或行/页面字段；动作执行期间当前动作显示 spinner 且全部动作禁用；动作成功后 `closeOnSuccess` 为 true 或页面刷新后的 `closeOnSuccessField` 为 true 才关闭，否则保持打开；`progressField` 为数字或数字字符串时显示进度（≤0 为 indeterminate）。`formSheet` 本身不提供 `successAction` 链式动作。
- `formSheet.actions[].countdownSeconds`（1..600）与 `countdownLabel`（默认 `重新发送({{seconds}}s)`）由宿主本地按 1 秒 tick 倒计时：仅动作成功后启动，只禁用对应 action 并替换其文案；失败不启动；再次成功重置；倒计时结束恢复原 label；表单关闭或销毁时释放 timer。
- 图标白名单补充通用 token：`wifiTethering`、`warningAmber`、`verifiedUser`、`personOff`、`sms`、`refresh`、`cloudDownload`、`compareArrows`、`checkCircle`、`errorOutline`、`phoneAndroid`、`password`、`login`、`logout`、`edit`。
- 测试：`test/declarative_sources_components_test.dart` 覆盖新节点解析、动态样式、`switchRow` 种子、`formSheet` 多动作/反馈/进度/关闭与倒计时生命周期。

### 安装确认与运行授权（2026-12-24）

- 普通页面动作和用户主动同步不再二次弹窗。用户在插件商店安装/更新确认弹窗中核对发布者、制品、权限与精确源并确认后，`PluginStorePage` 显式调用 `PluginStoreService.installOrUpdate(..., permissionsConfirmed: true)`，宿主在 `plugin_consents.json` 写入 `purpose/kind="install"` 的安装授权指纹（插件 id + 发布者 keyId + **实际 registry.source** + 规范化权限/精确源快照）；`permissionsConfirmed` 默认 `false`，Agent 安装固定传 `false`，不会自动授予用户权限。权限扩展只能在新版本安装/更新弹窗再次展示并确认后生成新快照，旧快照因指纹不同失效。
- `ExternalPluginPage`、`DeclarativePluginRunPage`、持久会话恢复与后台 `background.sync` 统一检查 `hasRuntimeAuthorization`：有效安装授权，或旧版本已保存的明确 page/run 同意记录（兼容 241518d 及以前的 `plugin_consents.json` 指纹）均直接复用；不保存 Cookie/账号/令牌，也不写入插件可写 `plugin_state`。
- 无授权（旧安装无记录、撤回后、Agent 安装带权限、权限/来源/发布者变化）时页面不弹模态询问，显示非阻塞提示与「去插件管理启用」入口；插件管理第三方卡片显示「启用运行授权」按钮，用户点击后写入宿主授权指纹，返回页面自动刷新即可正常使用。卡片同时保留「撤回授权」；越权源与未授权能力继续由 `HostBroker` 拒绝。历史检查点（已被后续切片更新）：当时停用/卸载/回滚均清理授权；现行策略为停用与同范围回滚保留授权、停用清运行会话，范围变化/显式撤回/卸载失效，见〈普通动作授权复用与真实触发来源〉。
- 用户主动运行旧 `source.adapter` 的「开始同步」会直接 dryRun 预览后事务提交，不再要求「确认写回」；`DeclarativePluginRunner` 补齐文档/会话戳校验，空结果/无变更不提交且不标为成功。历史检查点（已被后续切片更新）：当时非用户发起或未声明 `sourceSync` 的一般写回动作保留每次「确认写回同步结果？」显式确认；现行策略按真实触发来源区分，明确点击直接提交，`onLoad`/`onTick`/自动后续禁止写回，确认弹窗已删除。
- 旧版已安装用户升级：已有有效 page/run 同意记录继续有效、不重复弹窗；商店确认过的安装/更新在升级后写入安装授权，页面与用户主动同步零询问；仅无任何宿主确认记录的旧安装会首次显示非阻塞启用提示，在插件管理中启用一次后持久生效，不反复弹窗。
- 验证：`test/plugin_action_consent_test.dart` 覆盖安装授权与来源一致、legacy 同意兼容、Agent/无授权非阻塞提示与管理页启用、撤回/权限变化失效、权限扩展安装确认及损坏记录回退；验收记录见 [plugin-action-consent-2026-12-24.md](acceptance/plugin-action-consent-2026-12-24.md)。

### 页面多源同步编排 `sourceSync`（2026-12-24）

- v2 页面新增可选字段 `sourceSync`：对象键为全局按钮动作 id，值为 1..16 项数组；每项必须声明非空字符串 `action`、`sourceId`、`enabledField`，可选 `label` 为用户可读数据源名称（缺省以「数据源 N」兜底，详情与状态优先显示 label）。同一 `sourceId` 可以重复出现，用于把一个来源拆成多个数据集动作；解析期不按 `sourceId` 去重，运行时只折叠完全相同的 `action + sourceId` 组合。v1 页面仍严格拒绝该字段，解析期不写任何学校规则，完全由插件 JSON 声明。
- 用户点击命中 `sourceSync` 的全局动作时优先按声明顺序读取当前页面数据 `enabledField == true` 的项，逐项串行执行 `entry.action` 对应的 flow（页面 `actions` 或插件已注册流程）；页面 `actions` 中保留同名临时映射也不会绕过编排。授权已由安装确认或管理页启用覆盖后，用户主动同步直接逐项 dryRun 预览→事务自动保存，不再出现逐项或批次「确认写回」弹窗；仍校验 data.write、来源隔离、空结果失败、事务与过期/账号戳。
- 单项 flow 失败或校验失败只记录该项失败并继续后续启用项；某项返回登录失效或网络不可用时，同一 `sourceId` 的剩余项记为「已跳过」，其他源继续。全部禁用时提示「没有启用的数据源」且不执行任何流程。整组执行期间 `syncBusy=true`，结束或异常后恢复 `syncBusy=false` 与页面非 busy 状态。
- 单项成功不提前更新全局 `lastSuccessfulSyncAt`，仅整批全部启用项实际提交成功才由宿主更新；未提交/取消/失败/部分成功绝不标为整批成功。每源短状态写入 `<sourceId>StatusLabel/Tone`，可取「同步成功/部分成功/需要重新登录/网络不可用/同步失败/未同步」，逐数据集状态可另含「已跳过」。实际写回摘要写入源级 `sourceSyncResults:[{sourceId,label,ok,partial,summary,needsLogin,offline}]`，同页逐数据集结果写入 `sourceSyncDatasetResults:[{sourceId,action,label,statusLabel,statusTone,skipped,ok,summary,needsLogin,offline}]`；`syncResultSummary/Changes` 汇总失败项标签与可读详情，SnackBar 仅一次反馈并提供「详情」底部 sheet。
- 递归动作（数据源 action 指向自身或任意 `sourceSync` 组）会被拒绝并记为失败；仅完全相同的 `action + sourceId` 去重，同一 `sourceId` 配不同 `action` 保留。登录后 `afterLoginAction` 等自动动作命中 `sourceSync` 键时也进入同一编排入口。
- 验证（当时检查点）：`test/source_sync_flow_test.dart` 覆盖解析边界、自动保存与单次反馈/详情标签、临时同名映射优先编排、全禁用提示、递归与去重、登录自动动作、缺少 data.write/空结果不成功、全局时间仅全批成功更新；其中「非 sourceSync 仍需确认」已由后续切片替换为按真实触发来源处理，见下一节。

### 普通动作授权复用与真实触发来源（2026-12-24 后续切片）

- **授权生命周期**：`PluginStoreService.setEnabled` 与 `rollback` 不再无条件 `revokePlugin`，而是按当前激活版本的发布者、来源与规范化权限快照收敛授权；同一范围的停用再启用、回滚复用原安装授权，停用仍清理运行会话。权限/来源/发布者变化清理旧范围授权；显式撤回与卸载清除授权并触发宿主会话失效；AI 安装仍不传 `permissionsConfirmed`，保持独立确认。
- **真实触发来源**：`DeclarativePage` 新增 `DeclarativeActionSource {user, onLoad, onTick, followUp}` 与 `onActionWithSource`（保留旧 `onAction` 兼容），来源由宿主调用点决定，不从插件页面数据或 seed 读取；`ExternalPluginPage` 对明确按钮/表单动作标记 `user`，页面 `onLoad`/`onTick` 分别标记真实来源，自动后续标记 `followUp`。
- **写回边界**：`user` 触发的普通写回在有效授权、`data.write`、dryRun 预览与事务保护通过后直接提交，不再显示「确认写回同步结果？」；`onLoad`/`onTick`/`followUp` 的普通写回返回 `WRITEBACK_AUTOMATIC_DENIED`。`sourceSync` 绑定到 `onLoad`/`onTick` 时在进入编排前拒绝，同名明确点击仍按 `user` 执行；其他成功动作后的 `onLoad` 自动刷新不得借 `followUp` 进入 `sourceSync` 写回组，也不得用失败结果或输出覆盖用户成功状态与短状态字段。仅用户明确触发的登录→同步链（`afterLogin*` 输出）保留 `followUp` 自动编排，非 `sourceSync` 该链写回仍被拒绝。
- **验收**：`test/declarative_components_test.dart` 验证 onLoad/onTick/同名点击的真实来源；`test/source_sync_flow_test.dart`（当前 16 条）覆盖同名点击、onTick、自动后续拒绝、`sourceSync` 绑定 onLoad 拦截与同名显式点击恢复，以及“其他成功动作后的 onLoad 自动刷新不进入写回组/不覆盖成功状态”两条回归；`test/declarative_page_sync_writeback_test.dart` 验证明确点击自动写回与旧弹窗移除；`test/plugin_action_consent_test.dart` 覆盖停用/同范围回滚复用、范围变化失效、显式撤回/卸载清理；`test/io_session_network_transport_test.dart` 覆盖指定时钟与临界过期。最终相关 13 个测试文件共 91 条通过，格式与静态分析检查无问题。

### 持久会话安全约束与恢复复核（2026-12-24，D-32）

- **宿主专用加密存储**：`AppState` 仅在宿主侧把会话写入独立 `plugin_sessions.sbk`（设备绑定 `KeyStore` + AES-GCM/`VaultFormat`，临时文件→旧主文件拷贝→原子替换）。文件与 `vault.sbk` 同目录但独立，不进入保险库明文备份、跨设备迁移包或插件可写存储；插件、页面数据、flow 输出、trace 与日志均不可读取 Cookie 或会话密文。读取/解密/格式校验失败按空会话失败关闭，无明文回退。
- **服务端有效期与范围**：只持久化服务端明确声明 `Expires` 或 `Max-Age` 的 Cookie，`session-only`（无过期时间）不落盘、不延长服务端有效期；7 天仅为宿主会话 TTL 上限，逐 Cookie 过期仍以其自身时间为准。记录按 `pluginId#session` 隔离，并严格绑定已签名发布者 `publisherKeyId`、安装来源 `source`、精确权限/源指纹（`pluginConsentFingerprint`）、当前 `PluginConsentStore` 未撤回同意、插件已安装且启用、`plugin.manifest` 的 `network.request`/`browser.session` 精确 origins 与 `vault.sbk` 容器 salt 绑定。停用、卸载、显式撤回运行授权、权限/来源/发布者变化、登出、过期、导入/恢复/销毁/切换保险库均清除运行时 Cookie 与对应持久记录，禁止恢复；同范围回滚保留授权，会话按当前身份/权限指纹继续校验。Cookie 导出、恢复与过期判断统一使用传入时钟（默认真实当前时间），不再混用真实墙钟。
- **恢复先待验证**：本地校验通过只恢复 Cookie 并进入 `authState='reauthRequired'`、`needsReauth=true`、`sessionRestorePending=true`、`authenticated=''`（保留 `authPhoneMasked`），不得直接显示已登录。插件 0.1.35 恢复 flow 必须使用已恢复 Cookie 执行已授权的服务端探测，确认成功后才发出复核信号。
- **`verifyExisting` 协议**：`session_activate` 新增可选布尔 `verifyExisting`（默认 `false`）。`true` 时省略 `input`、不接受/不记录新标识符，直接调用 `HostBroker.verifySession(pluginId)`；仅当待验证态仍存在、插件/授权指纹/保险库绑定未变化且未过期时才提升为 `authState='signedIn'`、`needsReauth=false`、`sessionRestorePending=false`、`authenticated='1'`。无待验证会话、过期、Cookie 失效或绑定变化时抛 `SESSION_VERIFY_FAILED`，flow 失败并应调用 `session_logout` 后引导重新登录。`false`/缺省保持原 `activateSession(pluginId, input)` 登录语义。
- **失败关闭与验收**：持久化、登出或复核失败的写盘错误清理运行时会话与 Cookie，不留下可恢复的旧密文；所有验收使用合成 Cookie/假插件/临时目录，覆盖 `test/plugin_session_persistence_test.dart`（设备绑定加密、记录/Cookie 过期、恢复待验证、同范围版本更新/回滚、停用/卸载/撤回/登出/切库清理）、`test/io_session_network_transport_test.dart`、`test/declarative_flow_v2_resilience_test.dart` 与 `test/plugin_action_consent_test.dart`。

### flow v2 容错、分页、多表聚合与多源来源（2026-12-24）

- `map_records` 改为顺序无关的两阶段求值：先计算全部 `path` 字段（含 `regex`/`group`/`default`/`map`/`offset`/`type`），再迭代解析 `value` 行模板（最多按字段数轮，支持依赖其它行字段/其它 `value` 字段）；循环或缺失依赖以 `FLOW_VARIABLE_MISSING` 稳定失败。新增可选 `itemsMissingAsEmpty`（输入变量/`items` 路径缺失或为 `null` 时输出 `[]`）与 `skipNonMapItems`（跳过非对象行）；`regex`/`map`/`offset` 遇到 `null` 时直接输出 `null`，不再触发类型异常。
- 模板支持可选占位符 `{{name?}}`：变量缺失或为 `null` 时解析为空串；普通 `{{name}}` 仍抛 `FLOW_VARIABLE_MISSING`，错误信息包含变量名但不含变量值。新增 `default_var`：`{"op":"default_var","input":"缺失变量名","default":标量,"saveAs":"输出变量"}`，输入缺失、`null`、空串或全空白时取默认值。
- 新增 `parse_json`：`{"op":"parse_json","input":"文本变量","saveAs":"对象变量"}`，输入上限 2 MiB，非法 JSON 抛 `FLOW_JSON_INVALID`。
- `filter_list` 扩展可选谓词：`notEquals`（标量）、`notEqualsVar`、`notEmpty`（布尔）与 `matches`（正则，≤256 字符）；缺字段按 `null` 处理，可与既有 `equals`/`equalsVar`/`contains`/`containsVar` 组合过滤坏行。
- 新增 `parse_tables`（结果写入变量）：`input` 接受 HTML 字符串或字符串数组，或 `fetch_urls` 结果中带 `body` 的对象数组（跳过 `ok:false`）；`tableSelector` 命中多张表时按 `all` 聚合或 `tableIndex: 0..20` 选择单表。`columns` 值支持字符串、1..8 项别名数组，或 `{aliases:[…],optional:true|false}`；自动在前 8 行 `th`/`td` 中定位含全部必需列的表头行，归一空白、忽略空行与「暂无数据/暂无记录/没有记录」占位行。`allowEmpty:true` 时无匹配表或无数据行返回 `[]`；`all:false` 保持严格列错误。上限 32 个文档、总 HTML 8 MiB、64 张表、10000 行。
- 新增 `parse_html_records`（结果写入变量）：`input` 同 `parse_tables` 接受 HTML 文本或 `{body}` 对象数组；可选 `itemSelector` 为字符串或 1..8 项数组（按序取每文档首个有命中的 selector，省略时每文档以 body/root 生成一条记录）；`fields` 1..32 项，按声明顺序输出对象，每项支持 `selectors`（相对 item 的后代 selector，1..8 项按序取首个非空）、`attributes`（1..8 项按序）、`textFallback`（默认 true）、`regex`/`group`（≤256，捕获组 0..9）、`optional`（默认 false）与标量/null `default`。提取顺序为 `attributes` → `value` 属性 → 归一空白文本；缺失/空串有 `default` 用默认值，否则 `optional:true` 输出 null，否则抛 `PARSER_FIELD_MISSING`。`allowEmpty` 默认 true，false 且 0 条记录抛 `PARSER_RECORD_NOT_FOUND`；上限 32 文档、8 MiB HTML、5000 条记录；非法 selector/正则解析期 `FLOW_INVALID`，trace 只记记录数。
- 新增 `http_pages`（有界分页）：`firstUrl` 与 `nextUrlTemplate` 支持普通 `{{变量}}` 模板，`nextUrlTemplate` 额外提供合成 `{{page}}` 页号；支持 `pageStart`（2..20，默认 2）、`maxPages`（1..20）、`totalPattern`（取首个捕获组作为总页数）、`stopIfContainsAny`、`headers` 与 `responseType: html|text`；至少提供 `savePagesAs` 或 `saveHtmlAs`，可选 `saveCountAs`。每次内部 GET 计入 flow 请求上限并走 `HostBroker` 的权限/精确源校验；非 2xx 抛 `FLOW_HTTP_STATUS`（仅含步骤和页号），trace 只记录页数。
- 新增 `append_list`：`inputs` 为 1..16 个变量名，缺失/`null` 输入按空列表处理，非数组报错；可选 `uniqueBy` 对对象行中非 `null` 字段按首次出现去重；结果上限 10000。
- 新增 `extract_links` 与 `fetch_urls`：`extract_links` 从 HTML 提取与 `baseUrl` 同源的 HTTPS 链接，解析相对地址、去掉 fragment，按 URL 与纯文本 label 去重并按 `includeTextAny`/`excludeUrlContains` 过滤，`max` 为 1..16，输出 `[{label,url}]`。`fetch_urls` 接受 URL/`{url,label}` 数组，`max` 为 1..16，逐项 GET 返回 `[{label,url,status,body,finalUrl,ok,error}]`；权限拒绝与预算超限整体失败，单 URL 非 2xx 或传输失败仅标记该条 `ok:false`。所有网络请求计入 flow 预算，trace 不记录 URL、请求参数或响应正文。
- 多源写回：`DeclarativeImportMapper.effectiveSourceId` 将输出 `sourceId` 短键映射为 `pluginId:sourceId`（冒号不是合法插件 ID 字符，避免与其他插件 ID 拼接碰撞）；输出不含 `sourceId` 时保持 `pluginId` 不变，兼容既有插件来源。写回预览与提交均使用同一有效 `sourceId` 生成 provenance 并按来源替换，三源数据互不覆盖。
- `session_activate` 新增可选 `verifyExisting`（布尔，默认 `false`）：`true` 时无需 `input` 变量、不传入标识符，直接调用 `HostBroker.verifySession(pluginId)` 将已恢复的待验证会话提升为 `signedIn`；`false` 保持原 `activateSession(pluginId, input)` 登录行为。复核失败由 broker 抛 `SESSION_VERIFY_FAILED` 终止 flow，不输出半成品，后续页面认证字段由宿主按会话桥返回值注入。
- 培养方案与学籍写回：`DeclarativeImportMapper` 新增可选 `planCourses`（`courseName` 必填，`courseCode/credit/planCredit/courseType/category/status/score/scoreText/semesterName/suggestedSemester/inPlan`）、`planRequirements`（`id` 必填、`name` 缺省回退 `id`，`requiredCredit/earnedCredit/passed`）与 `profile`（`studentNo/name/college/major/className/grade/education/enrollmentDate/updatedAt`，至少含 `studentNo` 或 `name`）。`profile.sourceId` 强制使用显式 effective `sourceId`、忽略插件伪造值；`updatedAt` 缺省用抓取时间。缺省或空快照保留旧培养方案与学籍，非空 `planCourses`/`planRequirements` 按既有 `Repository.merge` 整表替换，`profile` 按字段合并且保留未提交旧字段；`studentNo/major/grade` 变化会清缓存方案 PDF；事务失败时既有回滚同时恢复培养方案与学籍。多源场景由插件明确唯一 owner flow 输出这些键，宿主不猜测来源。写回结果新增 `addedPlanCourses`、`addedPlanRequirements`、`profileUpdated` 与 `hasChanges`（按写回前后快照差异统计），确认框/页面预览/成功摘要同步展示培养方案与学籍变更，零变更不追加。
- 回归：`test/declarative_flow_v2_resilience_test.dart` 覆盖 canonical 字段重排顺序无关、value 依赖链/循环、可选模板、`default_var`、缺失 items/非对象行/null 默认、`parse_json` 与 `session_activate.verifyExisting`；`test/declarative_flow_v2_batch_test.dart` 覆盖 `filter_list` 谓词、`parse_tables` 多页 `tablelist`/可选列/占位空表、`parse_html_records` 多 selector/属性-value-文本兜底/optional-default/regex、`append_list`、链接同源过滤/逐项容错及 `http_pages` 总页数与请求预算；`test/declarative_import_test.dart` 覆盖 `pluginId:sourceId` 隔离、旧来源保持以及培养方案/学籍映射、保留旧数据、无效输入不落盘、计数差异与保存失败回滚。

### when 条件取反 `varNotEquals`（2026-12-26）

- v2 `when` 节点的 `var` 条件新增 `varNotEquals`：`{"type":"when","var":"examOngoingCount","varNotEquals":0,"children":[…]}`。取值类型与 `varEquals` 相同，为文本、数字或布尔；比较口径也相同，先 `==`，再按 `toString()` 宽松比较，因此 `"0"` 与 `0` 视为相等。
- 同一个 `when` 只能取一个比较值：`varEquals` 与 `varNotEquals` 同时出现报「… 的 varEquals 与 varNotEquals 只能取一个」；两者都缺失或取值不是文本/数字/布尔时报「… 须提供文本、数字或布尔值的 varEquals 或 varNotEquals」。两种错误都是解析期 `VIEW_INVALID`。
- 变量在行字段与页面数据中都不存在或为 `null` 时，「不等于」成立并渲染子树；`varEquals` 在同样情况下不渲染。两者对同一变量的判定互为取反。
- 兼容性：`schemaVersion` 仍为 2，`varNotEquals` 是可选新增字段，未使用它的既有视图解析、渲染与 v1 文档行为不变。该能力随宿主插件协议版本 `1.1.0` 发布（见下一节）：依赖它的插件应声明 `hostRange: ">=1.1.0 <2.0.0"`；1.0.0 宿主会按未知字段在解析期拒绝（`VIEW_INVALID`，消息含「含未知字段：varNotEquals」）。
- 用途：考试页四个分组用 `varNotEquals: 0` 守卫「进行中 / 即将开始 / 时间待确认 / 已结束」，数量为 0 时整组（标题与列表）不渲染，避免出现空组标题。
- 测试：`test/declarative_components_test.dart` 新增 4 条，覆盖数值不等时渲染/相等时隐藏、文本与布尔目标值、两者同时出现解析期拒绝、缺比较值与非标量取值解析期拒绝。

### 宿主插件协议版本 1.1.0 与能力下限（2026-12-26）

- 新增集中常量 `kHostProtocolVersion`（`lib/plugins/contracts/host_version.dart`），当前值 `1.31.0`。它表示宿主提供给外部声明式插件的协议与通用能力集合，不是应用发布版本；新增向后兼容能力提升次版本号，移除或改变既有语义才提升主版本号。
- 该常量已是以下入口的默认值，不再各自硬编码 `1.0.0`：`ExternalPlugin.fromJson`/`loadDirectory`、`PluginPackage.fromDirectory`/`fromSources`/`fromArtifactJson`、宿主桥 `PluginPackageBridge.toExternalPlugin`、`PluginMarketplace`、`PluginStoreService`（`AppState` 未显式传值时即采用）。因此商店安装、离线 zip 导入、SDK 制品解析与运行时加载使用同一判定基准。
- `1.1.0` 覆盖本轮新增能力：`when.varNotEquals` 条件取反、`parse_table_grid` 表格网格解析、`pdf_text` PDF 文本抽取（另见对应小节）。
- 兼容性：既有插件声明的 `>=1.0.0 <2.0.0` 在 `1.1.0` 下继续满足，安装与运行行为不变；依赖新能力的插件应把下限写成 `>=1.1.0`。把上限写死为 `<1.1.0` 的插件会被判 `MANIFEST_HOST_INCOMPATIBLE`，错误消息带实际宿主版本，便于定位。
- 制品路径修正：`PluginPackage.fromArtifactJson` 之前固定按 `1.0.0` 校验，导致声明 `>=1.1.0` 的规范制品在解析阶段就被拒绝；现在与其余入口共用常量，`1.1.0` 制品可离线导入，声明更高下限（例如 `>=1.5.0`）的制品仍会被拒绝。
- 测试：`test/host_protocol_version_test.dart` 5 条（常量与两处默认值、原始包兼容与 `1.1.0` 接受、显式旧版本仍按旧版本判定、制品解析按 `1.1.0` 校验且不放行更高下限、包解析为运行时对象沿用默认版本）；插件商店/市场/离线包/SDK/Agent 安装/运行时探针 7 个测试文件共 44 条通过。

### flow v2 `parse_table_grid` 表格网格解析（2026-12-26，D-38）

- 新动作 `parse_table_grid`：把 HTML 表格还原成矩形网格，供课表网格、多行合并表头等场景使用。声明形如
  `{"op":"parse_table_grid","input":"pageHtml","tableSelector":"#kbtable","tableIndex":0,"headerRows":1,"skipEmptyRows":true,"allowEmpty":false,"saveAs":"grid"}`。
- 参数：`input` 为变量名，接受 HTML 文本、文本数组或 `fetch_urls` 的 `{body}` 结果（跳过 `ok:false`，最多 32 个文档、合计 8 MiB，与 `parse_tables` 一致）；`tableSelector` 必填 1..128 字符；`tableIndex` 0..20，在跨文档合并后的表列表上取值；`headerRows` 0..3，默认 0；`skipEmptyRows` 默认 true；`allowEmpty` 默认 false。
- 输出对象：`rowCount`（数据行数）、`colCount`、`header`（每列由表头行非空文本去重后用空格拼接）、`rows`（字符串二维数组，按最大列数补齐空串）、`spans`（与 `rows` 对齐的 `[colspan, rowspan]`，来源格为实际跨度，覆盖格为 `[0, 0]`）。
- 语义：`rowspan`/`colspan` 覆盖格填入来源格文本，纵向覆盖跨行递减、横向覆盖同排重复，因此下游可以按坐标直接读取；单元格内字面换行、`<br>` 与 `div`/`p`/`li` 等块级边界保留（逐行归一空白、丢弃空行、用 `\n` 连接），便于插件按行拆分多课程；全空行与只含「暂无数据/暂无记录/没有记录」的行按 `skipEmptyRows` 跳过。
- 错误：选择器无效或参数非法为 `FLOW_INVALID`；表数量或 HTML 体积超限为 `FLOW_INPUT_INVALID`；未命中表为 `PARSER_TABLE_NOT_FOUND`；无数据行且 `allowEmpty` 为 false、列数超过 64 或行数超过 5000 为 `PARSER_TABLE_INVALID`；输入变量缺失为 `FLOW_VARIABLE_MISSING`。
- 边界：宿主只做版式还原，不内置任何中文/校本词表。表头归类（课表/成绩/考试）、列语义识别、单元格多课程拆分仍由插件用 `header`/`rows` 配合 `map_records`、`filter_list`、`extract` 自行声明。
- 测试：`test/declarative_table_grid_test.dart` 11 条，覆盖跨行跨列展开与 span、合并表头去重、单元格字面换行与 `<br>`/块级边界保留、多文档 `tableIndex`、占位/空行跳过与保留、`allowEmpty` 两态、越界与非法参数、flow 端到端 `extract` 按坐标取值、解析期参数校验。

### flow v2 `parse_table_index` 表格枚举（2026-12-26，D-38/S-31）

- 新动作 `parse_table_index`：按要求枚举页面上所有表格的概要，供插件先按表头分类、再用同一 `index` 调 `parse_table_grid` 取网格。声明形如
  `{"op":"parse_table_index","input":"pageHtml","tableSelector":"table","headerRows":1,"includeEmpty":false,"allowEmpty":false,"saveAs":"tables"}`。
- 输出对象：`count` 与 `tables[]`，每项含 `index`、`id`、`className`、`rowCount`、`colCount`、`header`（各表头行非空文本去重拼接）、`headerText`（`header` 用空格连接的检索文本）。
- `index` 与 `parse_table_grid.tableIndex` 使用同一「跨文档、同选择器、文档顺序」的匹配序列，插件可以直接把分类结果传给网格解析；`headerRows` 0..3（默认 1），`includeEmpty` 只决定是否列出无数据行的表、不改变 `index`，`allowEmpty` 决定无匹配表时返回 `count: 0` 还是 `PARSER_TABLE_NOT_FOUND`。
- 边界：宿主只做版式枚举，不内置任何中文/校务词表或打分阈值。分类由插件用自己的关键词（例如对 `headerText` 做 `filter_list contains`）声明；`rowCount` 已排除占位行（暂无数据/暂无记录/没有记录）。
- 上限与错误同 `parse_table_grid`：32 个文档 / 8 MiB HTML / 64 张表 / 5000 行 / 64 列，超限 `FLOW_INPUT_INVALID` 或 `PARSER_TABLE_INVALID`，非法参数与选择器 `FLOW_INVALID`。
- 测试：`test/declarative_table_index_test.dart` 8 条（枚举顺序与下标、`includeEmpty` 不改变下标、合并表头与 `headerRows: 0`、多文档合并、`allowEmpty` 两态、库层与解析期非法参数、flow 端按 `headerText` 选表后取网格、空页面 `count: 0`）。

### 宿主插件协议版本 1.21.0：通用表格分类、课表解析与 `select.maxWidth`（2026-12-28，S-31/S-32）

- `table_classify`：按表头关键词打分判定表格用途，阈值与 v5.1.1 `GenericTableParser.classify` 完全一致（只读前 3 行非覆盖格文本）：
  课表＝`星期一`/`周一` +3、`星期日`/`周七`/`周日` +3、`节次` +2、`星期` +1，`>=4` 判课表；
  成绩＝`成绩` +3、`学分` +2、`绩点` +3、`课程名称`/`课程名` +1，`>=3` 判成绩；
  考试＝`考试时间` +3、`考试地点`/`考场` +3、`座位号` +2，`>=3` 且严格高于成绩分时判考试。三者都不满足为 `unknown`。
  声明形如 `{"op":"table_classify","input":"pageHtml","tableSelector":"table","tableIndex":0,"all":false,"allowEmpty":false,"saveAs":"kind"}`；
  单表输出 `{"index":0,"kind":"timetable","scores":{"timetable":9,"grades":0,"exams":0}}`，`all: true` 输出 `{"count":N,"tables":[…]}`（`index` 与 `parse_table_grid.tableIndex` 同一匹配序列）。
- `parse_timetable_table`：在表头前 5 行内定位含 `星期`/`周一` 的行，按 `星期一`…`周日`/`周天` 建立星期列；数据行首格用 v5.1.1 `parseSlots` 解析节次（缺省 1..1），每个星期列单元格按换行或 2+ 空白拆分：首行课程名，含「周」且带数字的行解析周次（缺省 `[1]`），含楼/室/馆/场/中心或 `字母?数字-数字` 的行作地点，其余首条作教师；课程名含「星期」/「节次」的单元格跳过。
  输出 `{"courseCount":N,"sessionCount":M,"courses":[{"id":"mx-…","semesterId","name","teacher"}],"sessions":[{"id":"mxs-…","courseId","semesterId","weekday","startSlot","endSlot","weeks":[1,…],"location","teacher"}]}`；id 由 `stableId` 生成，同输入稳定复现。`rowspan`/`colspan` 覆盖格不重复生成时段。
- `cellBlockSelector`（协议 1.28.0 追加，可选）：`parse_timetable_table` 与 `parse_timetable_tables` 可按插件声明的相对单元格 CSS 选择器把一个星期列单元格拆成多个课程块；未声明时行为与本小节描述一致，参数与错误语义见「宿主插件协议版本 1.28.0」小节。
- `select.maxWidth`：视图 `select` 新增可选宽度上限（24..1200，整数或小数）。紧凑形态覆盖内建上限（无图标 118、有图标 188），普通形态在声明时收窄并左对齐；缺省渲染与 1.20.0 一致。
- 边界与错误：宿主不内置学校域名、校名、校历或任何中文业务词表，`tableSelector`/`tableIndex`/`semesterId` 全部由插件声明；无匹配表为 `PARSER_TABLE_NOT_FOUND`，缺少星期表头/星期列、行数/列数/课程/时段超限为 `PARSER_TABLE_INVALID`（`allowEmpty: true` 时前者返回空结果），非法参数与选择器为 `FLOW_INVALID`。
- 测试：`test/generic_table_flow_test.dart` 11 条（打分与阈值、同分优先级、只读前 3 行、枚举下标、单元格拆分与默认值、前 5 行表头、rowspan 去重、周天别名、id 稳定性、flow 端两个算子、错误码与 `allowEmpty`）；`test/declarative_select_max_width_test.dart` 3 条（解析边界、紧凑宽度覆盖、普通形态收窄）；`test/host_protocol_version_test.dart` 同步断言 `1.21.0`。

### 宿主插件协议版本 1.22.0：`calendar.markLabels` 日格标签与等高占位（2026-12-28，L-13）

- `calendar` 视图节点新增可选布尔 `markLabels`（缺省 `false`）；`marks` 列表的每一项除原有 `date`（`YYYY-MM-DD`）与 `tone` 外可附通用文本 `label`（如 `{"date":"2027-01-01","tone":"danger","label":"休"}`）。宿主只负责按声明渲染，不内置任何节假日名称、日期或「休」字。
- `markLabels` 为 `true` 时采用固定结构的日格：
  - 上层固定 `26×26` 圆底：今日为 `primary` 实底白字、带非空 `label` 的 mark 为对应 `tone` 色 13% 透明圆底与同色 w700 文字、普通日为透明底 `onSurfaceVariant`（textSecondary 口径）w400 文字；日期字号 `11.5`、`height: 1`。
  - 下层固定 `10px` 高度槽位：有非空 `label` 时显示 `8px`、`height: 1.2`、`w600`、tone 色的标签文字；无标签但该日有普通 tone mark 时仍居中显示原 `5×5` 圆点；既无标签也无 mark 时留空占位。三种分支外层高度恒为 10px，`GridView` `mainAxisExtent` 为 40（`26 + 10 = 36` 内容，四周留 4dp 内余量），与 v5.1.1 `_DayCell` 的 `40px` 高度一致。
  - `markLabels` 为 `false` 或省略时，沿用原「13px 日期 + 3px 间距 + 5px 圆点」与今日/选中态背景框，既有插件视图逐像素不变。
- 非法 `markLabels`（非布尔值）在解析期以 `VIEW_INVALID` 拒绝；`marks` 项未提供 `label` 或 `label` 为空串/null 均按无标签处理，不会报错。
- 依赖该能力的插件必须声明 `hostRange: ">=1.22.0 <2.0.0"`，避免 `<1.22.0` 宿主按未知字段拒绝。
- 专测：`test/declarative_calendar_mark_labels_test.dart`（解析校验、协议门禁、假日标签与普通圆点共存、无标签占位高度一致、legacy 圆点模式不变）。

### 宿主插件协议版本 1.23.0：flow v2 `random_string` 受限随机串（2026-12-28，S-54）

- 新动作 `random_string`：生成随机字母数字串，服务 CAS 等口令盐/一次性口令的 64 位前缀场景。声明形如
  `{"id":"salt","op":"random_string","length":64,"saveAs":"casSalt"}`。
- 参数：`length` 可选整数，范围 1..256，缺省 `64`；越界、非整数（含 `"64"`、`64.0`、布尔）在解析期以 `FLOW_INVALID` 拒绝。`saveAs` 必填，必须是合法变量名（`^[a-z][a-zA-Z0-9]*$`），缺失或非法同样在解析期拒绝。
- 字符集固定：`0-9A-Za-z` 共 62 个 ASCII 字符（`kRandomStringCharset`）。插件不能传 `charset`/`alphabet`/`characters`/`regex` 等自定义字符集字段，传入即按未知字段以 `FLOW_INVALID` 拒绝；宿主也不接受大小写开关等变体。
- 随机源固定 `Random.secure()`（`lib/plugins/runtime/random_string.dart`），使用 `nextInt(62)` 的均匀取值，不引入取模偏差；纯函数层允许测试注入 `Random` 复现，生产路径不注入。
- 隐私：生成值只写入 `saveAs` 变量，`vars` 是解释器私有状态；broker trace 只记录 `{type:"random_string", step, name, length}`，不记录生成值，宿主不打印、不落盘。需要输出到流程结果时必须由插件显式声明 `emit`，宿主不做隐式透出。
- 兼容性：`random_string` 只登记在 flow v2 能力集合（`kFlowOperationsV2`），schemaVersion 1 流程使用它仍报 `FLOW_UNKNOWN_OP`。依赖该操作的插件必须声明 `hostRange: ">=1.23.0 <2.0.0"`；`1.22.0` 宿主会按未知操作码拒绝，声明更高下限（如 `>=1.32.0`）的插件在当前 `1.31.0` 宿主被判 `MANIFEST_HOST_INCOMPATIBLE`。
- 专测：`test/random_string_flow_test.dart` 21 条（字符集唯一性与 62 位长度、1/2/63/64/255/256 边界、缺省 64、连续生成不重复、越界 `ArgumentError`、注入随机源可复现、解析期长度与 `saveAs` 拒绝、未知字段拒绝、v1 未知操作码、v2 集合登记、`saveAs` 写入与 `emit`、两次运行独立、trace 不含生成值、零 `print` 输出、协议门禁两向）；`test/host_protocol_version_test.dart` 同步断言当前协议值 `1.31.0`。

### 宿主插件协议版本 1.24.0：`extract.optional` 支持 `format: json`（2026-12-28，S-02）

- 能力：`extract` 在 `format: "json"` 下也能声明 `optional: true`，用于「按路径取一个可能不存在的字段」这类读取。声明形如
  `{"id":"body","op":"extract","input":"pages","format":"json","path":"0.body","optional":true,"default":"","saveAs":"body"}`。
- 三条缺失路径统一回退到 `default`（缺省 `""`）：路径键不存在、数组下标非整数或越界、路径中间节点不是 `Map`/`List`。路径存在但值为 `null` 时沿用既有「值为空」回退，写 `default`。
- 未声明 `optional` 时行为与 1.23.0 完全一致：仍抛 `FLOW_EXTRACT_NOT_FOUND`，错误消息区分「JSON 路径不存在」「JSON 数组索引无效」「JSON 路径中间节点不是容器」「提取结果为空」四类。
- 边界：`default` 必须与 `optional: true` 同时出现且为标量，`format: html` 仍拒绝 `optional`（HTML 选择器缺失不属于可降级路径，宿主不把「选择器没命中」变成空串）；`path` 语法与 1.23.0 相同，仍是 ≤512 字符的点号段序列。
- 兼容性：依赖该组合的插件必须声明 `hostRange: ">=1.24.0 <2.0.0"`；`1.23.0` 宿主在解析期以 `FLOW_INVALID`（消息含「extract.optional 仅支持 format: regex/json」）拒绝，不会运行到取值阶段。只用 `format: regex` 的既有插件不受影响。
- 典型用法（S-02 站点探测）：探测结果每一行由宿主 `fetch_urls` 写入，`status`/`ok`/`finalUrl`/`body` 在「拿不到页面」的分支上不保证有值；把这四处声明为可选后，缺字段的探测结果会落到「离线/未命中」结论，而不是整段流程以提取失败中断。
- 专测：`test/match_records_runtime_test.dart` 的 `extract.optional` 组扩到 6 条（regex 三态、json 缺失键/越界/中间节点非容器回退、值为 `null` 回退、未声明 optional 时三种原因仍失败、解析期非法组合含 `format: html` 拒绝）；`test/host_protocol_version_test.dart` 同步断言当前协议值 `1.31.0`。

### 宿主插件协议版本 1.25.0：flow v2 `semester_terms` 与 `calendar_terms`（2026-12-28，S-10/S-20）

- `semester_terms`：只读本地输入，不发起网络请求。声明形如
  `{"id":"terms","op":"semester_terms","semester":"semesterId","page":"timetableHtml","now":"nowIso","studentId":"studentId","studentIdYearDigits":4,"minEnrollmentYear":2015,"historyYears":3,"saveXnmAs":"xnm","saveXqmAs":"xqm","saveSourceAs":"termSource","saveTermsAs":"termOptions","saveSemesterIdAs":"semesterIdOut"}`。
- 学期解析优先级与 v5.1.1 一致：先用 `semester` 变量的 `yyyy-(yyyy+1)-idx` 反推 `xnm/xqm`；否则读 `page` HTML 的 `select#xnm/xqm` 选中项（无 `selected` 取第一项），再回退 `input#xnm/xqm`；最后按本地月份分界，8 月及以后取当年秋季，其他月份取上一年春季。`termSource` 分别为 `semester`/`page`/`month`。
- 默认 `indexCodes` 为 `["3","12","16"]`，序号映射为 1↔3、2↔12、3↔16；其他数值沿用 v5.1.1 的兜底（不大于 3 记第一学期，其余记第二学期）。`termOptions` 每项含 `xnm`、`xqm`、`index`、`semesterId`，按学年降序、同一学年秋在前春在后。
- 枚举入学年优先取 `studentId` 开头 `studentIdYearDigits` 位数字（默认 4），且必须落在 `minEnrollmentYear..当前学年`；否则回退 `当前学年-historyYears`（默认 3）。当前学年只补已开始学期：`xqm` 为第二学期时先加秋季，再加当前学期。
- `calendar_terms`：按声明顺序尝试 1..8 个候选请求，任一候选返回至少一条有效学期即停止。声明形如
  `{"id":"calendar","op":"calendar_terms","candidates":[{"url":"https://example.test/xtgl/index_cxXqlb.html","method":"POST","form":{"xnm":"","xqm":""},"headers":{"Referer":"https://example.test/xtgl/index_cxXqlb.html"}},{"url":"https://example.test/xqlb/xqlb_cxXqlb.html"}],"saveTermsAs":"calendarTerms","saveSourceAs":"calendarSource"}`。
- 默认列表字段为 `xqlbList`/`items`/`rows`，学年、学期、开学日、结束日字段候选分别为 `xnm`、`xqm`、`xqkssj`/`qsrq`/`startDate`、`xqjssj`/`jsrq`/`endDate`；均可用 `listFields`、`xnmFields`、`xqmFields`、`startFields`、`endFields` 覆盖。非 2xx、非 JSON、根不是对象、列表字段缺失或不是数组都继续尝试下一候选；列表为空也继续。
- 输出每项含 `xnm`、`xqm`、`index`、`semesterId`、`name`、`startDate`、`endDate`、`totalWeeks`。默认名称模板为 `{xnm}-{nextYear}学年{label}学期`，可用 `{xnm}`/`{nextYear}`/`{index}`/`{label}`/`{xqm}`；`indexCodes`、`termLabels` 也可覆盖。宿主不内置学校域名、接口路径、校名或校历常量。
- 日期按本地日期解析，接受 `2026-09-07`、`2026/9/7`、`2026年9月7日` 等分隔形式；只校验月 1..12、日 1..31，超出当月天数的日期交给 `DateTime` 归一化。周数为 `ceil(结束日-开学日天数/7)`，默认夹在 16..26；无结束日取 `defaultWeeks`（默认 20）。`xnm` 非数字会使当前候选整体失败并尝试下一候选，与 v5.1.1 外层 `try/catch` 一致。
- `allowEmpty` 默认 `true`：所有候选都没有有效学期时写空数组、`source` 为 `-1`；设为 `false` 时抛 `FLOW_RESPONSE_INVALID`。候选数量、方法/请求体组合、模板占位符、字段列表与周数范围均在解析期拒绝非法值。两个 op 只登记在 flow v2 能力集合，schemaVersion 1 使用报 `FLOW_UNKNOWN_OP`。
- 兼容性：依赖这两个 op 的插件必须声明 `hostRange: ">=1.25.0 <2.0.0"`；1.24.0 宿主会按未知操作码拒绝，不会运行到请求阶段。
- 专测：`test/academic_terms_flow_test.dart` 20 条，覆盖日期解析、学期 id/页面/月份三级优先级、8 月边界、学号反推与倒序枚举、当前学期补齐、自定义代码、无网络断言、校历默认/自定义字段、候选 404/非 JSON/空列表/错误结构回退、`allowEmpty` 两态、名称模板与周数 clamp；`test/host_protocol_version_test.dart` 同步断言 `1.25.0`。

### 宿主插件协议版本 1.26.0：flow v2 `parse_timetable_tables` 整页课表扫描（2026-12-28，S-31/S-32）

- 新动作 `parse_timetable_tables`：输入一整页 HTML（HTML 文本、文本数组，或 `fetch_urls` 的 `[{body}]` 结果），按 `table_classify` 同一阈值遍历候选表，只解析判定为课表、或未判定用途但含星期表头的表，输出汇总课程/时段与来源表下标、计数。声明形如
  `{"id":"kb","op":"parse_timetable_tables","input":"matrixPages","tableSelector":"table","headerRows":5,"semesterId":"{{activeSemesterId}}","allowEmpty":false,"saveAs":"scanTimetable"}`。
- 参数：`tableSelector` 1..128 字符，缺省 `table`；`headerRows` 为 1..5 整数，缺省 `5`，决定星期表头在前几行内定位（上限仍是 v5.1.1 `scanPage`/`parseTimetable` 的前 5 行范围）；`semesterId` 为不超过 128 字符的文本，支持 `{{var}}` 模板；`allowEmpty` 缺省 `false`。
- 输出：`{"tableCount":N,"timetableCount":M,"courseCount":C,"sessionCount":S,"sources":[{"index","courseCount","sessionCount"}],"courses":[…],"sessions":[…]}`。`sources.index` 与 `table_classify`、`parse_table_grid.tableIndex`、`parse_table_index.index` 使用同一「跨文档、同选择器、文档顺序」匹配序列；`courses`/`sessions` 的字段、id 生成规则与 `parse_timetable_table` 完全一致，跨表重复的同一课程或同一时段按 id 去重，`sources` 仍逐表记录各自贡献的行数。
- 行为：分类打分仍只读前 3 行；成绩表与考试表按分类结果跳过，分类为 `unknown` 的表再按前 `headerRows` 行复核星期表头，命中才按课表解析，因此表头落在第 4、5 行的课表也能被扫描，结果与 `parse_timetable_table`（默认同样扫 5 行）一致；`rowspan`/`colspan` 覆盖格不重复出时段；`<br>` 与块级包装保留为换行；节次缺省 `1..1`、周次缺省 `[1]`；课程名含「星期」/「节次」的单元格跳过。全部规则与 `parse_timetable_table` 共用同一实现，不新增第二套阈值。
- 错误：没有候选表为 `PARSER_TABLE_NOT_FOUND`（`allowEmpty: true` 时返回 `tableCount: 0` 的空结果）；候选表全部不是课表、或课表表没有可解析行为 `PARSER_TABLE_INVALID`（`allowEmpty: true` 时返回空数组，`tableCount` 仍是候选表数）。64 表、32 文档、8 MiB HTML、5000 行、64 列、2000 课程、5000 时段上限照旧，超限为 `FLOW_INPUT_INVALID` 或 `PARSER_TABLE_INVALID`；参数非法为 `FLOW_INVALID`；输入变量缺失为 `FLOW_VARIABLE_MISSING`。上限与越界不属于空态，`allowEmpty` 不放宽它们。
- 用途：把既有 flow 里已经是 HTML 的页面变量（例如矩阵门户与功能页）直接接上「扫描所有表再取课表」，不需要动态 `tableIndex`、不需要新增导入 UI，也不引入学校域名、接口路径或固定表位；宿主只做通用分类与网格还原。
- 兼容性：只登记在 flow v2 能力集合（`kFlowOperationsV2`），schemaVersion 1 流程使用它报 `FLOW_UNKNOWN_OP`；依赖该操作的插件必须声明 `hostRange: ">=1.26.0 <2.0.0"`，1.25.0 宿主按未知操作码拒绝。
- 专测：`test/generic_table_flow_test.dart` 新增 11 条（整页混合成绩/考试/课表、无表与无课表两态、重复星期列与跨行跨列、表数与行数超限、缺省值与 malformed HTML、`headerRows` 收窄、多文档合并去重、表头落在第 4/5 行、默认周次与显式 `1周` 同键去重、flow 端 `semesterId` 模板与 trace 不泄露课程名、解析期参数校验与空输入）；`test/host_protocol_version_test.dart` 与 `test/random_string_flow_test.dart` 同步断言 `1.26.0`。

### 宿主插件协议版本 1.27.0：`row.mainAxisAlignment` 行主轴对齐（2026-12-28）

- `row` 视图节点新增可选字符串 `mainAxisAlignment`（`start`/`center`/`end`，缺省 `start`），用于控制水平主轴对齐；缺省或未声明时保持 1.26.0 的渲染行为完全不变。字段规则与示例见下文「row 主轴对齐 mainAxisAlignment」章节。
- 兼容性：依赖该参数的插件必须把 `hostRange` 下限声明为 `">=1.27.0 <2.0.0"`。`1.26.0` 及更早宿主不识别该字段，会按未知字段在视图解析期以 `VIEW_INVALID` 拒绝；声明 `>=1.27.0` 下限的插件在 `1.26.0` 宿主加载时直接被判 `MANIFEST_HOST_INCOMPATIBLE`。
- 专测：`test/host_protocol_version_test.dart` 断言常量、商店/市场/`PluginPackage` 默认版本均为 `1.31.0`，覆盖 `>=1.27.0` 在 `1.26.0` 宿主被拒与在当前宿主通过，以及含 `row.mainAxisAlignment` 的视图解析通过；`test/random_string_flow_test.dart` 当前协议断言同步到 `1.31.0`（更高下限拒绝用例改到 `1.32.0`）。

### 宿主插件协议版本 1.28.0：课表单元格块与列表行解析（2026-12-28，S-14）

- `parse_timetable_table` 与 `parse_timetable_tables` 新增可选 `cellBlockSelector`（字符串，1..128 字符）。声明后，宿主对每个命中的星期列单元格先按该 CSS 选择器取相对单元格的子块，逐块读取保留 `<br>`/块级换行的文本并解析课程；没有子块命中时回退整格解析，未声明时行为与 1.27.0 完全一致。声明形如
  `{"id":"kb","op":"parse_timetable_table","input":"pageHtml","tableSelector":"#kbtable","tableIndex":0,"headerRows":1,"cellBlockSelector":".kbcontent","semesterId":"{{term}}","allowEmpty":false,"saveAs":"timetable"}`；`parse_timetable_tables` 的同名参数语义相同。
- **选择器由插件提供**：`cellBlockSelector` 是插件声明的 CSS 选择器，宿主对单元格元素做相对查询（`querySelectorAll`），只负责按块切分与逐块解析；宿主不内置 `.kbcontent`、`.kbcontent1`、`div` 或任何校本文档结构。未声明或选择器不匹配任何子块时回退整格解析，既有行为不变。
- **块解析语义**：命中子块后逐块套用与整格相同的 `parseTimetableCell` 规则（首行课程名、含「周」且带数字的行解析周次、地点/教师判定同整格）；文本为空的块跳过，解析不出课程的块跳过；只要命中至少一个子块，就不再回退整格解析。同一格内的多个块各自生成课程/时段，`mx-`/`mxs-` id 仍由 `stableId` 生成，缺省节次 `1..1`、缺省周次 `[1]`。
- 新增 `parse_timetable_rows`：把列表型课表的行数组归一化为课程/时段。行字段为通用名称 `name`/`courseName`、`weekday`、`slots`，可选 `teacher`、`location`、`weeks`；`weekday` 接受 1..7、`星期一`/`周一` 或单个星期字（`一`…`日`/`天`），`slots` 接受正整数、`{startSlot,endSlot}`（均为正整数且 `endSlot >= startSlot`）或 `1-2节` 等文本，`weeks` 接受周次文本（如 `1-16周`）或 1..60 的整数数组。输出与 `parse_timetable_table` 相同的 `courseCount/sessionCount/courses/sessions`，id 仍由 `stableId` 生成，缺省周次为 `[1]`。声明形如
  `{"id":"list","op":"parse_timetable_rows","input":"kbListRows","semesterId":"{{term}}","allowEmpty":false,"saveAs":"timetable"}`。
- 行过滤：输入数组中的非对象项跳过；缺少课程名（`name`/`courseName` 归一后为空）、缺少合法 `weekday` 或 `slots` 的行按 v5.1.1 列表解析语义跳过，不报错。
- 列表回退的推荐接线：插件先用 `parse_tables` 以 `tableSelector`（例如校本列表容器）和列别名把行映射成上述通用字段，再调用 `parse_timetable_rows`；`#kblist`、列表表头别名与列位置全部留在插件 JSON，宿主不读取任何页面固定选择器。
- 允许键：`parse_timetable_table`/`parse_timetable_tables` 的 `cellBlockSelector` 与 `parse_timetable_rows` 的 `id`/`op`/`input`/`semesterId`/`allowEmpty`/`saveAs` 之外出现未知键，解析期以 `FLOW_INVALID`（「含未知字段」）拒绝。
- 错误（解析期）：`cellBlockSelector` 非字符串、空串或超过 128 字符为 `FLOW_INVALID`（消息分别为 `parse_timetable_table.cellBlockSelector 须为 1..128 字符` / `parse_timetable_tables.cellBlockSelector 须为 1..128 字符`）；`parse_timetable_rows.semesterId` 非文本或超过 128 字符、`allowEmpty` 非布尔为 `FLOW_INVALID`。
- 错误（运行期）：`cellBlockSelector` 语法非法（宿主查询抛错）为 `FLOW_INVALID`「cellBlockSelector 无效」；`parse_timetable_rows` 输入变量缺失为 `FLOW_VARIABLE_MISSING`，输入既非 `null` 也非数组为 `FLOW_INPUT_INVALID`「parse_timetable_rows 输入须为行数组」，`saveAs` 与已输出名重复为 `FLOW_INVALID`「输出名称重复」；行数超过 10000、课程/时段数量超限、没有可解析行且 `allowEmpty:false` 为 `PARSER_TABLE_INVALID`（空结果文案「课表列表为空」，`allowEmpty:true` 返回空数组）。
- 兼容性：两项能力随协议 `1.28.0` 提供，依赖它们的插件 `hostRange` 下限应写 `">=1.28.0 <2.0.0"`；未声明 `cellBlockSelector` 或未调用 `parse_timetable_rows` 的既有插件不受影响。
- 专测：`test/generic_table_flow_test.dart` 新增 `cellBlockSelector` 多课程拆分、flow 透传、列表行归一化、flow 输出与 `parse_tables → parse_timetable_rows` 的 `#kblist` 合成链路（该文件当前 32 条，本轮实跑 32/32）；该切片当时由 `test/host_protocol_version_test.dart` 与 `test/random_string_flow_test.dart` 同步断言 `1.28.0`，当前协议断言已随 `1.31.0` 更新。

### 宿主插件协议版本 1.29.0：flow v2 `scan_generic_page` 通用页面扫描（2026-12-28，S-34）

- 新动作 `scan_generic_page`：输入一整页 HTML 或页面数组，按 `table_classify` 同一表头打分规则分类并聚合课表、成绩与考试。输入可以是 HTML 文本、文本数组，或 `fetch_urls` 的 `[{body, ok}]` 结果；`ok: false` 的结果跳过，文档数上限 32，合计 HTML 上限 8 MiB，候选表上限 64。
- 参数：`tableSelector` 为 1..128 字符，缺省 `table`；`semesterId` 为不超过 128 字符的文本，支持 `{{var}}` 模板；`cellBlockSelector` 为可选相对单元格 CSS 选择器（1..128 字符），只传给课表单元格拆分，语义与 1.28.0 的 `parse_timetable_table` 相同；`saveAs` 必填。声明形如
  `{"id":"scan","op":"scan_generic_page","input":"matrixPages","tableSelector":"table","semesterId":"{{activeSemesterId}}","saveAs":"scan"}`。
- 输出：`tableCount`、`detectedKinds`、`courseCount`、`sessionCount`、`gradeCount`、`examCount`、`courses`、`sessions`、`grades`、`exams`。`detectedKinds` 只列识别出的 `timetable`/`grades`/`exams`，按页面和表顺序排列，不包含 `unknown`；`courses`/`sessions` 字段与 `parse_timetable_table` 完全一致，成绩 id 为 `mxg-…`，考试 id 为 `mxe-…`，考试日期输出 `yyyy-MM-dd`。
- 行为：分类只读前 3 行；成绩表在前 8 行内定位同时含「课程」「成绩」的表头，考试表在前 8 行内定位含「课程」的表头；列别名、跳过规则、日期时间拆分和稳定 id 对齐 v5.1.1 `GenericTableParser.parseGrades`/`parseExams`/`scanPage`。课表解析复用既有 `parse_timetable_table` 实现，表头扫描仍为前 5 行，`rowspan`/`colspan` 覆盖格不重复生成时段。未知表跳过；同一页面或跨页的重复记录按 v5.1.1 `_absorbScan` 的拼接语义保留，不擅自去重。
- 错误：输入变量缺失为 `FLOW_VARIABLE_MISSING`；输入不是 HTML 文本、文本数组或含 `body` 的对象、文档数超过 32、HTML 合计超过 8 MiB、候选表超过 64 为 `FLOW_INPUT_INVALID`；选择器或参数非法为 `FLOW_INVALID`；`saveAs` 与已输出名重复为 `FLOW_INVALID`「输出名称重复」；表格行数/列数、课程/时段数量超限沿用 `PARSER_TABLE_INVALID`。
- 用途：把矩阵门户与功能页这类已经存在 HTML 变量的页面直接接入通用扫描，不需要插件逐个猜表类型或固定表位，也不需要新增网络请求。宿主不内置学校域名、表头、表数量或接口路径。
- 兼容性：只登记在 flow v2 能力集合（`kFlowOperationsV2`），schemaVersion 1 流程使用它报 `FLOW_UNKNOWN_OP`；依赖该操作的插件必须声明 `hostRange: ">=1.29.0 <2.0.0"`，`1.28.0` 宿主按未知操作码拒绝。
- 专测：`test/generic_page_scan_test.dart` 的纯函数用例覆盖混合课表/成绩/考试页面、未知表跳过、多页拼接、`tableSelector`/`cellBlockSelector` 与超限拒绝；flow 合成用例覆盖变量输入、`fetch_urls` 结果、学期模板、trace 不含课程名、解析期参数拒绝与 v1 能力门禁。

### 宿主受控 HTTP 会话：默认头与重定向策略（2026-12-26，S-49）

- `IoSessionNetworkTransport` 统一默认值：`kHostHttpMaxRedirects = 8`（构造参数缺省值，与 v5.1.1 `send(maxRedirects: 8)` 对齐）与 `kHostHttpDefaultAccept = "text/html,application/json,*/*"`；每跳都重新设置 UA、`Accept`，无请求体时补 `Accept-Encoding: gzip, deflate`，调用方显式头优先。
- 手动重定向：`followRedirects=false` 逐跳处理 301/302/303/307/308，相对 `Location` 按当前地址解析，每跳吸收 `Set-Cookie`；303 改为 GET 并清空表单/JSON 体；301/302 的 POST 同样改 GET（v2 既有语义，v5.1.1 只对 303 改写，矩阵 S-49 因此仍记「部分」）；307/308 保留方法与请求体。
- 安全与上限：每跳校验目标为 HTTPS（测试回环可显式放开 HTTP）且无 userInfo；跨源跳转清除 `Authorization`/`Referer`/`Origin`/`x-csrf*`；缺失 `Location` 或超过跳数上限抛 `SESSION_TRANSPORT_REDIRECT`，不安全目标抛 `SESSION_TRANSPORT_UNSAFE_URL`。
- 测试：`test/io_session_redirect_policy_test.dart` 6 条，用真实回环 HTTP 覆盖默认 8 跳与 `Accept`、303 改 GET 清体、307 保留方法与体、9 次请求后稳定失败、同源保留/跨源清除 `Authorization`、跨跳 Cookie 生效。
- `request` 新增可选 `redirectMethodPolicy`：`browser`（默认，301/302/303 的 POST 改 GET 并清空请求体）或 `strict`（对齐 v5.1.1：只有 303 改 GET，301/302/307/308 保留方法与请求体）。其他取值解析期 `FLOW_INVALID`；该策略经 `HostBroker` 透传到 `TransportRequest.redirectMethodPolicy`，由宿主传输决定改写信道，v1 流程仍不接受该字段。

### 宿主 HTTP 响应字符集识别与中文解码（2026-12-26，S-51）

- `lib/plugins/runtime/http_charset.dart`：
  - `charsetFromContentType`：从 `Content-Type` 提取 `charset=`（支持引号与大小写混合）。
  - `charsetFromHtmlMeta`：在响应前 4 KiB 内识别 `<meta charset=…>` 与 `<meta http-equiv="Content-Type" content="…charset=…">` 两种声明。
  - `decodeHttpBody`：按「响应头 → meta → UTF-8」确定字符集；声明字符集优先于正文 meta，未知字符集仍按 UTF-8 尝试。
- 中文响应使用 `chinese_codec ^0.1.4`（MIT，纯 Dart，无原生依赖或 FFI）：
  - `GBK` / `GB2312` / `CP936` / `MS936` 按 GBK 解码。
  - `GB18030` 支持 1/2/4 字节形式与补充平面，映射采用 GB 18030—2022。
  - `Big5` / `CP950` 按 Big5（CP950）解码；`Big5HK` / `Big5-HKSCS` 标签按 Big5-HKSCS 解码。
- 每个声明先用对应编码严格解码；遇坏字节时改用同编码宽松解码，把无法解释的字节替换为 U+FFFD 并设置 `HttpDecodedBody.lossy = true`。不再返回未标记的乱码，也不再抛 `GBK_ENGINE_UNAVAILABLE`。
- `IoSessionNetworkTransport` 的响应 `body` 继续使用该解码器；HTTP 请求头、重定向、Cookie、大小上限与授权策略不变。
- 测试：`test/http_charset_test.dart` 18 条，覆盖头部/meta 识别与 4 KiB 边界、UTF-8 严格与宽松解码、GBK 及 GB2312/CP936/MS936 别名、GB18030 四字节补充平面、Big5/CP950 与 Big5-HKSCS 标签、三类非法字节的替换与 `lossy` 标记、未知字符集回退，以及真实回环传输层的 UTF-8/GBK/meta GBK/GB18030/Big5 响应。测试只使用合成 HTTP 响应，不接触真实账号或页面数据。

### 通用 PDF 文本提取 `pdf_text`（2026-12-26，D-37 底座）

- **能力定位**：宿主在进程内用 PDFium（`pdfrx_engine`）把插件自己下载的 PDF 附件解析成分页文本。插件只拿到文本与计数，拿不到原始字节、字体、图片或文档元数据；宿主不内置任何学校 URL、字段或校历规则，链接发现与培养方案页渲染仍由插件 flow/views 完成。
- **二进制通道**：沿用既有 `request.responseType: "base64"`（宿主把 `TransportResponse.bodyBytes` 编码成 base64 变量）。该分支上限由 1 MiB 调整为 `kPluginBinaryPayloadLimitBytes = 2 MiB`，与 `IoSessionNetworkTransport.maxResponseBytes` 默认值一致：传输层边界本身没有放宽，只是流程不再用更小的旧上限挡住附件；调高传输上限的宿主同样受这 2 MiB 解析上限约束。
- **操作码**：`{"id":"…","op":"pdf_text","input":"base64 变量","saveAs":"结果变量","maxPages":40,"maxChars":200000}`，仅 `schemaVersion: 2` 可用（v1 报 `FLOW_UNKNOWN_OP`）。输入变量里的 base64 会先去掉空白字符（JSON/表单折行包裹同样可用）。`maxPages` 取值 1..200，默认 40；`maxChars` 取值 1..1000000，默认 200000，按页文本累计（不含页间分隔换行）。两者越界或出现未知字段在解析期报 `FLOW_INVALID`。
- **输出结构**：`{pageCount, extractedPages, pages:[{page, text, chars, truncated, error}], text, chars, truncated, truncatedPages, failedPages, textEmpty}`。`pageCount` 是 PDF 实际页数，`extractedPages` 是本次返回的页数；`text` 按页顺序拼接并用 `\n` 分隔空页，换行统一为 LF；页数或字符预算任一触顶时 `truncated` 为 `true`；`error` 表示该页抽取抛错（此时 `text` 为空，不是「这页本来没字」），`failedPages` 为其计数。
- **失败与「空」分开**：文档已成功打开、但已返回页里没有任何文本（典型为扫描版无文本层）时，流程以 `PDF_TEXT_EMPTY` 失败，不返回 `text` 为空的成功结果；单页抽取抛错只标记该页 `error`/`failedPages`，若所有已返回页都抛错则整份以 `PDF_PARSE_FAILED` 失败；0 页文档同样报 `PDF_PARSE_FAILED`。插件据此可区分「扫描版不支持」「文件损坏/加密」「附件过大」「次数超限」四种提示，不需要把空文本当成同步成功。
- **宿主校验**：输入必须是 base64 文本；解码后为空报 `PDF_INPUT_INVALID`，超过 2 MiB 报 `PDF_INPUT_TOO_LARGE`；解码后前 1024 字节内没有 `%PDF-` 头报 `PDF_INPUT_INVALID`；PDFium 初始化失败报 `PDF_ENGINE_UNAVAILABLE`；打开失败（加密、损坏）报 `PDF_PARSE_FAILED`，只给出中性文案，不把宿主错误文本或文件路径回传给插件。
- **预算**：单次 flow 运行的 PDF 解析次数默认上限 2（`DeclarativeFlow.run(maxPdfTexts:)` 可注入），超出报 `FLOW_BUDGET_EXCEEDED`，与 HTTP 请求预算 `maxRequests` 相互独立；解析不消耗请求预算。
- **轨迹与数据边界**：`HostBroker` 新增 `extractPdfText`，只记录 `pageCount/pages/chars/truncated` 计数，不记录 PDF 字节、页面文本或 URL。该能力不新增权限槽：解析不触网、不读宿主数据，只处理插件自己提交的字节。
- **引擎来源**：宿主按 `Pdfrx.pdfiumModulePath` → 环境变量 `PDFIUM_PATH`（文件存在时）→ 打包原生资产的顺序解析 PDFium。CI 与自定义部署只需提供 `PDFIUM_PATH`，不需要改插件或宿主代码；三者都不可用时按 `PDF_ENGINE_UNAVAILABLE` 失败关闭。
- **典型接线**：`extract_links`（找附件链接）→ `request`（`responseType: "base64"`，`saveAs: "pdfBase64"`）→ `pdf_text`（`input: "pdfBase64"`）→ `extract`（`format: "json"`, `path: "text"`）→ `extract`（`format: "regex"`）或 `map_records`（`items: "pages"`）→ `emit`。解析结果的缓存不放在宿主：插件用 `storage_write` 保存已提取文本或课程行，宿主不跨插件共享解析结果。
- **回归**：`test/pdf_text_runtime_test.dart` 12 条，用 `test/support/synthetic_pdf_builder.dart` 现场生成合成 PDF（纯 ASCII 测试文本），覆盖真实 PDFium 抽取、页数与字符预算截断、base64 折行输入、空/非 PDF/超限输入、扫描版 `PDF_TEXT_EMPTY`、损坏 PDF 的 `PDF_PARSE_FAILED`、单页抛错的 `error`/`failedPages` 与全页失败、解析次数预算、v1 拒绝与解析期字段校验、`PdfrxEntryFunctions` 初始化失败的 `PDF_ENGINE_UNAVAILABLE`，以及 S-50 语义的下载路径（`Accept` 头透传、`saveStatusAs`、404 的 `FLOW_HTTP_STATUS`、超限 `FLOW_RESPONSE_TOO_LARGE`）。

### 文本记录运算符 `match_records` 与 `extract.optional`（2026-12-26，C-47/C-48 底座）

- **问题**：`pdf_text` 只给分页纯文本。把「一份文档的几十上百行」还原成多条记录需要「命名组正则批量出条 + 按页门控 + 数值列校验 + 去重」，`extract` 只取首个匹配的单个分组，`map_records` 只能处理已有 JSON 数组，`parse_table*` 只吃 HTML 表格，因此这一段此前无通用能力可用。
- **`match_records` 声明形如**：
  ```json
  {"id":"planRecords","op":"match_records","input":"planPdfPages",
   "pattern":"(?<code>[A-Z]{2,4}\\d{5,7})(?<name>[^\\n]{0,360}?)(?<credit>[0-9]{1,2}(?:\\.[0-9]{1,2})?)\\s+(?<hours>[0-9]{1,3})\\s+(?<theory>[0-9]{1,3})\\s+(?<practice>[0-9]{1,3})\\s+(?<semester>1[0-2]|[1-9])(?:[ \\t]*(?<degree>★|√|是))?[ \\t]*(?:\\n|$)",
   "requireItemMatches":"学位课",
   "where":[{"groupSum":{"target":"hours","parts":["theory","practice"]}}],
   "flags":{"isDegree":{"all":[{"itemMatches":"学位课"},{"groupNotEmpty":"degree"}]}},
   "dedupeBy":["code","semester","name"],"max":400,"allowEmpty":false,
   "saveAs":"planRecords"}
  ```
- **参数**：
  - `input`：变量名。文本或数组；数组元素可以是文本，也可以是对象（默认取 `text`，可用 `itemPath` 指向别的字段，点号分隔）。对象元素 `ok:false`、`error` 非空或取不到非空文本时跳过；文本元素为空/全空白时跳过。
  - `pattern`：必填，≤1024 字符，必须含 ≥1 个命名组（≤16 个）。**逐个元素独立 `allMatches`**，绝不把多个元素拼成一段——按页匹配只能靠这条保证。
  - `multiLine`（默认 `false`）、`caseSensitive`（默认 `true`）：作用于本步骤全部正则。默认 `false` 时 `$` 只在元素文本末尾匹配，行级模式请写成 `(?:\n|$)` 或显式开启 `multiLine`。
  - `requireItemMatches`：可选正则（≤256）。给出时每条记录追加 `_itemMatched`（该元素整段文本是否命中），用于审计页级门控；与 `flags.itemMatches` 相互独立。
  - `where`：可选 1..4 条，全部成立才保留该记录：`{"groupSum":{"target":"组名","parts":["组名",…]}}`（数值列求和，任一列不是数值即丢弃）或 `{"groupNotEmpty":"组名"}`（该组去空白后为空即丢弃，用于丢掉页眉页脚误命中）。每条 `where` 只能声明一种条件。
  - `flags`：可选 1..4 项。每项 `{"all"|"any":[条件 ≤3]}`，条件三种：`{"itemMatches":"正则"}`（当前元素文本）、`{"groupNotEmpty":"组名"}`、`{"groupMatches":{"group":"组名","pattern":"正则"}}`。产出布尔字段；字段名不得以下划线开头，也不得与命名组重名。
  - `dedupeBy`：可选 ≤4 个命名组名，按「去首尾空白的组值」拼键，先到先留；去重在 `flags` 之后、`max` 之前。
  - `max`：1..2000，默认 200，是**去重后**的条数上限，超出报 `FLOW_MAP_INVALID`。
  - `maxMillis`：50..10000，默认 2000。匹配在独立 isolate 运行，超时即 kill 并报 `FLOW_RECORDS_TIMEOUT`，避免不受信任正则在宿主主 isolate 上卡死。
  - `allowEmpty`：默认 `true`；为 `false` 且 0 条记录时报 `FLOW_RECORDS_EMPTY`（对应「未识别到课程表」这类必须失败的链路）。
- **输出**：`List<Map<String,Object?>>`。每条记录含全部命名组（未参与匹配为 `null`，不是空串）+ 每个 flag 的布尔值 + `_item`（元素在**输入里的原始下标**，跳过空元素不压缩；文本输入恒为 0）；声明了 `requireItemMatches` 时另有 `_itemMatched`。数值/布尔收敛交给 `map_records` 的 `type: int/double/bool` 与 `default`，宿主不推断单位。
- **限额与错误**：元素 ≤256、总字符 ≤1 MiB、单元素 ≤64 KiB、扫描匹配数 ≤20000（`FLOW_INPUT_INVALID`）；正则/组名/条件/取值非法为解析期 `FLOW_INVALID`。正则本身不做静态白名单，运行时间由 `maxMillis` 兜底，请避免嵌套量词。
- **`extract.optional`**：`{"op":"extract","format":"regex","pattern":"(20\\d{2})\\s*版","group":1,"optional":true,"default":"","saveAs":"planPdfVersion"}`。未命中或捕获组为空时写 `default`（缺省 `""`），不再抛 `FLOW_EXTRACT_NOT_FOUND`；`optional` 对 `format: regex`（1.2.0 起）与 `format: json`（1.24.0 起）开放，`format: html` 仍拒绝，`default` 必须与 `optional: true` 同时出现且为标量，否则解析期 `FLOW_INVALID`。未声明 `optional` 时行为与之前完全一致。
- **典型接线**（培养方案 PDF → 课程记录）：`pdf_text`（分页文本）→ `match_records`（命名组出条 + `where.groupSum` 校验总学时 + `flags.isDegree` 做页级学位课门控 + `dedupeBy`）→ `filter_list`（`field:"hasChineseName", equals:true` 丢掉无中文名的行）→ `map_records`（转 `credit/hours/semester` 数值与 `isDegree` 布尔）→ `emit`。方案版本这类可选字段用 `extract.optional`。
- **轨迹**：只记录 `records` 条数，不记录文本、正则匹配内容或 URL。
- **宿主协议**：这两项能力随宿主协议 `1.2.0` 提供（见 `lib/plugins/contracts/host_version.dart`）。依赖它们的插件把 `hostRange` 写成 `>=1.2.0 <2.0.0`；不用它们的旧插件（含 `>=1.1.0`、`>=1.0.0 <2.0.0`）安装与运行行为不变。
- **回归**：`test/match_records_runtime_test.dart` 14 条，用合成 3 页培养方案文本覆盖「按页匹配 + 数值校验 + 去重 + 页级学位课门控」的完整向量、`filter_list` 拼接后的 4 条合同记录、`_item` 原始下标与 `itemPath`、`where.groupNotEmpty`/`groupSum`、`dedupeBy`、`multiLine` 两态、`max`/`allowEmpty`、不受信任正则超时、`extract.optional` 三种取值与非法组合、以及 20 组解析期非法参数。

### 列表范围与日期运算：`sort_list`、`fallback_value` 与 `filter_list` 扩展（2026-12-26，协议 1.3.0）

- **背景**：成绩页的学期范围（选中学期消失要回退「全部」、下拉只列有成绩的学期并按开学日倒序）与考试页的排序、21 天窗口此前只能由插件在数组上手工运算，宿主没有排序、成员过滤与日期窗口，于是 `G-18`、`G-58`、`E-34`、`E-37` 一直停在「缺失」。本轮补三块通用能力，全部与校本规则无关。
- **`sort_list`（新）**：产出排序后的新列表，源变量不变。
  ```json
  {"id":"sorted","op":"sort_list","input":"exams",
   "keys":[{"field":"startsAt","order":"asc","missing":"last","kind":"dateTime"}],
   "saveAs":"sortedExams"}
  ```
  - `keys` 1..3 项，按声明顺序比较；`field` 省略表示元素本身是标量；`order` 取 `asc`（默认）/`desc`；`missing` 取 `last`（默认）/`first`，决定 null、空串与解析失败值的落位，**与升降序无关**；`kind` 取 `auto`（默认，先按数字、再按日期、最后按文本）/`string`/`number`/`date`/`dateTime`。
  - 稳定排序：键值相同按原下标先后；`auto` 下数字与日期混排时退化为文本比较。输入必须是数组且 ≤5000 项，超限或类型不符报 `FLOW_INPUT_INVALID`。
- **`fallback_value`（新）**：范围值校验与回退，用于「选中项已不存在就退回默认」。
  ```json
  {"id":"scope","op":"fallback_value","input":"selectedSemesterId",
   "allowedVar":"semesterIds","fallback":"all","saveAs":"semesterScope"}
  ```
  - `input` 变量缺失、`null` 或空串 → 用 `fallback`；`allowedVar` 给出时要求值出现在该标量列表里（按标量文本比较），不在列表里 → 用 `fallback`；不声明 `allowedVar` 时只做非空校验。`fallback` 缺省 `""`，只接受标量。
- **`filter_list` 扩展（可选条件，不写则行为不变）**：
  - `inVar`：`field` 值属于该标量列表变量（null 不匹配）。
  - `inFieldVar` + `inField`：跨列表成员过滤，`field` 值属于另一列表里 `inField` 列的取值集合。`inField` 必须与 `inFieldVar` 一起声明。
  - `afterVar` / `beforeVar`：把 `field` 当作 ISO 日期或时间解析后做窗口过滤；`inclusive` 默认 `true`（闭区间），`false` 为开区间；`field` 为 null 或无法解析时视为不满足并排除。
  - 成员过滤（`inVar`/`inFieldVar`）与日期窗口不能同时声明，`inVar` 与 `inFieldVar` 也只能选一个，否则解析期 `FLOW_INVALID`。
- **组合示例（对应矩阵条目）**：
  - `G-18`：`fallback_value{input:"selectedSemesterId", allowedVar:"semesterIds", fallback:"all"}`。
  - `G-58`：`filter_list{field:"id", inFieldVar:"grades", inField:"semesterId"}` → `sort_list{keys:[{field:"startDate", order:"desc"}]}` → `map_records` 生成下拉项，首项由插件用 `set`/`append_list` 补「全部修读记录」。
  - `E-34`：`sort_list{keys:[{field:"startsAt", order:"asc", missing:"last", kind:"dateTime"}]}`。
  - `E-36`：不需要新能力，`count_list.saveNonEmptyAs` 直接给布尔。
  - `E-37`：`date_math{input:"nowIso", offsetDays:21, format:"isoDateTime"}` → `filter_list{field:"startsAt", afterVar:"nowIso", beforeVar:"upperIso"}` → `append_list{inputs:["window","ongoing"], uniqueBy:"id"}`。
- **轨迹与边界**：`sort_list`/`fallback_value`/`filter_list` 都不产生网络、存储或权限副作用；trace 仍只记步骤与条数（不记字段值）。
- **宿主协议**：这三项随 `1.3.0` 提供（`lib/plugins/contracts/host_version.dart`）。依赖它们的插件把 `hostRange` 写成 `>=1.3.0 <2.0.0`；只用 1.2.0 及更早能力的插件不受影响。
- **回归**：`test/list_scope_runtime_test.dart` 16 条，覆盖 E-34 升序与 null 落位、G-58 倒序与缺失落位、数字/多键/稳定性与源变量不变、`sort_list` 运行期与解析期错误、`fallback_value` 四种回退路径、`inVar` 与 `inFieldVar` 成员过滤、E-37 的 21 天窗口（含边界、开区间、null 与窗外排除）与 `append_list.uniqueBy` 合并、成员/窗口互斥校验，以及 `count_list.saveNonEmptyAs` 空态布尔。

### 成绩分析补全与培养方案匹配：`grade_analysis` 新输出、`plan_lookup`、`degree_match`（2026-12-26，协议 1.4.0）

- **背景**：矩阵 `G-26`（最近两学期对比）、`G-27`/`G-29`~`G-31`（计算口径说明）、`C-41`（学位课匹配）、`C-42`（专业选方案）长期停在「缺失」，原因是宿主只输出整表 `trend`，没有「取尾两项」「逐课口径」与跨列表匹配能力，插件又不能在流程里安全切片或做代码/名称双键匹配。本轮只扩展现有指标算子并新增两个纯匹配算子，不引入脚本、表达式或校本词表。
- **`grade_stats` 新增输出 `saveRequiredCreditAs`**：必修样本学分（`courseType + nature` 含「必修」、学分 > 0、有效绩点 > 0 的学分之和），与 `requiredGpa` 同口径。`v5.1.1` 成绩页用 `stats.requiredCredit > 0` 决定是否显示「必修绩点」，插件据此表达「没有必修」与「必修绩点为 0」的区别。
- **`grade_analysis` 新增输出**（都向后兼容，不声明即不写变量）：
  - `saveRecentComparisonAs`：`Map|null`。`trend` 不足两项时为 `null`。字段：`fromSemesterId`、`toSemesterId`、`fromGpa`、`toGpa`、`fromGpaText`、`toGpaText`、`fromWeightedAverage`、`toWeightedAverage`、`fromWeightedAverageText`、`toWeightedAverageText`，以及拼好的两行文案 `gpaLine`（如 `2025-2026-2  3.06 → 2026-2027-1  2.88`，学期与绩点之间两个空格）与 `weightedLine`（如 `加权均分 80.6 → 80.1`）。取值为 `trend` 尾两项，顺序与 `trend` 一致（`semesterId` 升序），对应 `G-26`。
  - `saveHasRecentComparisonAs`：布尔，给 `when` 直接判空，避免对 `null` 变量做比较。
  - `saveRecentGpaLineAs` / `saveRecentWeightedLineAs`：两个**无条件标量字符串**，无对比时为 `""`，有对比时分别等于 `gpaLine` 与 `weightedLine`。视图模板只支持一级 `{{变量}}`，绑定这两个变量即可，不需要点路径，也不会因 `recentComparison` 为 `null` 中断 `extract`。
  - `emit` 仍拒绝 `null` 值：不要把可能为 `null` 的 `recentComparison` 直接 `emit`，用 `recentGpaLine`/`recentWeightedLine` 或 `hasRecentComparison`；`grade_analysis` 本身允许把 `null` 写进变量，不会再抛空值检查错误。
  - `saveExplanationsAs`：数组，按输入顺序取前 5 条（对齐 `v5.1.1` `filteredGrades.take(5)`）。每项 `{courseName, credit, included, weight, explanation}`；`weight` 为「有效绩点 × 学分」，未计入时为 `null`。`explanation` 逐字为：`学分为零或缺失，不计入学分加权统计`、`成绩为文字状态，且没有教务绩点，不计入数值绩点`、`采用教务系统提供的原始绩点；按 3.0 学分加权`、`成绩低于 60，按学校五分制公式计为 0；按 4.0 学分加权`、`按学校五分制公式“成绩 / 10 - 5”换算；按 3.5 学分加权`（学分按 Dart double 文本，整数保留 `.0`），对应 `G-27`、`G-29`~`G-31`。
- **`plan_lookup`（新）**：按专业名从方案列表选一份方案（`C-42`）。
  ```json
  {"id":"pl","op":"plan_lookup","major":"planMajorText","plans":"planCandidates",
   "majorField":"major","coursesField":"degreeCourses",
   "savePlanAs":"matchedPlan","savePlanIndexAs":"matchedPlanIndex",
   "savePlanMajorAs":"matchedPlanMajor","saveHasPlanAs":"hasMatchedPlan",
   "saveCoursesAs":"matchedDegreeCourses"}
  ```
  - 规则同 `v5.1.1` `DegreeCourseCatalog.planFor`：专业名与方案名都去掉全部空白（含全角空格）后比较；先精确相等，再双向包含，取命中名称最长者，同长保留先出现的方案；`major` 为 `null` 或空白、方案专业名为空都不命中。
  - 输出：`plan`（`Map|null`）、`planIndex`（`int`，未命中 `-1`）、`planMajor`（`String`，未命中 `""`）、`hasPlan`（`bool`）、`courses`（命中方案的 `coursesField` 列表，字段缺失为 `[]`）。至少声明一个 `save*As`。
  - 边界：`plans` 最多 200 项，每项必须是对象；`courses` 最多 2000 项且每项必须是对象；`major` 不是文本/`null` 时运行期 `FLOW_INPUT_INVALID`。
- **`degree_match`（新）**：跨列表标记学位课（`C-41`）。
  ```json
  {"id":"dm","op":"degree_match","courses":"gradeRows","degreeCourses":"planDegreeCourses",
   "nameField":"courseName","codeField":"courseCode",
   "saveRowsAs":"degreeRows","saveDegreeCountAs":"degreeCount"}
  ```
  - 规则同 `v5.1.1` `isDegreeCourseCatalog`：双方课程代码都非空时只比代码，不等即跳过该条、不回退名称；否则比去空白后的名称；课程名归一化后为空、或学位课清单为空都返回 `false`。命中索引在建表时一次构建（代码集合、无代码名称集合、全部名称集合），批量标记为 O(行数 + 学位课数)，不会逐行重复归一化。
  - 输出：`rows` 为原行追加 `isDegree` 布尔，顺序与字段不变；`degreeCount` 为命中数。至少声明一个 `save*As`。
  - 边界：`courses` 最多 5000 行、`degreeCourses` 最多 2000 行，均为对象数组；`nameField`/`codeField` 必须是 1..64 位标识符。
- **示例接线（可选）**：`plan_lookup`（`major` 取学籍专业名，`plans` 取候选方案数组）→ `matchedDegreeCourses` 直接作为 `degree_match.degreeCourses` → `courses` 取成绩行或培养方案行 → `degreeRows` 交给 `map_records`/`filter_list` 或直接绑定视图。`.47` 实际直接使用快照 `planDegreeCourses` 作为 `degree_match.degreeCourses`，不依赖 `plan_lookup`；本段仅作可选示例。两个算子都不发网络、不写存储、不读本地文件，trace 只记步骤与行数。
- **错误码**：解析期 `FLOW_INVALID`（未知键、字段名非法、没有任何 `save*As`）；运行期 `FLOW_VARIABLE_MISSING`（输入变量不存在）、`FLOW_INPUT_INVALID`（输入不是数组、行不是对象、行数超限、专业名不是标量、方案课程字段不是数组）。
- **宿主协议**：以上能力随 `1.4.0` 提供（`lib/plugins/contracts/host_version.dart`）。依赖它们的插件把 `hostRange` 写成 `>=1.4.0 <2.0.0`；只用 1.3.0 及更早能力的插件（含商店已安装版本）不受影响，声明 `>=1.5.0` 仍会被判 `MANIFEST_HOST_INCOMPATIBLE`。
- **回归**：`test/grade_metrics_test.dart` 新增 4 条（`recentComparison` 两学期与单学期空态、`explanations` 四类文案与前 5 条截断、`requiredCredit` 与「没有必修」区别、`grade_analysis` 新输出经 `runFlow` 直接 emit）；`test/degree_metrics_test.dart` 新增 13 条（归一化、代码优先与名称回退、空清单/空名称、批量标记不改源行、精确/包含/最长/同长/空专业、`plan_lookup` 与 `degree_match` 全链路、未命中空输出、3 组运行期错误、3 组解析期错误）；`test/host_protocol_version_test.dart` 5 条按 `1.4.0` 基准更新。

- **`plan_lookup` 收紧（同 1.4.0，未发布）**：`major` 只接受文本或 `null`；数字、布尔、对象、数组一律 `FLOW_INPUT_INVALID`（此前非 Map/List 会被 `toString` 放过，把 `123` 当成专业名）。`null` 与空白仍按「未命中」处理（`index=-1`、`courses=[]`）。
- **`limit_list`（新，1.4.0）**：
  ```json
  {"id":"l","op":"limit_list","input":"sorted","max":8,"saveAs":"limited"}
  ```
  `input` 必须是数组，`max` 取 1..500；按输入顺序保留前 `max` 项，超限静默截断，不报错、不改元素。用于 `L-15` 放假最多 8 条、`L-18` 日程最多 10 条。错误：变量缺失 `FLOW_VARIABLE_MISSING`、非数组 `FLOW_INPUT_INVALID`、`max` 越界解析期 `FLOW_INVALID`。
- **`group_rows`（新，1.4.0）**：
  ```json
  {"id":"g","op":"group_rows","input":"planPdfCourses",
   "keyFields":["semester","courseCode","courseName"],"nameField":"courseName",
   "ignoreWhitespace":true,"countAs":"rawCount",
   "sumFields":{"credit":"creditSum","hours":"hoursSum"},
   "firstRowAs":"row","saveAs":"mergedCourses"}
  ```
  - `keyFields` 1..3 项、不可重复；`ignoreWhitespace` 为真时对 `nameField` 字段做「去全部空白（含 U+3000）」再比较，未声明 `nameField` 时对所有键字段生效；`unifyHyphens` 为真时把 `—`/`–`/`－` 统一成 `-`（同样只作用于 `nameField`）；空键段直接忽略。
  - 输出每组一行：`{row: 组内首行原字段, count: N, <keyFields 顶层标量>, <sumFields 目标名>: 数值}`；`countAs`/`firstRowAs` 可改输出键名，三者不得重名；键字段的顶层标量方便视图一级 `{{semester}}` 绑定；顺序按首次出现，求和对非数值按 0。
  - C-38 接线：`keyFields` 用 `["semester","courseCode","courseName"]`，视图按 `semester` 走 `groupedCollection`（`sumField:"credit"` 出「N 条 · X 学分」），组内 `count>1` 绑「待核对」、`rowCount` 即「原表 N 条」，学分文本用 `format_number`。
  - 有序明细聚合（1.15.0）：`detailField` 指向成员行的普通文本字段，`detailAs` 为输出键名，按成员行的**输入顺序**拼接成一条字符串写到该键；`detailSeparator` 缺省 `、`（1..8 字符），`skipEmpty` 缺省 `true`（空白值整条跳过，设为 `false` 时保留空串占位）。宿主只做字符串 join，不拼单位、不认课程词汇，明细内容由插件在行上预格式化。组内无有效值时输出 `''`（键仍存在）。
  ```json
  {"id":"g","op":"group_rows","input":"planCourseRows",
   "keyFields":["semester","courseCode","courseName"],"nameField":"courseName",
   "ignoreWhitespace":true,"countAs":"rawCount",
   "sumFields":{"credit":"creditSum","hours":"hoursSum"},
   "detailField":"detailText","detailAs":"detailJoined","saveAs":"planSemesterCourses"}
  ```
  - 错误：解析期 `keyFields` 空/重复/非法、输出键重名、`sumFields` 非法 → `FLOW_INVALID`；运行期非数组或行不是对象 → `FLOW_INPUT_INVALID`。`detailField`/`detailAs` 只声明其一时解析期 `FLOW_INVALID`；`detailAs` 与 `countAs`/`firstRowAs`/`keyFields`/`sumFields` 输出名重复同样拒绝；`detailSeparator`/`skipEmpty` 不配 `detailField` 也拒绝。
- **`format_number`（新，1.4.0）**：
  ```json
  {"id":"f","op":"format_number","input":"credit","decimals":2,"trimZeros":true,"nullText":"—","saveAs":"creditText"}
  ```
  `decimals` 0..4（默认 2），`trimZeros` 默认真（去掉小数尾零与孤立小数点），null 或非数字文本输出 `nullText`（默认 `—`，≤16 字符）。C-37「最多 2 位小数、去尾零、缺省 —」直接用它。
- **快照新增 `planCourseRows`（1.4.0，C-39 数据面）**：只读最小投影，每行 `{courseCode, courseName, credit, semester, hours, isDegree}`，来自当前保险库**已存在**的旧培养方案；空课程名跳过、保留原始重复行（供 `group_rows` 统计原表条数）、最多 2000 行，空库为 `[]`；另有 `planCourseRowCount`。
- **快照 `planRequirements[]` 增补（1.4.0，C-10）**：在原字段上追加 `status`（`satisfied`/`unverified`/`progress`）与 `earnedCreditText`/`requiredCreditText`（1 位小数，缺失为 `""`），插件按 v5.1.1 三态文案渲染，不需要在宿主里写学校规则。另新增 `planRequirementActiveCount` 与 `planRequirementsActive`（只保留 `requiredCredit > 0` 的节点，顺序与字段同 `planRequirements`），用于「全为 0 时整卡不渲染」的边界，原 `planRequirements` 保持不过滤。
- **`legacy.plan` 已有字段（C-35/C-36）**：`issue`、`fetchedAt`（ISO 8601 文本）、`college`、`major`、`version`、`totalCredits`。`issue` 只在旧方案存在可识别课程键时随方案出现；旧数据既没有可识别键、又没有 `sources`/`campus` 时，`legacy` 键整体不出现。
- **快照顶层扁平方案字段（1.4.0，供视图一级绑定）**：`planMajorText`、`planCollegeText`、`planVersionText`、`planIssueText` 均为 `String`（无值时空串）；`planFetchedAtText` 为本地时间 `yyyy-MM-dd HH:mm`，无缓存时间时为 `已缓存`；`planTotalCredits` 为 `num|null`（旧方案原文总学分），`planTotalCreditsText` 为最多 2 位小数、去尾零的文本，缺失为 `—`。这些字段与 `legacy.plan` 同源，视图不必再做嵌套 `extract`；快照在每次流程执行后重新合并进页面数据，流程 `outputs` 只覆盖同名键。
- **`.48` 接线顺序**：`data.read.planCourseRows` → `group_rows`（含 semester 键）→ 视图 `groupedCollection` 按学期分块 + `format_number` 出学分文本；`data.read.planDegreeCourses` → `degree_match.degreeCourses`。全部只读、无新增权限、无新增存储；旧数据不改写。
- **回归（本轮新增）**：`test/row_metrics_test.dart` 10 条（`limit_list` 截断/不足/错误、`group_rows` 去空白合并与原字段/求和/关闭归一化/解析期拒绝、`format_number` 五种取值与越界）；`test/degree_metrics_test.dart` 增补 `major` 为数字/布尔/对象/数组时 `FLOW_INPUT_INVALID`、`null` 未命中；`test/plugin_data_snapshot_test.dart` 增补 `planCourseRows` 空快照、最小字段与重复行保留、2000 行上限。

### 附件链接发现：`extract_links` 解包与 PDF 信号过滤（2026-12-26）

- **新增可选参数**（均不影响既有流程与输出形状）：
  - `unwrapQueryParam`：查询参数名（`^[a-zA-Z][a-zA-Z0-9_.-]{0,32}$`）。链接带该参数时把参数值当作真实附件地址：无 scheme 的相对路径按 `baseUrl` 解析，解析后必须是 HTTPS、与 `baseUrl` 同源且不带 userInfo，否则丢弃该候选。
  - `pdfSignalsOnly`：布尔，默认 `false`。为 `true` 时只保留「路径、查询参数值或链接文字」里出现 `.pdf` 的链接；明确指向 `doc/docx/wps/xls/xlsx/et/ppt/pptx/dps/zip/rar/7z/tar/gz/图片/音视频/exe/msi/apk` 的链接一律排除。
- **输出**：普通链接仍是 `{label, url}`；被解包的链接额外带 `unwrapped: true` 与 `wrapperUrl`（原始预览页地址），`url` 为内层附件地址。未解包时不追加任何字段，既有插件与测试的精确匹配不受影响。
- **典型用法**：`extract_links`（`includeTextAny: ["培养方案","培养计划"]`、`unwrapQueryParam: "file"`、`pdfSignalsOnly: true`）→ `fetch_urls`/`request`（`Accept: application/pdf`、`responseType: base64`）→ `pdf_text`。宿主不内置任何校本字段或文案，匹配词与参数名全部由插件声明。
- **轨迹**：仍只记录 `links` 数量，不记录 URL、预览页参数或正文。
- **回归**：`test/plan_link_discovery_flow_test.dart` 4 条，用合成培养方案页 HTML 覆盖解包预览页包裹、office 表格与外站/新闻/脚本链接排除、重复链接去重、未开新参数时的原行为、跨源与非 HTTPS 与 userInfo 解包目标丢弃、非法参数解析期 `FLOW_INVALID`；`test/declarative_flow_v2_batch_test.dart` 的 `extract_links` 精确输出断言继续通过。

### 链接发现与过滤：`extract_links` 对齐 v5.1.1 语义（C-49 ~ C-55，2026-12-26）

- **新增可选参数**（未声明时行为与上一节一致，`max` 仍为 1..16、默认 8，输出仍为 `{label,url}`）：
  - `sources`：来源元素数组，取值 `a`、`area`、`iframe`、`frame`、`embed`、`object`、`objectParam`（1..7 项，不可重复）。`a`/`area` 读 `href`、`iframe`/`frame`/`embed` 读 `src`、`object` 读 `data`；`objectParam` 只认「父 `<object>` 没有非空 `data`、`name` 为 src/data/movie/url/file/href」的 `<param value>`，且该候选的标签与 PDF 信号取自所属 `<object>`。与 `selector` 互斥，两者同时声明为解析期 `FLOW_INVALID`；都不声明时等价于 `a[href]`。
  - `labelFields`：标签文字来源数组，取值 `text`、`title`、`ariaLabel`、`alt`、`download`、`descendants`（默认 `["text"]`；`descendants` 采集子元素 `img[alt]` 与任意子元素 `title`）。按声明顺序用空格拼接，拼接后为空串的候选被丢弃。
  - `matchAny`：正向词表（1..16 项），在「标签 + URL 路径 + 查询键与值」拼成的文本上匹配，匹配前折叠全角字符、去掉空白并转小写。用于 `培养方案`/`plan` 这类方案语义由插件自己声明。
  - `labelPattern`：紧凑标签正则（≤256 字符，匹配对象与 `matchAny` 相同口径的标签）。用于「详情页链接」这类整体形态匹配，例如 `^(?:查看|我的|个人|专业|学生|本科|人才)*(?:培养方案|培养计划)(?:查看|查询|详情|预览)?$`。
  - `excludeTextAny`：负向词表（1..16 项），只检查「标签 + 文件名类文本」（最后一段路径 + `name/file/title/attach/doc/path` 类查询参数，或含 `.pdf` 的参数值），避免把栏目标题误当成附件标题。
  - `pdfSignal`：`off`（默认）/`require`/`requireOrDownload`/`exclude`。`require` 只保留带 PDF 信号的候选（元素 `type` 含 `pdf`、路径 `.pdf`、查询值解码后含 `.pdf`、标签含 `.pdf`），明确指向非 PDF 扩展名的候选一律排除；`requireOrDownload` 在无 PDF 信号时接受下载入口（`download` 属性，或路径/查询/标签命中下载标记，或标签含 `.pdf`），但明确非 PDF 扩展名仍然排除；`exclude` 丢弃带 PDF 信号或已指向非 PDF 附件扩展名的候选，用于「发现详情页而不是附件」。`pdfSignalsOnly: true` 等价于 `pdfSignal: "require"`，两者同时声明为解析期 `FLOW_INVALID`。
  - `excludeExtensions`：在内置通用非 PDF 扩展名（office/压缩包/图片/音视频/可执行等）之外追加扩展名，1..32 项、小写字母数字（≤6 字符）。
  - `downloadMarkers`：在内置通用下载标记（download/downfile/filedown/getfile/attachment/attach/fujian/xiaza/下载/附件）之外追加标记，1..16 项（≤16 字符）。
  - `majorFilter`：专业过滤子对象，字段 `major`（必填，1..64 字符，支持 `{{变量}}` 模板）、`majorSuffix`（如 `专业`，缺省不启用后缀规则）、`planKeywords`、`notMajorTokens`、`orgSuffixes`、`stripSuffixes`、`stripPrefixes`。组合文本命中专业变体（原文、去括号后缀、去 `majorSuffix`，归一化去空白与标点）即保留；否则按「…`majorSuffix`」后缀、「`planKeywords` 前的专业名」、纯专业名 token、路径片段与查询值 token 判为其他专业。未在 `notMajorTokens` 里声明的通用词、未在 `orgSuffixes` 里声明的机构后缀都不会被特殊处理，`major` 解析为空（如变量为空）时不启用过滤。宿主只提供机制，不内置任何中文/校本词表。
- **安全规则（始终生效，不受上面参数影响）**：`<base href>` 仅在可解析为同源安全 http(s) 且无 userInfo 时参与相对地址解析；含控制字符或反斜杠的地址直接丢弃；查询参数里如果出现绝对地址或 `//` 开头的值，该值必须以同源 http(s) 解析且无 userInfo，否则整条候选丢弃；候选自身必须是 `baseUrl` 同源（协议、主机、端口一致）、无 userInfo 的 http(s) 地址，输出前去掉 fragment。`baseUrl` 必须是宿主可请求的 HTTPS 页面地址。
- **去重**：按 URL 与标签文字双重去重，保持文档顺序；标签去重是宿主既有行为（v5.1.1 只按 URL 去重），本轮保留以免改变既有插件结果。
- **轨迹与边界**：`extract_links` 仍不发起网络请求，trace 只记条目数，不记 URL、预览页参数或正文；候选数受文档顺序与 `max` 约束。
- **典型用法**：附件发现 `{"op":"extract_links","sources":["a","area","iframe","frame","embed","object","objectParam"],"labelFields":["text","title","ariaLabel","alt"],"matchAny":["培养方案","培养计划","curriculum"],"excludeTextAny":["通知","公告","成绩","notice"],"pdfSignal":"requireOrDownload","unwrapQueryParam":"file","majorFilter":{"major":"{{major}}","majorSuffix":"专业","planKeywords":["培养方案","培养计划"],"notMajorTokens":["本科","全日制","全校","各专业","下载","查看"],"orgSuffixes":["学院","学部","系","中心"],"stripSuffixes":["培养方案","培养计划","专业","年级","级","版","下载","查看"],"stripPrefixes":["查看","点击","下载","全校","各专业"]}}`；详情页发现则用 `"pdfSignal":"exclude"` 配 `labelPattern`。
- **回归**：`test/extract_links_runtime_test.dart` 19 条合成夹具，覆盖 7 类来源与文档顺序、`frame`、默认 `a[href]`、安全/带反斜杠/跨源 `<base>`、控制字符与 userInfo、标签聚合 6 类来源、PDF 四类信号与非 PDF 扩展名、`requireOrDownload` 下载入口、`exclude` 详情页发现、`matchAny` 折叠与 `excludeTextAny` 负向、专业保留/排除/空变量与 10 组解析期非法取值；`test/plan_link_discovery_flow_test.dart` 4 条（其中「未声明 pdfSignal」用例的断言按新的嵌套参数安全规则更新：参数里夹带外站绝对地址的包裹链接整条丢弃）、`test/declarative_flow_v2*` 与 `test/plan_pdf_flow_recipe_test.dart` 继续通过。

### 发现型链接的请求入口：`request.urlVar`（2026-12-26）

- 问题：`request.url` 是模板，变量值按参数值做百分号编码；把「刚刚发现的整条 URL」放进模板会得到 `https%3A%2F%2F…`，被宿主按非 HTTPS 地址拒绝（`TRANSPORT_UNSAFE_URL`）。
- 新增可选字段 `urlVar`：`{"id":"bytes","op":"request","method":"GET","urlVar":"planPdfUrl","headers":{"Accept":"application/pdf"},"responseType":"base64","saveAs":"planPdfBase64"}`。运行时从变量取完整 URL，只 trim，不做插值编码；变量缺失或不是文本报 `FLOW_VARIABLE_MISSING`，空串报 `FLOW_REQUEST_INVALID`。`url` 与 `urlVar` 必须且只能提供一个，否则解析期 `FLOW_INVALID`。
- 安全边界不变：目标仍经 `HostBroker` 的 `network.request` 权限与精确源校验，并受 16 次请求预算与 2 MiB 二进制上限约束；`urlVar` 只影响字符串来源，不跳过任何检查。
- 回归：`test/plan_pdf_flow_recipe_test.dart` 的「培养方案 PDF 链路」用例覆盖 `extract_links → urlVar 请求 → pdf_text → emit` 全链路（合成 HTML + 现场生成的合成 PDF），并覆盖无候选链接、404、扫描版、损坏 PDF、2 MiB 超限五个失败分支。

### 变量字面断言、映射默认值与筛选管线（2026-12-26，协议 1.5.0 / 1.5.1）

- **`assert.containsVar` / `assert.notContainsVar`（1.5.0）**：用另一个变量的文本值做包含判定，供「PDF 文本含当前专业名 / 不含其他专业名」这类只有运行期才知道针值的场景使用。
  ```json
  {"id":"majorGuard","op":"assert","input":"planPdfText",
   "containsVar":"planMajorText","message":"无法确认 PDF 与当前专业匹配"}
  ```
  - 参考变量缺失 → `FLOW_VARIABLE_MISSING`；参考值是空白串或非文本 → 视为「无法证明命中」：`containsVar` 失败、`notContainsVar` 通过。
  - `input` 不是文本时 `containsVar` 失败、`notContainsVar` 通过（不做类型猜测）。
  - `containsVar`/`notContainsVar` 可与 `contains`、`matches`、`equals` 等同时声明，全部按与关系求值；至少声明一种断言，否则解析期 `FLOW_INVALID`。
  - 宿主只做字面包含：去空白、去括号、标题切分由插件在流程里先做，宿主不内置任何专业名或校本词表。
  - 回归：`test/declarative_assert_contains_var_test.dart` 11 条，覆盖命中、未命中、参考变量缺失、空白参考值、非文本参考值、非文本输入、与 `contains` 并用、非法变量名，以及 `notContainsVar` 含/不含其他专业名两态。
- **`map_records` 空串回退默认值（1.5.1 行为澄清）**：`path` 取到 `null` 时按既有规则用 `default`；若取到的是空白字符串、字段声明了 `default` 且 `type` 不是 `string`/`auto`，同样回退 `default`。`string` 字段保留空串本身（合法的空文本不被吞掉）。上游 `group_rows` 会把缺失键压成空串，这条规则让 `{path:"semester", type:"int", default:0}` 这类声明拿到 0 而不是 `FLOW_MAP_INVALID`；非空非法值仍然报错。
  - 回归：`test/declarative_flow_v2_map_records_test.dart` 新增三行向量（`null`→default、`''`→default、`''` 的 string 字段保留）、非空非法整数仍 `FLOW_MAP_INVALID`。
- **`filter_list.fields` + `optionalVars` + `trimVar`（1.5.1）**：成绩页筛选管线（G-44/G-46）需要「`courseType + nature` 拼接后包含」「筛选项为全部时条件不生效」与「关键词去掉首尾空白」，三项都做成通用参数。
  ```json
  {"id":"gradeType","op":"filter_list","input":"gradeRows",
   "fields":["courseType","nature"],"containsVar":"gradeTypeToken",
   "optionalVars":true,"saveAs":"gradeRowsByType"}
  ```
  - `fields`：1..8 个字段，与 `field` 互斥；多个字段时按声明顺序把非空值拼成一段文本，再交给 `contains`/`containsVar`/`matches`/`notEmpty` 等谓词。日期窗口（`afterVar`/`beforeVar`）只允许单字段。
  - `optionalVars`：默认 `false`（保持旧行为）。为 `true` 时，`equalsVar`/`notEqualsVar`/`containsVar`/`inVar`/`inFieldVar` 的引用变量缺失、为 `null` 或纯空白，则该谓词跳过而不是把整行判为不匹配；用于「只看不及格」关闭、关键词为空、类型选「全部」这类中性态。
  - `trimVar`：默认 `false`，只能与 `containsVar` 一起声明；为 `true` 时先把参考值 `trim()` 再做包含匹配，用于搜索框输入（对齐 v5.1.1 的 `query.trim()`）。
  - 两个参数都只影响纯函数过滤，不产生网络/存储副作用；trace 仍只记步骤与条数。
  - 回归：`test/list_scope_runtime_test.dart` 新增 7 条（拼接包含、体育按课程名包含、`optionalVars` 的缺失/null/空白三态与组合、`optionalVars=false` 旧行为、`trimVar` 去空白、`trimVar` 缺 `containsVar`、`field`/`fields` 互斥与日期窗口单字段校验）。
- **`sort_list.keys.fieldVar` / `orderVar`（1.5.1）**：排序字段名与方向可以由变量给出，用于「用户选默认/学分/成绩/绩点」这类可变排序。
  ```json
  {"id":"sort","op":"sort_list","input":"rows",
   "keys":[{"fieldVar":"sortField","orderVar":"sortOrder","kind":"number","missing":"last"}],
   "saveAs":"sorted"}
  ```
  - `fieldVar` 与 `field` 互斥，`orderVar` 与 `order` 互斥，同时声明报 `FLOW_INVALID`。
  - 运行期 `fieldVar` 变量缺失/空白 → 该排序键整体跳过（稳定排序保持原顺序），用于「默认排序」的中性态；`orderVar` 取 `desc` 为降序，其余按升序。
  - 既有 `field`/`order` 写法行为不变。
  - 回归：`test/list_scope_runtime_test.dart` 新增 3 条（变量给字段/方向、空变量保持原序、两对参数互斥）。
- **成绩筛选的接线边界**：`failedGrades`、`gradesInScope`、`gradeFilteredCount`、`anScoped*` 由插件流程产出。`0.1.51` 把「不及格 → 类型 → 关键词 → 排序」整条管线放进 `setGradeFilters`：类型用两个互斥可选谓词表达 v5.1.1 的 `_matchType`（必修/限选/任选只拼 `courseType+nature`，体育只看 `courseName`），排序在分析之前、逐课口径取排序后前 5 条，列表统一绑 `gradeFilteredRows`。把开关/下拉/搜索框/排序的状态写回页面变量并触发该流程由页面编排负责，宿主不内置「不及格/必修/体育」等校本语义。

### 列表、标签与分数视觉参数（2026-12-26，协议 1.7.0）

新增参数全部为可选通用样式，不内置任何学校、课程或成绩字段语义；未声明时渲染结果与 1.6.0 完全一致。依赖这些字段的插件应声明 `hostRange: ">=1.7.0 <2.0.0"`。

- **`collection` 间距**：`itemBottomPadding`（0..64，默认 10）控制非分组行卡底距；`listPaddingLeft/Top/Right/Bottom`（各 0..96，默认 0）控制列表外层内边距（仅非分组列表路径叠加）。
- **页面根 `column` 的 `listPadding`**：`{"left":16,"top":8,"right":16,"bottom":0,"bottomNav":true}`（数值 0..96，`bottomNav` 默认 `true`）。未声明时仍为 `16/8/16/bottomNavPadding(context)`；`bottomNav: true` 时底部为 `bottomNavPadding(context) + bottom`，`false` 时为 `bottom`。
- **`tag` 视觉参数**：`radius`（0..16，默认 3）、`fontSize`（6..24，默认 8.5）、`fontWeight`（`w400|w500|w600|w700`，默认 `w600`）、`backgroundAlpha`（0..1，默认 0.13）、`paddingHorizontal`（0..16，默认 4）、`paddingVertical`（0..16，默认 1）。行高保持 1.3，空 label 仍不渲染。
- **`styledText.fontSize`**：6..48 可选覆盖值，覆盖 `style` 预设字号（如 `title` 默认 20 可覆盖为 19），字重、行高、颜色与 `maxLines` 省略规则仍由 `style`/`color` 等既有字段决定。
- **`segmented.topInset`**：0..64 可选额外顶部避让（默认 0，维持原布局）；值大于 0 时实际顶部留白为 `topBarInset(context) + topInset`，与 v5.1.1 `topBarInset(context) + 4` 对齐，其中 `topBarInset(context)` 取 `MediaQuery.padding.top`。
- **`collection` 排序菜单**：`sortDefaultLabel`（默认 `默认顺序`）、`sortInactiveText`（声明后未选中时按钮直接显示该文本，选中项显示项 label；缺省仍显示 `sortActivePrefix` + 当前项或 `sortDefaultLabel`）、`sortActivePrefix`（默认 `排序：`）、`sortTooltip`（缺省为宿主默认「显示菜单」提示；声明非空文本时作为按钮 tooltip）、`sortShowCheck`（默认 `false`，为 `true` 时选中项尾部显示 accent `check` 图标，菜单文字 13px）、`sortAccentActive`（默认 `false`，为 `true` 时按钮采用紧凑胶囊、accent 12% 底/边框与选中态 accent 高亮，`sortMenuIcon` 决定图标尺寸与文本字重细节）、`sortMenuIcon`（`sort` 默认，或 `swapVert`）、`sortItemHeight`（32..64，缺省用 Flutter 菜单项默认高度）。
- **回归**：`test/declarative_grade_visuals_test.dart` 覆盖默认值不变、各新参数解析与 widget 渲染（含行底距、列表 padding、tag 圆角/字号/底色/padding、19px 分数、排序 tooltip/勾选/accent 与再次点击取消排序）及越界/非法枚举拒绝。

### collection 搜索框视觉参数（2026-12-26，协议 1.8.0）

新增参数为可选通用视觉参数，不含学校或课程语义；未声明时渲染与 1.7.0 完全一致。依赖它们的插件应声明 `hostRange: ">=1.8.0 <2.0.0"`。

- **`collection` 搜索框尺寸**：`searchHeight`（0..80，默认 38）控制搜索框高度；`searchRadius`（0..24，默认 10）控制输入框常态、启用与聚焦边框圆角。
- **既有搜索能力保持不变**：`searchHint` 提供提示文案，前缀为搜索图标，输入非空时后缀显示「清空搜索」按钮；清空后同步重置本地查询与 `searchVar` 覆盖值，并按既有 `searchAction`/`debounceMs` 规则触发动作。搜索与 `filters`/`sorts` 控件相互独立，1.7.0 列表与排序参数不受影响。
- **回归**：`test/declarative_collection_search_test.dart` 覆盖默认值兼容、34 高/9 圆角解析与渲染、hint/前缀图标/后缀清除交互及越界拒绝。

### 2026-12-29 宿主 1.38.0（边框透明度、解析算子降级、文本归一）

| 能力 | 字段/op | 说明 |
| --- | --- | --- |
| 面板边框透明度 | `panel.borderAlpha`（0..1） | 非基础色调边框可按声明值渲染；缺省沿用深浅色 0.26 / 0.45 |
| 解析算子降级 | `pdf_text` / `parse_table` 的 `onFail: 'fail' \| 'continue'` + `saveErrorAs`（缺省 `<id>Error`） | `continue` 只吞内容级错误（`PDF_TEXT_EMPTY`/`PDF_PARSE_FAILED`/`PDF_INPUT_INVALID`、`PARSER_TABLE_NOT_FOUND`/`PARSER_COLUMNS_MISSING`/`PARSER_TABLE_INVALID`）；降级时主输出置 null（`pdf_text`）或空列表（`parse_table`），错误变量写 `{code,message}`；预算/引擎/变量缺失仍中断 |
| 文本归一 | op `normalize_text`（`input`/`saveAs` + `fullWidthToHalf`(默认 true)/`stripWhitespace`(默认 true)/`lowercase`(默认 false)） | 去全部空白（含全角空格/换行/制表符/NBSP/零宽/BOM）、全角 ASCII 折半角；`null` 视为空串 |

### 2026-12-29 宿主 1.39.0（分段条与图例同源、段宽更细）

| 能力 | 字段/op | 说明 |
| --- | --- | --- |
| 分段条同源聚合 | `credit_summary` 的 `saveSegReqEarnedAs` / `saveSegReqPendingAs` / `saveSegEleEarnedAs` / `saveSegElePendingAs`（另加 `saveRequiredPendingAs` / `saveElectivePendingAs`） | 四个比例与同一遍聚合出的图例共用分类、权重与完成判定，插件不必再自己重算；四段和恒为 1，前两段和 = 必修合计/需修合计，两段已修之和 = 已修/需修 |
| 段宽分辨率 | `segmentBar` | 段宽从 10% 一档改成 0.1% 一档：原来 56.5% 会被渲成 60%，与旁边的图例数字对不上 |

### 2026-12-29 宿主渲染修订（空内容不占位、空面板不渲染）

无新增字段，属于既有节点的渲染口径修订，插件无需改声明即可受益；依赖「空分支配平间隙」的旧写法会被收敛。

- **空占位不吃间隙**：`when` 未命中、被过滤掉的空分支、空 `label` 等零尺寸占位（`SizedBox.shrink`）在列布局里既不上屏也不领 `gap`。此前每条未命中的分支仍会占一份 `gap`，卡片正文全空时会攒出一段没有任何节点的空白（数据源卡 `partial` 状态实测 4×8 + 内距 12 ≈ 51dp，1440p 机型上约 207 设备 px）。
- **全空面板不画**：`panel` 的子节点全部为空占位时整块不渲染（连边框和底色一起省掉），不会留下只有底色、没有内容的空卡。
- **对插件的含义**：分支未命中不必再「留一条空分支配平间隙」；纯色装饰块也不要指望空 `panel`，需要时放一个真实内容节点。
- **回归**：`test/declarative_v2_panel_blank_content_test.dart`（四种空分支的卡与只有标题行的卡等高、全空面板不出现、命中分支内嵌空框不画）。
### 2026-12-29 宿主 1.37.0（表单内联动作、实时进度、分段下拉）

| 能力 | 字段/op | 说明 |
| --- | --- | --- |
| 字段内联动作 | `formSheet.fields[].action` + `actions[].width`(56..240)/`height`(32..88)/`loadingText`(1..24) | 该字段渲染成「输入框 + 右侧描边按钮」；执行中按钮内是 spinner（可带 `loadingText`）或倒计时；动作只能内联到一个字段 |
| 实时进度 | `formSheet.progressField` / `progressTextField` / `progressTextTemplate`（默认 `{{completed}}/{{total}}`，支持 `{{percent}}`） | 动作执行期间面板能读到步骤级进度（0 表示不确定态），只更新对应 `ValueNotifier`，不整页重建；结束即清理 |
| 分段级下拉 | `segmented.pullRefreshActions`（分段文案 → `{action, skipField}` 或动作名）；页面级 `pullRefreshAction` 也接受 `{action, skipField}` | 下拉按当前分段取动作；`skipField` 为 false/0 时**静默跳过**（不装 `RefreshIndicator`、不报错） |
| 按学期分组 | op `group_courses`（`courses`/`field`/`unassignedLabel`/`saveAs`） | 复用基准口径：未安排学期置尾、其余按学期名倒序、带 `completedCredit`/`allCompleted` |
| 插件上下文 | `pullToRefresh` | 插件可据此声明 `pullRefreshSkipField: "pullToRefresh"`，实现「设置里关掉下拉刷新时页面下拉无反应」 |
### 2026-12-29 宿主 1.36.0（会话续期通道与管理失败文案）

| 能力 | 字段/op | 说明 |
| --- | --- | --- |
| 仅验证码续期 | op `session_renew_captcha`（`image?`/`hint?`/`saveAs?`，缺省 `authPhoneMasked`） | 宿主侧通道已就绪，但**当前没有可重放的登录凭据**（凭据不落盘是既有边界），调用会稳定返回 `SESSION_RENEW_UNSUPPORTED`；待 P7 安全存储接入后才可能成功。成功时回写会话变量，轨迹只记状态不记答案 |
| 管理保存失败文案 | `manage.failureText`（1..80 字） | 保存动作返回 false 时展示该文案；未声明时沿用宿主现有文案链路 |
### 2026-12-29 宿主 1.35.0（声明即渲染：圆角参数收口）

此前 `tag.radius`、`tap.radius` 在解析期接受、渲染期写死 `kCardRadius`，插件声明了也不生效；本批统一收口。

| 字段 | 缺省 | 说明 |
| --- | --- | --- |
| `tag.radius` | 3 | 小标签底板圆角；基准「行内小标签」声明 4 |
| `tap.radius` | 0 | 点击热区圆角（`BorderRadius.zero`） |
| `collapsible.radius`（新增） | 未声明回落 G20 | 折叠卡与标题热区同值 |
| `panel.radius` / `collection.searchRadius` / `select.triggerRadius` / `menuRadius` | 20 / null / — | 早前已接上 |

统一口径：**解析范围 0..32，渲染期一律钳到 `kCardRadius`(20)**；声明值优先、未声明用各自缺省。`chips` 底板恒为 `kDecorRadius`(10)（协议没有 `chips.radius`，需要自定义请用 `tag`/`tap`/`panel`）。
### 2026-12-29 宿主 1.34.0（循环与请求容错）

全部可选、默认行为不变；依赖它们的插件 `hostRange` 下限写 `>=1.34.0`。

**循环算子 `repeat`**

```json
{ "id": "fetchPlans", "op": "repeat",
  "over": "years",        // 列表变量名，与 count 二选一
  "count": 4,              // 固定迭代次数 1..64
  "as": "item",           // 当前项变量名（缺省 item）
  "indexAs": "index",     // 0 基下标（缺省 index）
  "maxIterations": 8,     // 1..64，缺省 8；over 更长时报 FLOW_BUDGET_EXCEEDED
  "steps": [ /* 1..32 个既有步骤，可嵌套 repeat，最多 3 层 */ ] }
```

- 迭代变量在每轮结束后还原到循环开始前的快照：嵌套循环互不覆盖，循环体外同名变量不受污染。
- `repeat` 不吞错：迭代体内任一步失败即中断整轮；要跳过个别迭代，用步骤级 `assert.onFail: continue` 或 `request.onHttpError: continue`。
- `over` 的元素目前只能是标量（模板只有 `{{var}}` 插值，没有 `{{item.field}}`）；对象数组需先 `map_records` 摊平。
- 请求预算按展开后的实际请求数计算，后台同步缺省 8 次，`repeat` 成倍消耗时应在 manifest 里显式放宽 `background.sync.maxRequests`。

**请求容错与候选链**

| 字段 | 说明 |
| --- | --- |
| `request.onHttpError: 'fail' \| 'continue'` | 缺省 `fail`（现状）；`continue` 时非 2xx 不中断，`saveBodyAs` 写响应体原文、`saveStatusAs` 写状态码 |
| `request.saveBodyAs` | 始终写响应体原文（弹码页/登录页可直接断言） |
| `request.candidates`（1..8） | 每项 `url`/`urlVar`（二选一）+ 可选 `method`/`headers`/`json`/`form`；按序尝试、命中即停；命中判定「2xx 且响应体非空」；命中下标写 `saveIndexAs`，全未命中且 `continue` 时写 `-1` |
### 2026-12-29 宿主 1.33.0 追加（流程输出可为 null、onLoad 失败可见）

| 变更 | 说明 |
| --- | --- |
| `emit` 允许输出 `null` | 变量**存在但值为 null** 不再报 `FLOW_VARIABLE_MISSING`（只有变量不存在才算写错）。`credit_summary` 在无培养方案要求时输出的 `ratio`/`missingCredits` 就是 null，此前会炸掉整条 flow |
| onLoad 失败可见 | 声明式页面 onLoad 流程失败时，宿主显示常驻横幅「页面数据加载失败：<错误码>」+ 重试，不再是空列表 + 一闪而过的提示 |
| 快照档案兜底 | `schoolCalendar`/`schoolHolidays` 解析顺序：注册表按 pluginId → 已安装清单里的 profile → 唯一档案；多学校安装时仍不猜 |
### 2026-12-29 宿主 1.33.0（条件执行与图标补齐）

全部可选、默认行为不变；依赖它们的插件 `hostRange` 下限写 `>=1.33.0`。

| 能力 | 字段 | 说明 |
| --- | --- | --- |
| 断言不中断 | `assert.onFail: 'fail' | 'continue'`（缺省 `fail`） | `continue` 时断言失败**不抛错**、后续步骤继续执行 |
| 断言结果变量 | `assert.saveOkAs`（缺省 `<步骤id>Ok`） | 写成 Dart `bool`：通过 `true`、失败 `false`，供后续 `captcha.whenVar` 消费 |
| 互斥约束 | `onFail: 'continue'` 与 `assert.errorKind` 不能同时声明 | `needsLogin` 只能靠抛错上报 |
| 验证码条件触发 | `captcha.whenVar` | 变量为假时整步跳过（不读图、不弹窗），该步 `saveAs` 写空串，轨迹记 `{skipped: true}`；变量缺失报 `FLOW_VARIABLE_MISSING` |
| 条件真值口径 | — | `bool` / 非零数 / 文本 `true`\|`1`（忽略大小写与首尾空白）为真；其余为假 |
| 图标尺寸 | `icon.size` 12..48 | 上限由 40 放到 48 |
| 完成态图标 | 图标名 `checkCircleFilled` → `Icons.check_circle` | 描边版仍是 `checkCircle` |
| 对话框触发器图标 | `dialog.triggerIcon`（图标白名单） | 声明后触发器渲染 `OutlinedButton.icon`（图标 17）；未声明仍是纯文字按钮 |

推荐写法（三源同步的「先探测、需要时再弹」）：

```json
{"id":"probe","op":"request","url":"…","saveBodyAs":"html"},
{"id":"needCaptcha","op":"assert","input":"html","matches":"登录","onFail":"continue","saveOkAs":"loggedIn"},
{"id":"code","op":"captcha","image":"…","saveAs":"captchaCode","whenVar":"loggedIn","hint":"请输入验证码"}
```
### 2026-12-29 宿主 1.32.0（对齐批次二）

全部可选、默认行为不变；依赖它们的插件 `hostRange` 下限写 `>=1.32.0`。

| 能力 | 字段 | 说明 |
| --- | --- | --- |
| 按钮/行提示 | `button.tooltip`、`actionRow.tooltip`（1..80 字） | 声明后包 `Tooltip`；未声明时渲染树与之前完全一致 |
| 对话框图标 | `dialog.icon`（图标白名单）、`dialog.iconTone`（默认 `accent`） | 图标渲染在对话框标题区；触发器仍是纯文字按钮 |
| 请求字节上限 | `request.maxBytes`（0 < x ≤ 24 MiB） | 按请求覆盖传输层默认值；越限 `SESSION_RESPONSE_TOO_LARGE`，非法值 `SESSION_RESPONSE_LIMIT_INVALID` |
| 重定向 | `request.followRedirects`（默认 `true`） | 设为 `false` 时 3xx 原样返回，flow 侧按 `FLOW_HTTP_STATUS` 失败（PDF 全链路要「登录跳转必须暴露成失败」） |
| 登录态入口 | `pages.<id>.needsLoginAction` 或 `sourceSync.<group>[i].needsLoginAction` | 页面数据 `syncResultNeedsLogin`/`needsLogin` 为真时渲染「重新登录」并派发该 action |
| 学校档案快照 | `schoolCalendar`、`schoolHolidays` | `schoolCalendar[]`：`id`/`name`（留给 `semester_overview` 补全）/`startDate`/`endDate`/`totalWeeks`/`startMonth`；`schoolHolidays[]`：`name`/`start`/`end`/`tone`（固定 `danger`）/`days`。多学校安装按 `pluginId` 绑定档案，未声明且多档案时不猜测 |
### 2026-12-29 宿主能力批次（协议 1.31.0 → 1.32.0 前的同一批可选能力）

以下能力全部**可选、默认行为不变**；未声明的制品渲染结果与 1.31.0 一致。

**视图 v2**

| 能力 | 字段 | 说明 |
| --- | --- | --- |
| 面板右侧内边距 | `panel.paddingRight` | 默认回落 `padding`；渲染 `fromLTRB(paddingLeft ?? padding, padding, paddingRight ?? padding, padding)` |
| 下拉形态 | `select.tooltip` / `triggerRadius` / `menuRadius` / `menuOffsetX` / `menuOffsetY` / `checkBold` | 声明了 `menuOffsetX/Y` 的节点改走 `PopupMenuButton`（支持偏移与菜单圆角），未声明仍走 `DropdownButton`；`labelText` 只作字段标签，不再兼作浮动 label |
| 排版 | `styledText.letterSpacing` / `lineHeight` / `tabularFigures` | 36px 主绩点需要 `lineHeight: 1`、`letterSpacing: -1.2`、等宽数字时用 |
| 分段栏透明度 | `segmentBar.items[].alpha`（0..1） | 与 `tone` 组合出「同色 20% 透明」变体 |
| 图标名 | 解析期白名单与渲染期字形**共用同一张表**（`declarative_views_v2.dart` 的 `kV2IconData`） | 本批补 `insightsOutlined`/`eventBusy`/`addTask`/`calculate`/`pictureAsPdf`/`ruleFolder`/`notifications`/`eventAvailable`，共 59 个名字 |

**流程 v2**

| 能力 | 字段/op | 说明 |
| --- | --- | --- |
| 带警告的成功 | 输出 `warnings`（`String` 或 `String[]`，上限 16 条 × 240 字）、`confirmedEmpty`（`bool`/`'true'`/`'1'`） | 四类记录全空时：带 `confirmedEmpty` 或 `warnings` 不再抛 `IMPORT_EMPTY`，写回状态降为 `partial` 并保留上次数据 |
| 登录失效 | `assert.errorKind: 'needsLogin'` | 200 + 登录页场景由断言显式声明；未声明时仍按文案关键字兜底 |
| 末页兜底 | `http_pages.totalFallbackPattern` | 默认 `page\.pageNum=(\d+)`；显式传 `''` 关闭；仅在 `nextUrlTemplate` 且 `totalPattern` 未命中时生效 |
| 响应体量级 | `maxResponseBytes` 构造参数 | 允许 64 KiB–24 MiB，默认 2 MiB；PDF 档位 24 MiB；超限报 `SESSION_RESPONSE_TOO_LARGE` |
| 培养方案进度 | 新 op `degree_progress` | 输入 `planCourses`/`grades`（+ 可选 `totalCredits`），输出 `hasPlan/planCount/requiredCredits/earnedCredits/completed/remaining/unknown/ratio/missingCredits`；`ratio` 无要求时为 `null` 且**会写入**（避免沿用上次值） |
| 学分口径 | `credit_summary` 输出 | `matchedCount` 改指「证据行项数」，新增 `hitCount`（命中课程记录数，含重复/同名）；`ongoingText` 在 0 学分时输出「0」；`satisfied` 去掉 `credit > 0` 守卫 |
### 圆角：声明值生效、上限 G20（2026-12-28 起，2026-12-29 修订）

宿主把全站圆角收敛为单一 token `kCardRadius = 20`（G20），并对嵌套块使用
`concentricRadius(inset) = max(6, 20 − inset)` 保证内外弧线平行。G20 是**上限**而不是统一替换值：
插件自己的声明值在 0–20 之间照原值生效。

- **按声明值绘制、上限钳制到 20**：
  - `panel.radius`：解析范围 `0..32`；渲染取 `min(声明值, 20)`，**未声明（缺省）时用 20**。
  - `collection.searchRadius`：解析范围 `0..32`；渲染取 `min(声明值, 20)`，**未声明（缺省）时用 20**。
    常态、启用、聚焦三个边框用同一个值。
  - 所以声明 13 就画 13、声明 22 或 30 被收敛到 20、不声明就是 20；声明 0 是合法的直角。
    声明大于 20 不会解析失败，只在渲染期收敛，插件可以放心沿用 v5.1.1 里的原值。
- **仍按宿主 G20 绘制的字段（本批未放开）**：`tag.radius`、`chips` 圆角、`sheet` 顶圆角。
  这些字段照原样解析与校验（越界仍拒绝），但渲染取值仍是 G20，声明值暂不生效；
  需要按声明值绘制时另行跟进，不要依赖当前行为做视觉区分。
- 进度条轨道、拖拽条这类 2–4px 细条按扁胶囊绘制（G20 在半高上等价）；
  8.5px 文字的微型徽标单独用 `kBadgeRadius = 4`，不再被 G20 压成药丸。

### 主题跟随语义色调 hero（2026-12-26，协议 1.9.0）

新增可选语义色调 `hero`，用于让声明式强调卡片与文字跟随当前应用主题色板，不内置任何学校或课程语义；未声明 `hero` 的插件渲染与 1.8.0 完全一致，依赖 `hero` 的插件应声明 `hostRange: ">=1.9.0 <2.0.0"`。

- **`panel.tone: "hero"`**（含 `toneField` 动态解析为 `hero`）：填充色取当前 `Theme.colorScheme.primaryContainer`；`gradient: true` 时使用与旧版主题一致的 hero 渐变（浅色：`primaryContainer` → `primaryContainer` 65% 叠加 `surface`；深色：`primaryContainer` 55% 叠加 `surface` → `surfaceContainer`）；边框随 `primary`/`primaryContainer` 推导。`borderToneField` 动态值同样接受 `hero`。
- **文本 `hero` 色调**：`styledText.color: "hero"`（含 `color: {"field": "…"}` 动态值）以及其它走统一文本色调的 `tone` 在 `hero` 下取 `onPrimaryContainer`，浅深底对比随当前 `colorScheme` 自动适配。
- **`warm` 兼容不变**：`warm` 仍保留原有固定琥珀色填充/文字（用于明确需要暖色警示的语义），不再作为跟随品牌主题的种子色替代品。
- **回归**：`test/declarative_hero_tone_test.dart` 覆盖 `hero` 解析与动态 `toneField`/`colorField`、不同 `colorScheme` seed 与深/浅色下 panel 填充/渐变与文字颜色随主题变化、`warm` 与默认 panel 保持原值。

### 页面只读自愈动作 autoRun（2027-01-01，协议 1.40.0）

页面级可选字段 `autoRun`（仅 `schemaVersion: 2`，1..4 项），声明「条件成立时由宿主自动执行一次」的动作，用于修复派生状态——典型场景是重启或升级插件后会话待复核时自动跑一次恢复登录，不必让用户点一下。

```json
"autoRun": [
  {
    "action": "restoreSession",
    "whenVar": "sessionRestorePending",
    "whenEquals": true,
    "minIntervalSeconds": 10
  }
]
```

- **取值约束**：`action` 必须是本页 `actions` 的键；不能指向 `routes`（导航）或 `sourceSync` 组（会写回）。`whenVar` 为渲染数据里的字段名；`whenEquals` 只接受布尔/数字/字符串，缺省时按真值语义（`true`、非空且非 `"0"`/`"false"` 的字符串、非 0 数字）。`minIntervalSeconds` 取 0..3600，默认 30。
- **只读限制**：自动动作与 `onLoad` 同级受限——`sourceSync` 组被拒绝，输出 `writeback` 的流程被拒绝（守卫返回失败但不打扰用户）。需要写回的动作只能由用户显式触发。
- **频率与去重**：同一页实例内每个声明只自动执行一次；条件由成立变为不成立后再次成立，允许重来；`minIntervalSeconds` 限制同一动作两次自动尝试的最小间隔（只做单实例节流，不做跨进程持久化节流）。
- **失败静默**：自动动作失败只写调试日志，不弹横幅或 snackbar——用户没有触发任何东西，报错只会让人以为页面坏了。页面渲染与手动按钮不受影响。
- **依赖它的插件** `hostRange` 下限应写 `>=1.40.0`；未声明该字段的插件行为与此前完全一致。

### 页面下拉刷新动作 pullRefreshAction（2026-12-26，协议 1.10.0）

新增页面级可选字段 `pullRefreshAction`，把下拉手势绑定到页面上已声明的一个动作 id，不内置任何学校、成绩或考试语义；未声明时页面不安装下拉刷新，渲染与 1.9.0 完全一致。依赖该字段的插件应声明 `hostRange: ">=1.10.0 <2.0.0"`。

- **取值约束**：`pullRefreshAction` 仅 `schemaVersion: 2` 页面可用，值必须是已绑定的动作 id——`actions` 的键或 `sourceSync` 的组名；同时页面根节点必须为 `column`。违反任一条解析期直接给 `VIEW_INVALID`，避免声明了却永远不触发。
- **执行范围**：下拉只解析并执行这一个 id。指向普通动作时运行其对应 flow 一次；指向 `sourceSync` 组时按组内声明串行执行，每个数据源各运行一次，去重与递归拒绝规则与按钮触发完全一致。宿主不会自行扩展到其它动作。
- **授权与写回**：下拉与用户点按走同一条动作链路，插件级运行授权每次动作只解析一次，数据源组在组内复用同一份 grant，不产生逐源确认；因此写回分支可用（`source == user`），失败码与既有提示一致（如 `PERMISSION_DENIED`、`WRITEBACK_AUTOMATIC_DENIED`）。
- **后续动作**：`actionFollowUps` 与 `actionReloadOnLoad` 对下拉同样生效，语义等同按钮点按；`onLoad` 与该动作同 id 时不会自我重入。`sourceSync` 组成功后只执行组自身的 `actionFollowUps` 链一次，组内单源不再各自派生 `followUp`，也不追加 `onLoad`，一批同步只产生一次预览与一次提交。
- **加载与错误反馈**：下拉期间 `RefreshIndicator` 保持转圈，宿主同时在页面顶部显示 `_busy` 进度条，页面数据里 `syncBusy` 置真；失败走既有 snackbar（`_friendly` 文案）或数据源同步结果面板，不额外新增弹窗。
- **空内容可下拉**：启用下拉后根滚动视图使用 `AlwaysScrollableScrollPhysics`，内容不足一屏（空列表、空成绩、空考试）也能下拉触发，不需要额外占位元素。
- **建议用法**：成绩页绑 `refresh`（成绩同步流程），考试页绑考试同步流程或包含两者的数据源组，与 v5.1.1 的「下拉刷新触发同步」行为对齐；验证码交互仍由流程内的 captcha 步骤负责。
- **回归**：`test/declarative_pull_refresh_test.dart` 覆盖缺省为 null、动作绑定与 `sourceSync` 组接受、未绑定动作与非 `column` 根拒绝、v1 页面拒绝该字段、短内容下拉只触发一次、未声明时不安装 `RefreshIndicator`、下拉期间加载指示保持、插件页下拉执行数据源组时每源只运行一次，以及失败时的错误提示。

### 分段学习进度条 segmentBar（2026-12-26，协议 1.11.0）

新增 v2 展示节点 `segmentBar`，把多条 0..1 比例画成一条按比例分段的横向进度条（v5.1.1 学分总览的四段学习进度条由插件用四段声明，宿主不内置学分或课程语义）。节点为纯展示，没有动作、状态与持久化影响；未使用该节点的页面渲染与 1.10.0 完全一致，依赖它的插件应声明 `hostRange: ">=1.11.0 <2.0.0"`。

```json
{
  "type": "segmentBar",
  "label": "培养方案学分",
  "trailing": "已得 {{planEarnedText}} / {{requiredTotalText}}",
  "height": 10,
  "items": [
    {"value": {"field": "requiredEarnedRate"}, "tone": "primary"},
    {"value": {"field": "requiredPendingRate"}, "tone": "neutral"},
    {"value": {"field": "electiveEarnedRate"}, "tone": "success"},
    {"value": {"field": "electivePendingRate"}, "tone": "warning"}
  ]
}
```

- **字段**：`items`（1..8 段，必填）、`height`（4..24，默认 10）、`label`、`trailing`（可选文本绑定；两者都缺省时不渲染说明行）。每段只接受 `value` 与 `tone` 两个键，未知键、空数组、超过 8 段、非法 `tone`、越界 `height` 均在解析期给 `VIEW_INVALID`。
- **`value` 取值**：`0..1` 的比例。可写字面量数字、`{"field": "…"}` 或 `{{…}}` 模板；渲染期解析后先 `trim` 再转数字，缺失变量、空白、非数字按 0 处理，负数按 0、大于 1 按 1 截断，不抛错、不中断页面渲染。
- **比例换算**：每段 flex 取 `round(value*10)`（即 10 档刻度），四条 0.32/0.18/0.24/0.26 与 v5.1.1 的四段条档位一致；flex 为 0 的段不占位（低于 0.05 的比例在 10 档下视觉上省略），总 flex 大于 0 时各段按 flex 分配剩余宽度。
- **零需求安全展示**：四段全部解析为 0（空数据、零学分需求、字段缺失）时不进入分段布局，改为渲染一条 `onSurface` 10% 透明度的中性空轨道，高度、圆角与正常态一致，不会出现零宽崩溃或空白跳变。
- **窄屏与配色**：分段只使用 `Expanded` 分配宽度，段内不渲染文本、不设固定宽子节点，320dp 级窄屏与极小 flex 组合都不会横向溢出；段色取 `tone` 语义色（默认 `accent`），经 `Theme.colorScheme` 推导（如 `primary`/`success`/`warning`/`danger`/`neutral`/`hero`），不写入任何固定校色。
- **回归**：`test/declarative_segment_bar_test.dart` 覆盖四段 flex 换算与段序、段色随 `colorScheme` 变化、全零与缺字段时的中性空轨道、负数与超 1 的截断、窄屏（320×640）无溢出、说明行渲染，以及空数组/超 8 段/未知字段/非法 tone/越界 height 的解析拒绝。

### 节点级固定字号 disableTextScaling（2026-12-27，协议 1.12.0）

`row`、`styledText`、`metric` 新增可选布尔字段 `disableTextScaling`（默认 `false`）。节点显式设为 `true` 时，该节点及其子树使用 `TextScaler.noScaling`，不随系统字体倍率放大；未设置或为 `false` 的节点仍按系统字号缩放。该能力只作用于单个节点的子树，不改变页面其它文本。

```json
{
  "type": "row",
  "disableTextScaling": true,
  "children": [
    {"type": "metric", "label": "指标甲", "value": "3.50"},
    {"type": "metric", "label": "指标乙", "value": "4.25"}
  ]
}
```

- **适用范围**：用于固定宽度、按 320/360dp 预算排版的仪表盘行或单个指标/文本；常规正文、说明和需要无障碍放大的内容不要关闭缩放。
- **组合语义**：父节点关闭缩放后，子节点同样固定字号；子节点无需重复声明。`disableTextScaling` 为非布尔值时解析期给 `VIEW_INVALID`。
- **兼容性**：字段可选，未声明时渲染与 1.11.0 一致；依赖它的插件应声明 `hostRange: ">=1.12.0 <2.0.0"`。
- **回归**：`test/declarative_text_scale_test.dart` 覆盖三类节点解析、非法类型拒绝，以及 320/360dp × 1.3 倍字号下普通节点仍缩放、显式节点及 `row` 子树固定为 1.0 倍字号且无渲染异常。

### 语义次级文字色与通用分隔线（2026-12-27，协议 1.13.0）

新增两个跟随主题的语义文字色 `heroSecondary`、`heroTertiary`，以及 `divider` 节点的方向、色调与高度参数。全部字段可选，未声明时渲染与 1.12.0 完全一致；依赖它们的插件应声明 `hostRange: ">=1.13.0 <2.0.0"`。

**语义文字色**

- **取色**：`heroSecondary` 取 `onPrimaryContainer` 以 0.72 叠加 `primaryContainer`，`heroTertiary` 以 0.55 叠加，与 `lib/ui/theme.dart` 的 `onHeroSecondary`/`onHeroTertiary` 同式；颜色随当前 `colorScheme` 变化，宿主不写入固定校色。
- **可用位置**：`styledText.color`（含 `color: {"field": "…"}` 动态引用）、`tag.tone`（含 `tone: {"field": …}` 与 `toneField`），以及其它走统一色调的文本位置（如 `metric.tone`、`badge.tone`、`icon.tone`）。
- **`tag` 前景与底色分离**：底色仍取该 tone 的基础色并以 `backgroundAlpha`（默认 0.13）着色，`heroSecondary`/`heroTertiary` 与 `hero` 同底（`onPrimaryContainer`）；文字色取上面的叠加色。`hero`、`accent` 等既有 tone 的前景与底色与 1.12.0 完全一致。
- **未知值兼容**：动态取值（`color: {"field": …}`、`toneField`）未命中色调表时回落到节点默认色，不中断渲染；静态声明未知色调仍在解析期给 `VIEW_INVALID`。

**通用分隔线**

```json
{
  "type": "divider",
  "orientation": "vertical",
  "thickness": 1,
  "height": 32,
  "tone": "hero",
  "alpha": 0.14
}
```

- **字段**：`thickness`（0.1..8，默认 1）、`orientation`（`horizontal`/`vertical`，默认 `horizontal`；`direction` 为等价别名）、`height`（1..240）、`tone`、`toneField`、`alpha`（0..1）；`indent`/`endIndent`（0..64）语义不变。
- **高度语义**：横线的 `height` 是整条线的占位高度，缺省等于 `thickness`（等价于 1.12.0 的固定行为）；竖线的 `height` 必填，缺省给 `VIEW_INVALID`，避免出现无法确定高度的竖线。
- **颜色语义**：未声明 `tone` 时沿用 `colorScheme.outline`（35% 透明度）；声明 `tone` 时取该语义色本身，`alpha` 缺省保留语义色自带的透明度，显式声明则以 `alpha` 覆盖。`toneField` 与 `tone` 同时存在时按字段值覆盖，字段值未命中色调表时回落 `tone`。
- **布局**：竖线在 `row` 内按 `thickness` 固定宽度渲染，不参与 `Expanded` 分配（与 `icon` 同级处理），`row.flex` 只作用于被拉伸的子节点；横线仍按 `indent`/`endIndent` 缩进。`row.flex` 的既有约束不变（长度仍须等于 `children` 长度），竖线在数组里占一个位置但该位置权重不生效。
- **拒绝条件**：`orientation` 非 `horizontal`/`vertical`、`orientation` 与 `direction` 同时声明且不一致、竖线缺 `height`、`height` 越界、`alpha` 越界、`tone` 非法、出现未知键，均在解析期给 `VIEW_INVALID`。
- **回归**：`test/declarative_divider_node_test.dart` 覆盖旧默认（1px 横线、`outline` 35%）与新竖线（1px×32、`hero` 14%）、方向别名、`toneField` 动态色、行内不拉伸，以及方向非法/竖线缺高度/方向冲突/`height` 与 `alpha` 越界/未知色调/未知键的解析拒绝；`test/declarative_hero_tone_test.dart` 覆盖两个新文字色的解析、叠加取色、`tag` 前后景分离与既有 `hero`/`accent` 视觉不变、未知动态色回落；`test/declarative_text_scale_test.dart` 覆盖 `disableTextScaling` 从 `row` 覆盖到左右两列子树的字号固定。

### 分组列表可选过滤控件 groupedCollection.showControls（2026-12-27，协议 1.14.0）

`groupedCollection` 新增可选布尔字段 `showControls`，用于「只要按组展示、不要筛选入口」的场景（如 v5.1.1 培养方案逐学期课程列表）。全部缺省行为不变：不声明时与 1.13.0 渲染一致。依赖该字段的插件应声明 `hostRange: ">=1.14.0 <2.0.0"`。

```json
{
  "type": "groupedCollection",
  "id": "planCoursesBySemester",
  "bind": "planCourseGroups",
  "dimensions": [{"label": "按学期", "field": "semester", "order": ["2026-2027-1"]}],
  "initialExpanded": ["2026-2027-1"],
  "sumField": "credit",
  "countTemplate": "{{count}} 门课程",
  "sumTemplate": "{{sum}} 学分",
  "showControls": false,
  "item": {"type": "styledText", "value": {"field": "courseName"}}
}
```

- **语义**：`false` 时只隐藏两层过滤入口——维度分段控件（`dimensions` 的切换条）与二级筛选 chips（`全部` + `组名 · 数量`）；分组折叠头（颜色圆点/组名/`countTemplate`/`sumTemplate` 合计/展开箭头）、`initialExpanded` 的初始展开状态、item 逐行渲染、空态 `emptyText` 全部保留，交互仍可折叠分组。
- **维度固定**：`showControls: false` 时分组维度始终取 `defaultDimension`（多维度声明仍合法，供切换能力保留或许可放松），渲染侧不再读取该节点的维度切换与筛选状态，切走再切回页面不会带回旧的筛选结果。
- **间距**：控件隐藏时同时省略控件与列表之间的 18px 间距，避免顶部多出一段空白；分组块之间 10px、组头与 item 之间 6px 保持不变。
- **组头窄屏**：组头左侧（组名 + `countTemplate` 文本）现由 `Expanded` 包裹，组名单行省略号截断，`sumTemplate` 文本仍右对齐；内容能放下时像素位置与旧版一致，仅在超长组名（如「2026-2027 学年第一学期（1-16 周）」在 320dp、1.3 倍字号下）时才触发省略，不再整行溢出。`countTemplate`/`sumTemplate` 文本本身不做省略，模板应保持简短（`{{count}} 门`、`{{sum}} 学分`）。
- **学分小数位**：组内 `sumField` 合计固定按 1 位小数格式化（`{{sum}}` 替换为 `toStringAsFixed(1)`），本版未开放自定义小数位或字段级格式化；需要其它精度时由插件在数据行里预算好文本再渲染。此项为 1.14.0 的已知协议残留，已由 1.15.0 的 `sumDecimals`/`sumTrimZeros` 收口。
- **拒绝条件**：`showControls` 不是布尔值（字符串、数字、对象）在解析期给 `VIEW_INVALID`，消息形如「… .showControls 须为布尔值」；出现未知键仍按既有白名单拒绝。
- **兼容性**：`schemaVersion` 仍为 2，字段可选且默认 `true`；旧插件未声明时控件、筛选、折叠与计数渲染逐项不变，1.13.0 宿主解析含该字段的视图会按未知字段拒绝，因此插件须同步把 `hostRange` 下限提到 `>=1.14.0`。
- **回归**：`test/declarative_grouped_collection_controls_test.dart` 覆盖默认 `true` 的维度标签/`全部`/`组名 · 数量` chips 逐项不变、`false` 时维度标签与 chips 全隐藏而组头/门数/合计/初始展开课程仍渲染且折叠仍可用、无分组时保留 `emptyText`、非布尔值（字符串/数字/对象）解析期拒绝、以及 320dp + 1.3 倍字号下超长组名省略而不抛渲染异常；`test/declarative_grouped_collection_test.dart` 的既有用例继续验证默认控件、维度切换与空筛选态，`test/host_protocol_version_test.dart` 断言协议常量（1.14.0 切片时断言 `1.14.0`，1.15.0 起改为 `1.15.0`）。


### 分组默认全展开 groupedCollection.expandAll（2027-01-02，协议 1.41.0）

`groupedCollection` 新增可选布尔字段 `expandAll`（缺省 `false`）。`true` 时所有分组默认展开，不再需要用户逐组点开。

适用场景是「分组值来自数据」的页面：学分页按性质/按状态/按学期分组的组名（必修、限选、2026-2027-1…）由数据决定，插件作者无法在 `initialExpanded` 里逐个枚举。v5.1.1 的对应页面是所有分组直接铺开显示，声明式默认全折叠时会只剩几个折叠标题，读起来像「这个筛选下没有课程」。

```json
{
  "type": "groupedCollection",
  "id": "creditGroups",
  "bind": "creditCoursesView76",
  "expandAll": true,
  "dimensions": [{"label": "按性质", "field": "natureGroup", "order": ["必修", "限选", "任选"]}],
  "sumField": "credit",
  "item": {"type": "styledText", "value": {"field": "courseName"}}
}
```

- **语义**：`expandAll: true` 时每个分组首次渲染即展开；用户手动折叠后状态保留（同一页实例内不再被强制展开）。`initialExpanded` 仍可用，两者取并集语义（`expandAll` 为真即全部展开）。
- **拒绝条件**：`expandAll` 非布尔值在解析期给 `VIEW_INVALID`（「… .expandAll 须为布尔值」）；未知键仍按白名单拒绝。
- **兼容性**：1.41.0 之前的宿主按未知字段拒绝含该键的视图，插件须把 `hostRange` 下限提到 `>=1.41.0`。
- **回归**：`test/declarative_grouped_expand_all_test.dart`（缺省 false、显式 true、非布尔拒绝、true 时两组课程直接可见、false 时需点开）。

### 路由子页也会执行自己的 onLoad（2027-01-02，协议 1.41.0）

`pages.<id>.onLoad` 此前只在根页面执行：从 `routes` 进入的子页（学分、登录与同步、校历、门户、培养方案）切页后不再跑 `onLoad`，这些页面的首屏数据永远为空。1.41.0 起，进入 `routes` 目标页会按 `onLoad` 来源执行一次该页声明的流程；返回上一页（`back`）不重跑，避免来回切换反复发请求。

- **失败处理**：与根页面一致——失败留常驻横幅与重试入口，不静默。
- **兼容性**：行为变更是宿主侧的，插件无需改动；但依赖「子页 onLoad 会被执行」的插件应把 `hostRange` 下限提到 `>=1.41.0`。
- **回归**：`test/external_plugin_route_onload_test.dart`（进入子页执行其 onLoad 并渲染出结果）。
### 分组合计紧凑格式与合并组头 summaryTemplate（2026-12-27，协议 1.15.0）

`groupedCollection` 新增三个可选字段，用于「组头一行说清条数与合计、合计按需去尾零」的场景（如 v5.1.1 培养方案逐学期块头「3 条 · 13 学分」）。全部缺省时渲染与 1.14.0 逐像素一致。依赖这些字段的插件应声明 `hostRange: ">=1.15.0 <2.0.0"`。

```json
{
  "type": "groupedCollection",
  "id": "planSemesterGroups",
  "bind": "planSemesterCourses",
  "dimensions": [{"label": "按学期", "field": "semesterTitle"}],
  "sumField": "creditSum",
  "sumDecimals": 2,
  "sumTrimZeros": true,
  "summaryTemplate": "{{sumOf.rawCount}} 条 · {{sum}} 学分",
  "showControls": false,
  "item": {"type": "styledText", "value": {"field": "courseName"}}
}
```

- **`sumDecimals`**：合计小数位，`0..4`，缺省 `1`。缺省值等价于 1.14.0 的 `toStringAsFixed(1)`。
- **`sumTrimZeros`**：去尾零（含孤立小数点），缺省 `false`。与 `sumDecimals` 一起决定 `{{sum}}` 的文本：`sumDecimals:2 + sumTrimZeros:true` 时 `13.0 -> 13`、`12.5 -> 12.5`、`0.0 -> 0`。
- **`summaryTemplate`**：组头右侧的单条文本模板，1..120 字符。声明后组头不再分别渲染 `countTemplate` 与 `sumTemplate`，只渲染这一条；组名、圆点、折叠交互与组名省略规则不变。
  - `{{count}}`：组内**绑定行**条数（合并后的条数，与 `countTemplate` 同义）。
  - `{{sum}}`：`sumField` 组内合计，按 `sumDecimals`/`sumTrimZeros` 格式化。
  - `{{sumOf.<field>}}`：组内任意数值字段合计（缺失或非数值按 0），同样按 `sumDecimals`/`sumTrimZeros` 格式化；一条模板最多引用 4 个不同字段。用于「合并前原始条数」这类需要插件自己聚合的量（`{{sumOf.rawCount}}` 配 `group_rows` 的 `countAs:"rawCount"`）。
  - `{{group}}`：组名。
- **窄屏**：`summaryTemplate` 文本与组名在同一行内按 `Flexible` 分配并单行省略，320dp、1.3 倍字号下不产生横向溢出；内容放得下时按自然宽度渲染。
- **拒绝条件**：`sumDecimals` 非 `0..4` 整数、`sumTrimZeros` 非布尔、`summaryTemplate` 非文本/空/超 120 字符、模板含未知占位符（如 `{{total}}`、`{{sumOf.}}`）或引用超过 4 个 `sumOf` 字段、出现未知键，均在解析期给 `VIEW_INVALID`。
- **兼容性**：`schemaVersion` 仍为 2，三个字段全部可选；未声明时组头两段文本与 1 位小数合计逐项不变，旧的 `countTemplate`/`sumTemplate` 继续生效。1.14.0 宿主解析含新字段的视图会按未知字段拒绝，因此插件须同步把 `hostRange` 下限提到 `>=1.15.0`。
- **回归**：`test/declarative_grouped_summary_test.dart` 覆盖缺省 `sumDecimals:1`/不去尾零/无 summary 的组头逐项不变、`sumDecimals:2 + sumTrimZeros` 的整数与小数合计、`summaryTemplate` 合并为单条「N 条 · X 学分」且不再出现独立条数/合计文本、`{{group}}` 与缺失字段按 0、320dp + 1.3 倍字号无溢出，以及 `sumDecimals`/`sumTrimZeros`/`summaryTemplate` 各类非法值、未知占位符、`sumOf` 字段超过 4 个与未知键的解析拒绝；`test/row_metrics_test.dart` 覆盖 `group_rows` 明细聚合的保序、默认分隔符、去空、`skipEmpty:false`、未声明时不多写键、与 `countAs`/`sumFields` 并存以及 8 条解析期拒绝。

### data.read 快照成绩口径修正（2026-12-27）

`data.read` 快照的成绩相关字段改为复用算子层公式，去掉快照自带的一份实现：

- `requiredGpa`/`requiredGpaText` 改由 `computeGradeStats` 计算，与 `grade_stats` 同源：`courseType + nature` 含「必修」、学分 > 0、有效绩点 > 0 才进入分母，无原始绩点时按五分制公式换算。
- 分布文本 `bucket90Text`/`bucket80Text`/`bucket70Text`/`bucket60Text`/`bucketFailText` 与 `numericGradeCount` 改用 `gradeDistributionCounts`。缺失分数与越界分数（<0 或 >100）不再落进 90–100 或 0–59，统一计入新增字段 `bucketNonNumericText`（形如 `非数值成绩 · 3 门`）。
- 字段总数不变的部分（`gpa`、`weightedAverage`、`totalCredit`、`earnedCredit`、`failedCount`）仍直接取 `Repository` 累计统计；`grades` 行内字段不变。
- **回归**：`test/plugin_data_snapshot_test.dart` 覆盖必修绩点三项偏差（无原始绩点回退、`nature` 单列命中、`gradePoint == 0` 不进分母）与越界分数分桶；`test/grade_metrics_test.dart` 覆盖分桶边界（100/90/60/59.9/越界/文字成绩）。宿主侧无需插件改动即可消费新字段，`hostRange` 不必调整。

### data.read 分数后缀与学分百分比字段（2026-12-27）

`data.read` 快照的 `grades` 行新增只读布尔字段 `hasNumericScoreText`，只用于视图按行判断分数后缀：

- 取值严格等于「`score` 与 `scoreText` 同时非空」（`hasNumericScoreText: g.scoreText != null && g.score != null`）。`score` 表示百分制数值，`scoreText` 保存教务原始成绩文本，两者语义独立：只有数值、只有文字、两者都缺时为 `false`。
- 用途对齐 v5.1.1 `lib/ui/grades_page.dart:1134` 的后缀条件：该基准只在 `score` 与 `scoreText` 同时存在时给分数右侧追加小字「分」。插件侧应把它当作后缀开关，`scoreDisplay` 的取值口径不变（`scoreText ?? score?.toString() ?? '--'`）。
- 该字段是向后兼容的行内追加，未提升协议版本号：旧宿主不提供时插件取到 `null`，`when` 的 `varEquals: true` 与 collection 行绑定都会把缺失值当作不成立，旧行为退化为「不追加后缀」。
- **回归**：`test/plugin_data_snapshot_test.dart` 的「`hasNumericScoreText` 仅在分数与原始文字同时存在时为真」覆盖四类行——纯数值（`false`）、数值 + 原始文字（`true`）、纯文字如「优秀」（`false`）、分数与文字都缺（`false`），并断言四个取值都是布尔。

同批为学分进度通栏（`G-16`）补一个只读整数 `creditRatioPercent`：

- 取值 `(creditRate * 100).round()`，其中 `creditRate = planTotalCredit <= 0 ? 0.0 : (earnedCredit / planTotalCredit).clamp(0.0, 1.0)`，即先按比例 clamp 到 0..1 再取整，输出恒在 0..100，与旧版 `creditRatioText` 的 clamp 0–100 加四舍五入一致。
- 需修学分为 0 时不做除零，`creditRate` 为 0、百分比直接给 0；已修学分超过计划总学分（含计划外学分）时按 100 封顶，插件直接展示即可，不需要在视图侧再截断。
- 与既有 `creditRate`（0..1，clamp 后给视图画进度条）分工不同：`creditRate` 供进度条比例，`creditRatioPercent` 供百分比文案，插件不需要再自算取整。
- 同为向后兼容追加，未提升协议版本号；旧宿主缺该字段时取到 `null`，依赖它的视图应容忍缺省。
- **回归**：`test/plugin_data_snapshot_test.dart` 的「`creditRatioPercent` 按 已修/需修 四舍五入，需修为 0 时给 0」覆盖 37/54 → `69`、40/40 → `100`、已修 20 / 计划 10（原始 200%）→ `100`、计划外已修但计划内总学分为 0 → `0`，并断言取值是 `int`。
### data.read 试算输入字段 simGpa / simCredits / simCreditsText（2026-12-28）

`data.read` 快照顶层新增三个只读字段，供绩点试算直接作为 `gpa_projection` 的输入，口径与既有 `grade_stats` 算子的 `saveSimGpaAs`/`saveSimCreditsAs`/`saveSimCreditsTextAs` 输出逐项一致（同源 `computeGradeStats`，`lib/plugins/runtime/grade_metrics.dart`）：

- `simGpa`（double）：有效成绩集合上的 Σ(有效绩点 × 学分) / 学分。
- `simCredits`（double）：有效成绩集合的学分合计。
- `simCreditsText`（string）：`simCredits` 保留 1 位小数的文本（`toStringAsFixed(1)`，如 `5.0`）。

语义：

- **有效成绩集合**：`credit > 0` 且 `score` 或 `gradePoint` 至少一项非空的记录，与 v5.1.1 `simulateGpa` 的 `included` 同口径；挂科学分也计入分母（有效绩点按 `effectiveGradePointOf` 取原始 `gradePoint`，无原始绩点时分数低于 60 计 0，否则 `(score / 10 - 5).clamp(0, 5)`）。
- **空集合**：`simCredits == 0` 时 `simGpa = 0.0`、`simCreditsText = '0.0'`。
- **与既有字段的分工**：`gpa` 的分母只含有效绩点 > 0 的记录，`totalCredit` 包含全部记录（含无分数/无绩点），两者都取不到试算所需的 P 与 C；需要复现 v5.1.1 试算时把 `simGpa`/`simCredits` 分别作为 `gpa_projection` 的 `currentGpa`/`currentCredits`。
- **与 `grade_stats` 一致**：`grade_stats` 已输出同名 `simGpa`/`simCredits`/`simCreditsText`；快照字段与其同源同口径，插件不需要再自行累加。`grade_stats` 的输入是插件传入的成绩数组，快照字段直接基于快照内 `grades` 计算。
- **兼容性**：向后兼容的顶层追加字段，未提升协议版本号（当前协议 `1.31.0`）；旧宿主缺字段时取到 `null`，依赖该字段的流程/视图应容忍缺省。
- **回归**：`test/grade_trial_projection_vectors_test.dart` 3 条——快照字段断言（`simCredits=5`、`simGpa=12/5`、`simCreditsText='5.0'`）、3.3 反例（只有 `simGpa`/`simCredits` 能还原 v5.1.1 试算结果）、3-1~3-10 十组向量经 `gpa_projection` 复现 v5.1.1；本轮实跑 3/3。

### 紧凑单行控件与主题跟随 warm 色调（2026-12-27，协议 1.16.0）

- **`row.flex` 的 `0`**：`flex` 数组仍须与 `children` 等长，取值放宽为 0..8；`0` 表示该槽位按内容取自然宽度（`IntrinsicWidth`），不参与剩余空间等分。`icon` 与竖向 `divider` 继续按固定尺寸渲染，不受 `flex` 影响；缺省数组时所有可拉伸子节点仍等分为 1。
- **使用场景**：「下拉选择 + 累积标签 + 眼睛开关」这类行，主字段写 `1`、标签与开关写 `0`，320dp 级窄屏下主字段吃掉剩余宽度、开关按图标加标签的自然宽度排版，不再被平均分成三份后折行。`test/declarative_row_density_test.dart` 覆盖 320dp 下自然宽度大于等分宽度、开关标签单行（`maxLines: 1`、`softWrap: false`）与非法负权重拒绝。
- **`toggle.iconOnly`**：可选布尔，缺省 `false`；为 `true` 时只渲染 20px 眼睛图标（`visibility_outlined` / 隐藏后 `visibility_off_outlined`），点击行为、动作派发与 `valueVar` 语义与带文字版本完全一致，`label`/`altLabel` 转为 `IconButton.tooltip` 无障碍提示。用于还原 5.1.1 成绩页右上角仅图标的隐藏成绩入口。
- **`warm` 跟随主题**：`panel.tone: warm`、`styledText.color: warm` 与 `pages.<id>.background: warm` 不再使用固定暖米色（原 `#FFF5E6` / 文字 `#9A6413` / 页面 `#FFF8EC`）。面板取 `primaryContainer` 以 0.85（深色 0.75）叠加 `surface`，描边取 `primary` 28% 叠加容器色，文字取 `onPrimaryContainer`，页面背景回到主题 `surface`。切换雾蓝等冷色主题后不再残留琥珀底。
- **浅色容器层级**：浅色 `primaryContainer` 明度由 0.91 调整为 0.85、色度取原值 1.3 倍（0.14..0.60 夹紧），雾蓝对应约 `#C3CFE9`，与 5.1.1 统计卡的浅蓝面板同档；`onPrimaryContainer` 明度同步压到 0.26，保证所有内置主题的 hero 文字对比不低于 3.7。
- **回归**：`test/theme_md3_hero_container_test.dart` 覆盖浅色容器色相/色度/明度区间、全主题对比度与深色公式不变；`test/declarative_hero_tone_test.dart` 覆盖 warm 面板与文字随种子色变化；`test/declarative_row_density_test.dart` 覆盖 `flex: 0`、`iconOnly` 与非法参数。

### 日期与学期周次计算 date_calc（2026-12-27，协议 1.17.0）

flow v2 新增只读动作 `date_calc`，补齐学期起始日、自然日差、周次与 ISO 日期格式化的通用计算。动作不读取宿主课表或校历，不内置学校规则，全部输入由插件提供。

- **参数**：`input` 可选变量名，接受 ISO 日期/时间或 `DateTime`，省略时取当前时间；`start` 可选学期第 1 周周一，接受同一日期格式。至少声明一个输出：
  `saveDateAs`（`YYYY-MM-DD`）、`saveDateTimeAs`（本地 ISO 时间）、`saveWeekdayAs`（1=周一..7=周日）、`saveWeekdayNameAs`（周一..周日）、`saveDayOffsetAs`（相对 `start` 的自然日差，开学前为负）、`saveWeekAs`（相对 `start` 的 1 基周次，开学前为 0，不按学期总周数截断）、`saveTermStartAs`（归一化起始日）、`saveWeekStartAs`/`saveWeekEndAs`（目标日期所在周一/周日）。
- **约束**：未提供 `start` 时只允许日期、时间和周区间输出；声明 `dayOffset`、`week` 或 `termStart` 会在解析期以 `FLOW_INVALID` 拒绝。`input` 为空白时所有声明输出写空串；非法日期或声明了 `start` 但起始日空白/非法时以 `FLOW_INPUT_INVALID` 失败关闭。`weekOf` 口径与 `Semester.weekOf` 一致，周日仍属同一周。
- **示例**：`{"id":"week","op":"date_calc","input":"nowIso","start":"semesterStart","saveDateAs":"todayDate","saveDayOffsetAs":"termDay","saveWeekAs":"termWeek","saveWeekStartAs":"weekStart","saveWeekEndAs":"weekEnd"}`。
- **回归**：`test/date_calc_flow_test.dart` 6 条覆盖自然日差/周次/周区间、开学前周次为 0、无起始日、周日边界、只写声明输出、空输入、非法起始日、未知字段、空输出与缺少 `start` 的解析期拒绝；`test/declarative_date_controls_test.dart` 的既有 `date_math` 用例保持通过。
- **兼容性**：`date_math` 的偏移、今日下限与 ISO 输出语义不变；依赖 `date_calc` 的插件把 `hostRange` 下限写为 `>=1.17.0`。

### 紧凑筛选与扁平折叠区参数（2026-12-28，协议 1.19.0）

- **适用位置**：`select` 新增可选 `compact`（布尔，默认 `false`）与 `icon`（通用图标白名单字符串）；`toggle` 新增可选 `icon`、`activeIcon`（通用图标白名单字符串）；`collection` 新增可选 `searchTrailing`（节点数组，上限与既有子节点一致）与 `hideSortMenu`（布尔，默认 `false`，设为 `true` 时隐藏集合自身的排序按钮以配合折叠区标题行排序）；`collapsible` 新增可选 `flat`（布尔，默认 `false`）、`collectionSortFor`（集合 id 或 bind）与 `subtitleInline`（布尔，默认 `false`）。
- **渲染行为**：
  - `select.compact: true` 时不渲染浮动 `labelText` 外框，改用单行省略的紧凑胶囊下拉（34–40dp 高、圆角 10/11）；提供 `icon` 时渲染前缀图标并采用中性胶囊样式，适合卡片顶部的学期切换；未提供 `icon` 时选中非「全部/全部修读记录」项显示强调色。
  - `toggle.icon` 非空时渲染方形图标开关（34×34dp、圆角 10、激活态 error 浅底与边框），未设置 `activeIcon` 时切换前后沿用同一图标；若同时设置 `iconOnly: true`，则渲染紧凑 IconButton 并使用对应图标。
  - `collection.searchTrailing` 非空且页面配置了 `searchHint` 时，搜索框占据剩余宽度，尾部控件排在同一行；没有 `searchHint` 时作为独立子节点渲染在 header 前。
  - `collapsible.flat: true` 时不渲染卡片外框与 17px 大标题，标题区改为「标题 + 副标题（单行省略）+ 展开箭头」左侧紧凑行；`collectionSortFor` 指向的集合若声明了 `sorts`，其排序菜单显示在同一标题行右侧并共享同一排序状态。
- **兼容性**：所有新字段均可选且缺省保持旧渲染路径；使用新字段的插件把 `hostRange` 下限写为 `>=1.19.0`。
- **回归**：`test/declarative_compact_filter_test.dart` 覆盖缺省路径不变、参数类型/图标白名单拒绝、紧凑下拉与方块开关交互、同行搜索尾部控件及跨容器排序菜单同步。

### date_calc 分钟偏移 offsetMinutes（2026-12-27，协议 1.18.0）

`date_calc` 新增可选参数 `offsetMinutes`，用于从开始时刻推导固定时长结束时刻，例如复习任务固定 90 分钟。

- **参数**：`offsetMinutes` 为可选整数，缺省 `0`；允许 `-5256000..5256000`（±3650 天），负值向过去移动。越界、浮点、字符串或布尔值在解析期以 `FLOW_INVALID` 拒绝。
- **计算顺序**：`input` 先按 `DateTime.toLocal()` 归一化，再以经过时长 `Duration(minutes: offsetMinutes)` 加减，最后计算日期、星期、自然日差、周次、周区间与 `dateTime`。负偏移与跨午夜、跨月、跨年均按偏移后的本地日期计算。
- **时区**：无时区的 ISO 日期/时间按本地时间解释，`Z` 或显式偏移的输入先换算到本地时间；`offsetMinutes` 是绝对经过分钟，不是墙钟字段加减。`saveDateTimeAs` 输出本地 ISO 时间，不带 `Z` 后缀。
- **`start` 边界**：偏移只作用于目标 `input`，`start` 仍表示学期第 1 周周一；目标跨过 `start` 时自然日差与周次随偏移后的日期变化。未声明 `offsetMinutes` 时行为与 1.17.0 完全一致。
- **示例**：`{"id":"end","op":"date_calc","input":"reviewStartAt","offsetMinutes":90,"saveDateTimeAs":"reviewEndAt"}`。
- **回归**：`test/date_calc_flow_test.dart` 10 条，新增正向 90 分钟跨午夜到次日、负向 90 分钟跨月、UTC 输入本地化、运行期输出与 `±5256000` 边界/非法类型拒绝；原有 1.17.0 用例保持通过。`test/host_protocol_version_test.dart` 断言协议常量为 `1.18.0` 并接受 `>=1.18.0` 下限。
- **兼容性**：字段可选且缺省保持旧行为；依赖 `offsetMinutes` 的插件把 `hostRange` 下限写为 `>=1.18.0`。

### school.profile 通用学校档案贡献（2026-12-28，协议 1.20.0）

外部插件可在 schemaVersion 2 清单中用 `school.profile` 声明学校档案。该贡献
不执行 flow、不引用 view，也不包含宿主内置的学校值；档案字段全部来自插件，
宿主只做格式、范围和来源归属校验。

- **清单结构**：
  ```json
  {
    "schemaVersion": 2,
    "contributes": [
      {
        "slot": "school.profile",
        "profile": {
          "id": "example",
          "name": "Example University",
          "shortName": "Example",
          "tagline": "Campus profile",
          "sourceKinds": [{"id": "primary", "label": "Primary"}]
        }
      }
    ]
  }
  ```
- **字段**：`id`、`name`、`shortName`、`tagline` 必填；可选 `casBaseUrl`、
  `vpnHint`、`sourceKinds`、`defaultSchedule`、`calendar`、`holidays`、
  `bands`、`generalRequirements`、`campusLinks`、`contacts`、`shuttles`、
  `facilities`。`campusLinks.url` 只接受无凭据的 HTTP(S) 地址，`casBaseUrl`
  只接受不带路径的 HTTPS 源；所有列表均有上限，未知字段与越界值会被拒绝。
- **生命周期**：宿主在安装、更新、启用、回滚和卸载后按当前启用插件集合
  原子重建 `SchoolProfileRegistry`；停用或卸载立即移除对应档案。同一
  `profile.id` 不允许被两个插件声明，冲突时保留上一次完整注册结果。
- **无校本回落**：注册表为空时 `fallback` 抛出
  `SCHOOL_PROFILE_REGISTRY_EMPTY`，不会回落到任何默认学校；插件贡献只
  在启用状态下可见。
- **回归**：`test/school_profile_registry_test.dart` 覆盖全部字段、序列化、
  非法 URL/日期与注册冲突；`test/school_profile_plugin_lifecycle_test.dart`
  覆盖安装、停用、重新启用、无档案更新与卸载。依赖该贡献的插件把
  `hostRange` 下限写为 `>=1.20.0`。

### row 主轴对齐 mainAxisAlignment（2026-12-28）

`row` 新增可选字符串字段 `mainAxisAlignment`，用于控制行内子槽在水平主轴上的排列位置：

- **取值与默认**：仅支持 `start`、`center`、`end`，缺省 `start`，与既有 `Row` 默认行为一致。未声明该字段的既有视图逐项渲染不变。
- **与 `alignment`、`flex` 的分工**：`alignment` 继续对应竖向交叉轴对齐（`CrossAxisAlignment`），`mainAxisAlignment` 对应横向主轴对齐（`MainAxisAlignment`）。`flex: 0` 槽位仍以 `IntrinsicWidth` 按内容取自然宽，`icon` 与竖向 `divider` 仍按固定尺寸渲染。
- **自然宽槽位组贴右**：当一行形如 `flex: [0, 1]`（左紧凑信息组 + 右 `Expanded` 槽）且右槽内部又是一个 `flex: [0, 0, 0]` 的自然宽子行（例如「`37.0 / 54.0` + `查看` + `chevronRight`」）时，内部子行虽然宽度被 `Expanded` 拉满，但子项默认从左端起排，视觉上落在胶囊中段偏右。此时把内部子行设为 `"mainAxisAlignment": "end"`，即可让这组自然宽内容整体贴到该行右端，同时保留左组紧凑排列，无需给内部文本硬塞多余弹性槽。
- **示例**：
  ```json
  {
    "type": "row",
    "alignment": "center",
    "mainAxisAlignment": "end",
    "gap": 4,
    "flex": [0, 0, 0],
    "children": [
      {"type": "styledText", "value": "{{creditPlanEarnedText}} / {{creditRequiredTotalText}}", "fontSize": 11.5, "style": "headline", "color": "hero", "maxLines": 1, "disableTextScaling": true},
      {"type": "styledText", "value": "查看", "fontSize": 10.5, "style": "cardTitle", "color": "heroSecondary", "maxLines": 1, "disableTextScaling": true},
      {"type": "icon", "name": "chevronRight", "size": 15, "tone": "heroSecondary"}
    ]
  }
  ```
- **拒绝条件**：取值不在 `start`/`center`/`end` 内（包括 `spaceBetween`、`between`、非字符串类型）时，解析期以 `VIEW_INVALID`（`$path.mainAxisAlignment 无效`）拒绝；未知字段仍按既有 `_keys` 规则拒绝。
- **协议与兼容性**：`schemaVersion` 仍为 `2`，字段可选；该能力随协议 `1.27.0` 提供（`kHostProtocolVersion` 当前为 `1.31.0`）。`1.26.0` 及更早宿主遇到未识别的 `mainAxisAlignment` 会按未知字段拒绝，依赖该字段的插件必须把 `hostRange` 下限设为 `>=1.27.0`。
- **回归**：`test/declarative_row_main_axis_alignment_test.dart` 11 条覆盖缺省 `start` 与三值解析、8 类非法值拒绝、未声明时左起紧凑堆叠不变、`end` 下学分进度 trailing 贴右且左组紧凑、`center` 居中，以及 320/360/411dp × light/dark × 1.3 倍全局字号下高字重（w700/w600）文案贴右、单行固定字号且无溢出。

### 正文结构化 text_sections（2026-12-28，协议 1.30.0）

- **用途**：把插件提供的长正文（班级/专业介绍、招生简章正文等）按换行合并成段落、把「序号小标题 + 粘连正文」切开，并生成一句话摘要。规则形状对齐 v5.1.1 的正文渲染实现（`lib/data/innovation_classes.dart:32-100` 的 `paragraphs`/`summary`，`lib/ui/innovation_classes_page.dart:392-457` 的 `_isHeading`/`_headingText`/`_restText`），但词表与阈值全部由插件声明。
- **字段**：

  | 字段 | 必填 | 取值 |
  | --- | --- | --- |
  | `input` | 是 | 正文变量名，运行时须为字符串 |
  | `saveAs` | 是 | 结果变量名，输出 `Map` |
  | `headingTitles` | 否 | 1..64 项数组，每项 1..16 字符；小标题词表 |
  | `summaryAnchor` | 否 | 1..32 字符；摘要锚点，缺省不启用 |
  | `shortHeadingMaxChars` | 否 | 1..40，缺省 20；「（」开头短行判定为小标题的长度阈值 |
  | `fallbackHeadingMaxChars` | 否 | 1..40，缺省 8；词表未命中时兜底标题的截取字数 |
  | `summaryMinChars` | 否 | 1..1000，缺省 60；摘要累计长度阈值 |
  | `summaryMaxChars` | 否 | 1..1000，缺省 62；摘要输出上限，不得小于 `summaryMinChars` |

- **分段规则**：按 `\n` 拆分并逐行 `trim`，空行丢弃；整行只由 `：:，。；、（）()` 组成时并入上一段；命中中文序号（`^[一二三四五六七八九十]+、`）或阿拉伯数字序号（`^\d+[.、]`）的行另起一段，首行无论内容都另起一段，其余行并入上一段。
- **小标题判定**：整段命中中文序号开头、以「（」开头且长度不超过 `shortHeadingMaxChars`、或命中阿拉伯数字序号开头三类之一即视为小标题。
- **小标题拆分**：只对中文序号前缀段做拆分。标题取「序号 + 词表最长前缀」；词表全不命中时退回「序号 + 遇到 `，。；：、（` 前至多 `fallbackHeadingMaxChars` 字」。标题后粘连的正文截出为 `body`，并去掉开头的 `：:，。；、` 与空白。阿拉伯数字序号段与「（」短行整段作为标题，不再切分粘连正文（与基准一致）。
- **摘要规则**：定位第一个包含 `summaryAnchor` 的段落，取其锚点后内容（去掉开头分隔标点）并续接后续段，直至长度达到 `summaryMinChars`；续接过程中遇到中文序号标题立即停止（阿拉伯数字序号段仍会续接，与基准一致）。锚点缺失或未命中时退回「首个非中文序号段」。结果 `trim` 后超过 `summaryMaxChars` 时截断并追加「…」，没有任何可摘要段落时输出空串。
- **输出**：`paragraphCount`、`headingCount`、`summaryAnchorFound`、`summary`、`paragraphs[]`（每项 `text` 为合并后整段、`isHeading`、`title`、`body`，非小标题段 `title`/`body` 为空串）。
- **失败码**：输入变量不存在 → `FLOW_VARIABLE_MISSING`；输入不是字符串 → `FLOW_INPUT_INVALID`；输入超过 20000 字符 → `FLOW_INPUT_TOO_LARGE`；输出变量与既有输出重名 → `FLOW_INVALID`。
- **校本边界**：宿主不内置任何中文标题词表、摘要锚点、课程或学校词语；缺省阈值只是通用排版常量。轨迹只记录 `paragraphs`/`headings`/`summaryLength` 三个计数，正文与摘要原文不进 trace。
- **协议与兼容性**：`schemaVersion` 仍为 `2`，算子随协议 `1.30.0` 提供（`kHostProtocolVersion` 当前为 `1.31.0`）。`1.29.0` 及更早宿主按 `FLOW_UNKNOWN_OP` 拒绝，依赖该算子的插件必须把 `hostRange` 下限设为 `>=1.30.0`。
- **回归**：`test/text_sections_flow_test.dart` 32 条，覆盖纯函数的段落合并（空行、纯标点行、粘连行）、三类小标题判定与阈值边界、最长前缀与兜底标题拆分、摘要四条分支与截断、参数范围校验，以及 flow 层的未知字段/词表/锚点/阈值拒绝、输出结构、trace 不含正文、变量缺失与类型错误、输出重名。

### sourceSync 同源多数据集与 16 项上限（2026-12-28，协议 1.31.0）

- `pages.<id>.sourceSync.<group>` 每个组接受 1..16 项，整个 `sourceSync` 最多 64 个组；每项结构不变：`{action, sourceId, enabledField, label?}`。同一 `sourceId` 可以重复出现，用于课表、考试、成绩、培养方案、学籍等数据集拆分；仅完全相同的 `action + sourceId` 去重，递归 action 仍拒绝。
- 每个条目独立解析流程、独立 `dryRun` 预览/事务写回。某数据集失败、为空或校验不通过时保留该项旧数据，其他数据集已提交结果不回滚；同源某项返回登录失效或网络不可用时，该源剩余项记为「已跳过」并继续其他源。
- 源卡按 `sourceId` 聚合全部条目：全部成功显示「同步成功」，有成功有失败显示「部分成功」，全失败且登录失效显示「需要重新登录」，全失败且网络不可用显示「网络不可用」，其余显示「同步失败」。逐数据集标签、状态、摘要与「已跳过」保留在批次详情。
- 宿主写入源级 `sourceSyncResults:[{sourceId,label,ok,partial,summary,needsLogin,offline}]`，同页逐数据集结果写入 `sourceSyncDatasetResults:[{sourceId,action,label,statusLabel,statusTone,skipped,ok,summary,needsLogin,offline}]`；`syncResultSummary/Changes` 汇总失败项标签与可读详情，SnackBar 仅一次反馈并提供「详情」sheet。
- `lastSuccessfulSyncAt` 仅在整批全部启用项实际提交成功时更新；部分成功不会把全局时间戳改为成功。依赖该编排语义的插件 `hostRange` 下限必须写 `>=1.31.0`；`1.30.0` 及更早宿主按旧「每源一项」去重，无法运行同源多数据集模型。
- **回归**：宿主 `test/source_sync_flow_test.dart`、`test/external_plugin_source_sync_flow_test.dart` 覆盖重复源条目、独立提交、部分成功、登录/离线跳过、源级聚合与持久化；插件 `.95` 合成验证器覆盖五项独立写回、空结果保留、会话失效单项失败与 partial 映射。
