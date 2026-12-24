# 插件市场核心与真实商店安装（P5 进行中）

- 状态：P5 进行中。本地安装事务、信任/批准门禁、依赖检查、更新回滚、启停与保留数据卸载已实现；**2026-12-22 新增真实商店安装与管理垂直切片**：`PluginStoreService` 从发现目录解析来源，下载制品/签名/公钥，校验大小、SHA-256、包身份、发布者指纹与 Ed25519，持久化用户信任，再经市场核心安装/更新；商店页显示确认弹窗与已安装状态，插件管理页管理第三方插件。实机已从官方 GitHub 安装 `cn.swust.campus-index` 并验证停用持久化、启停、保留数据卸载与重装；真实双版本更新/回滚实机、AtomGit 制品实机、权限升级确认与声明式页面运行入口仍待完成。
- 实现：`lib/plugins/marketplace/plugin_marketplace.dart`、`plugin_store_service.dart`、`marketplace_discovery.dart`、`lib/ui/plugin_store_page.dart`、`lib/ui/plugin_manager_page.dart`；测试 `test/plugin_marketplace_test.dart`、`test/plugin_store_service_test.dart`（4 条）、`test/plugin_store_ui_test.dart`（2 条）。证据：[垂直切片验收](acceptance/P5-store-install-vertical-slice.md)。依赖 P1 运行时、P4 制品/签名/候选模型。
- 插件管理页与子功能（2026-12-22）：管理页把第三方插件区域放在最上方；第三方卡片读取已安装制品清单的 `features` 字段展示子功能列表，停用插件也通过 `describeActive` 保留元数据展示。清单 v1 的可选 `features` 是 1..20 项、每项 1..80 字的字符串数组，旧清单缺字段时为空。正式版 `cn.swust.campus-index@0.2.0` 更名为「西南科技大学校本助手」，声明校园入口索引与教务系统同步等待接入项（明确标注待接入，不计为当前可执行能力）。
- 发现源约定（2026-12-22 调整）：发布链路以 GitHub 为主仓库、AtomGit 自动同步；用户端插件商店默认只展示一个 **西南科技大学插件市场（AtomGit）**（当前为临时测试内置，后续会移除此默认预置）。旧版本保存的官方 GitHub + AtomGit 双源配置在解码时自动迁移为 AtomGit 单源（保留启停状态与用户自定义仓库），不再显示两个官方源。

## 1. 数据布局

`rootDirectory` 由宿主提供（生产应位于应用私有目录，具体接入鸿蒙时再确定）：
- `registry.json`：canonical JSON，`schemaVersion:1`，记录每个插件 id 的 `activeVersion`、`enabled`、`versions`、`previousVersion`、`source`；写入 `.tmp` 后 rename 原子替换。
- `packages/<pluginId>/<version>.gnplugin`、`.sig.json`、`.publisher.json`：保存通过验签的制品、签名与发布者公钥。
- `data/<pluginId>/`：插件私有数据目录；市场核心负责命名空间保留，卸载默认保留，`purgeData:true` 才清除。
- `plugin_consents.json`：宿主拥有的安装确认/运行授权指纹记录，只保存插件身份与 `sha256(插件 id + 发布者 keyId + 实际 registry.source + 规范化权限/精确源)` 及用途（`install` 或旧版运行同意），不保存 Cookie/账号/令牌，也不进入插件可写目录。商店确认安装/更新时以 `permissionsConfirmed: true` 写入 `install` 记录（默认 `false`，Agent 安装固定不写入）；旧版已保存的 page/run 同意记录继续兼容；停用、卸载、回滚或用户在管理页点击「撤回授权」时清除对应记录，管理页可再次「启用运行授权」。
- `.staging/`：安装暂存，普通执行后清理。交易失败只在 registry 写失败时删除本次新写入版本，不删除旧活跃/回滚版本。

## 2. 生命周期与安全门禁

1. **安装 `install(candidate,userApproved:)`**：要求用户显式批准、候选发布者 keyId 位于宿主 `trustedPublishers` 集合；再次校验候选签名、制品结构及目标 `hostVersion` 兼容；依赖须已安装且活跃版本满足声明范围，候选替换后在整个活跃依赖图上做环检测，成环返回 `DEPENDENCY_CYCLE` 且不写入包；P1 清单一层已拦截自依赖，市场层保留自依赖检查作为防御。同一 id 其他版本已存在时报 `PLUGIN_ALREADY_INSTALLED`（升级走 update），同版本同摘要幂等，同版本不同内容报 `VERSION_CONFLICT`。
2. **更新 `update(candidate,userApproved:)`**：目标已安装，候选版本必须高于当前活跃版本；复验信任/签名/兼容/依赖；以候选清单替换目标当前清单后在活跃依赖图上做 DFS 环检测，新增相互依赖在提交制品/登记前报 `DEPENDENCY_CYCLE`；成功后记录 `previousVersion`，旧版本制品留作回滚。安装与更新分离，直接 install 其他版本被拒。
3. **回滚 `rollback(id)`**：有上一版本时先校验该版本落盘制品与签名仍完整，再切换 active/previous；没有回滚点报 `NO_ROLLBACK`。
4. **启停 `setEnabled(id,bool)`**：状态持久化；停用后 `loadActive` 报 `PLUGIN_DISABLED`，不加载运行时对象；停用同时清除该插件的运行授权记录，启用恢复同一活跃版本但需在插件管理页启用运行授权后页面/同步才可执行。
5. **卸载 `uninstall(id,purgeData:)`**：已启用插件若依赖该 id 报 `DEPENDENCY_IN_USE`；从 registry 移除并删除该 id 包目录并清除运行授权；默认保留数据，重装后原数据可读。
6. **加载 `loadActive(id)`**：从 registry 找 activeVersion，要求 enabled，再读取制品+签名+公钥重新验签、校验 id/version 槽一致与目标宿主兼容，最后返回 P1 `ExternalPlugin`。落盘制品被改、发布者从信任集合移除、包缺失/损坏均以 `MARKET_CORRUPT` 或 `PUBLISHER_UNTRUSTED` 等错误拦截。

读取上限：`registry.json` ≤1 MiB（超限 `REGISTRY_INVALID`），落盘 `.gnplugin` ≤9 MiB（超限 `MARKET_CORRUPT`），`.sig.json`/`.publisher.json` 各 ≤128 KiB；以流式分块累计，超出上限即停止读取，不先整体载入内存。

错误类型 `MarketException(code,message)`。写操作通过 Future 队列串行，首次自动加载/创建 `registry.json`。`installedPlugins()` 是已加载内存视图，首次操作前以异步 `get` 触发加载。

## 3. 验证

`flutter test --no-pub test/plugin_marketplace_test.dart --reporter expanded --timeout 30s`：**9/9 通过**；`flutter analyze --no-pub lib/plugins/marketplace lib/plugins/sdk test/plugin_marketplace_test.dart` 无问题（格式见最终检查）。

覆盖：受信安装/加载/重开登记；未批准、未受信、签名错配、宿主不兼容写入前拦截；依赖缺失/版本不兼容/启用依赖阻止卸载；更新上一版本/回滚/旧版本更新被拒/非递增与安装旧版本被拒/同版本不同内容冲突；停用持久化与未知目标/无回滚点；落盘篡改与发布者移出信任；默认保留数据与 purgeData；更新引入相互依赖时检测环、拦截且旧版本仍为活跃，无新版本残留；登记与制品超过读取上限时在解析前拦截。仅使用临时目录、合成 demo 插件与测试 Ed25519 密钥。

## 4. 未完成

- 真实 GitHub/AtomGit 拉取、镜像一致性、限流/重试、重定向策略与 P4 模板仓库在线发布未完成。
- 用户把发布者加入信任集合的 UI/首次信任（TOFU/指纹确认）、权限升级重新确认、来源切换提示未实现；当前 trustedPublishers 由构造注入。
- 市场浏览器/详情/导入仓库链接/更新差异/错误提示 UI 尚未实现；核心未接入生产 AppState/启动装配。
- 未在鸿蒙模拟器做真实安装/启停/回滚验收，也无真实网络插件；当前是离线核心检查点，不可视为 P5 完成。

## 统一插件市场仓库规范（2026-12-22）

- `GridNova-Campus-SWUST-Plugins/spec/README.md` 给出可复制到任意学校/社区仓库的标准：catalog 条目字段、不可变版本目录、manifest/flows/views 白名单、精确 HTTPS 权限、无私有代码/私钥、SemVer 升级与回滚。
- `spec/schemas/` 提供 manifest/flows/views/proposal/action JSON Schema，`spec/templates/school_plugin.template.json` 使用 `[SCHOOL_*]` 占位符。
- `tools/validate_repo.py` 仅用 Python 标准库校验：目录/清单/权限/features 与 catalog 一致、附件存在且 sizeBytes/SHA-256 匹配、拒绝提交 signing-key.json；本仓库运行结果为 `OK catalog plugins=1 validated`。

## catalog@2 标准化元数据（2026-12-23）

- 插件仓库目录标准升级为 gridnova-plugin-catalog@2：每个插件条目必填 version（当前插件版本 SemVer）、channel（stable/beta/experimental）、hostRange（插件协议兼容范围，须与 manifest 一致）、supportedAppVersions（基础软件版本范围）与 tags。
- tags 为 1..12 个不重复小写标签；强制包含归属标签 gridnova.campus.plugin，官方自维护插件可加 gridnova.official。
- 同一插件 id 在 catalog 只登记一个当前版本，历史版本目录保持不可变用于回滚。
- 应用端 PluginCatalogEntry 解析这些字段并在商店卡片与安装确认弹窗展示插件版本、渠道、基础软件兼容范围、标签；只要声明 tags 就必须包含归属标签。下载验签后额外比较 catalog.hostRange 与制品 manifest.hostRange，不一致以 CATALOG_HOST_RANGE_MISMATCH 拒绝。
- 旧目录缺省 tags/hostRange 等字段继续兼容解析；官方仓库 tools/validate_repo.py 严格拒绝缺失或不合规的新提交，并校验单 id 当前版本唯一、SemVer、标签、渠道与清单一致性。
