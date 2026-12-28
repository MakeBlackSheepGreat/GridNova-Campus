# 插件市场核心与真实商店安装

- 状态（2026-12-24 核对）：本地安装事务、信任/批准门禁、依赖检查、更新回滚、启停、保留数据卸载与真实商店安装/管理垂直切片已落地；普通插件安装/更新确认写入运行授权并支持管理页启用/撤回，`sourceSync` 自动写回（见[架构评审](plans/ARCHITECTURE_REVIEW.md) 与 [plugin-action-consent 验收](acceptance/plugin-action-consent-2026-12-24.md)）。基线 `da896fd` 的默认发现源曾预置单一校本 AtomGit 仓库；本批已改为默认空发现列表，发现源由用户显式配置（旧用户已保存来源保留）；真实双版本更新/回滚实机、AtomGit 制品实机与权限升级重新确认场景仍待补证。下文保留下载链路、信任门禁与 catalog@2 规范说明。
- 实现：`lib/plugins/marketplace/plugin_marketplace.dart`、`plugin_store_service.dart`、`marketplace_discovery.dart`、`lib/ui/plugin_store_page.dart`、`lib/ui/plugin_manager_page.dart`；测试 `test/plugin_marketplace_test.dart`、`test/plugin_store_service_test.dart`（4 条）、`test/plugin_store_ui_test.dart`（2 条）。证据：[垂直切片验收](acceptance/P5-store-install-vertical-slice.md)。依赖 P1 运行时、P4 制品/签名/候选模型。
- 插件管理页与子功能（2026-12-22）：管理页把第三方插件区域放在最上方；第三方卡片读取已安装制品清单的 `features` 字段展示子功能列表，停用插件也通过 `describeActive` 保留元数据展示。清单 v1 的可选 `features` 是 1..20 项、每项 1..80 字的字符串数组，旧清单缺字段时为空。旧版 `cn.swust.campus-index` 已下架删除，不再作为可安装插件分发。
- 发现源约定（2026-12-22 调整）：发布链路以 GitHub 为主仓库、AtomGit 自动同步；用户端插件商店曾默认只展示一个 **校本插件市场（AtomGit）** 临时测试源，该默认预置已于 2026-12-24 本批移除，发现源改为用户显式配置；旧版本保存的发现源按原样保留，不自动回填默认源。

## 发现仓库输入与市场标准（2026-12-28 现行）

- 用户可直接添加 `https://github.com/owner/repo`、`https://atomgit.com/owner/repo`，也可带 `/tree/<ref>[/subdir]`；应用会归一化为仓库根或子目录的 `catalog.json` raw 地址。旧版保存的 raw 清单地址继续兼容。
- 发现仓库的显示名称由 `catalog.json` 根部的 `name` 自动读取并回写；目录未声明名称时才回退到 `owner/repo`，不需要用户手写。
- 仓库根必须有 `catalog.json`；`cn.swust.campus-v2@0.1.95` 是当前唯一登记的西南科技大学校本插件，旧 `cn.swust.campus-index` 与 `cn.swust.jwglxt-sync` 已下架删除。
- 插件仓的发布规范见 `third_party/swust_plugins_repo/SPEC.md`：`plugins/` 与 `plugins-v2/` 均可登记，登记版本必须有签名制品、签名、发布者公钥、README 与离线 zip；校验命令为 `python tools/validate_repo.py` 与 `python tools/validate_v2_chain.py`。

## 1. 数据布局

宿主数据目录（生产位于应用私有目录，具体接入鸿蒙时再确定）下的固定约定：
- `<dataDir>/plugin_store/`：`PluginStoreService.rootDirectory`，包含 `marketplace/`（`PluginMarketplace.rootDirectory`）、`trusted_publishers.json` 与 `plugin_consents.json`。后者只保存插件身份与 `sha256(插件 id + 发布者 keyId + 实际 registry.source + 规范化权限/精确源)` 及用途（`install` 或旧版运行同意），不保存 Cookie/账号/令牌，也不进入插件可写目录；商店确认安装/更新时以 `permissionsConfirmed: true` 写入 `install` 记录（默认 `false`，Agent 安装固定不写入）；旧版已保存的 page/run 同意记录继续兼容；停用/回滚按当前激活版本范围收敛授权，卸载或用户在管理页显式「撤回授权」时清除对应记录，管理页可再次「启用运行授权」/「撤回授权」。
- `<dataDir>/plugin_state/<pluginId>/state.json`：`FilePluginStorage` 的插件私有状态目录，页面动作、同步运行页、后台任务与 Agent 工具共用同一约定。`AppState.pluginStore` 生产接线通过 `PluginDataPaths.pluginStateDirectory(dataDir)` 显式传入 `PluginStoreService.pluginStateDirectory`，再透传到 `PluginMarketplace.pluginStateDirectory`，不从市场或商店根目录推断父路径；未显式提供时 `purgeData:true` 只清理市场侧 `data/<pluginId>/`，不会触碰任何推测出的 `plugin_state` 路径。

`PluginMarketplace.rootDirectory`（`marketplace/`）下：
- `registry.json`：canonical JSON，`schemaVersion:1`，记录每个插件 id 的 `activeVersion`、`enabled`、`versions`、`previousVersion`、`source`；写入 `.tmp` 后 rename 原子替换。
- `packages/<pluginId>/<version>.gnplugin`、`.sig.json`、`.publisher.json`：保存通过验签的制品、签名与发布者公钥。
- `data/<pluginId>/`：市场侧插件数据目录；命名空间保留，卸载默认保留，`purgeData:true` 才与其他显式清理目标一并清除。清理时在各自根目录内使用隐藏隔离区 `.plugin_purge/<pluginId>/staged-*` 作为同根暂存，提交前失败可原子重命名回原路径，提交后清理失败则保留于此供查询和重试。
- `.staging/`：安装暂存，普通执行后清理。交易失败只在 registry 写失败时删除本次新写入版本，不删除旧活跃/回滚版本。

## 2. 生命周期与安全门禁

1. **安装 `install(candidate,userApproved:)`**：要求用户显式批准、候选发布者 keyId 位于宿主 `trustedPublishers` 集合；再次校验候选签名、制品结构及目标 `hostVersion` 兼容；依赖须已安装且活跃版本满足声明范围，候选替换后在整个活跃依赖图上做环检测，成环返回 `DEPENDENCY_CYCLE` 且不写入包；P1 清单一层已拦截自依赖，市场层保留自依赖检查作为防御。同一 id 其他版本已存在时报 `PLUGIN_ALREADY_INSTALLED`（升级走 update），同版本同摘要幂等，同版本不同内容报 `VERSION_CONFLICT`。
2. **更新 `update(candidate,userApproved:)`**：目标已安装，候选版本必须高于当前活跃版本；复验信任/签名/兼容/依赖；以候选清单替换目标当前清单后在活跃依赖图上做 DFS 环检测，新增相互依赖在提交制品/登记前报 `DEPENDENCY_CYCLE`；成功后记录 `previousVersion`，旧版本制品留作回滚。安装与更新分离，直接 install 其他版本被拒。
3. **回滚 `rollback(id)`**：有上一版本时先校验该版本落盘制品与签名仍完整，再切换 active/previous；没有回滚点报 `NO_ROLLBACK`。
4. **启停 `setEnabled(id,bool)`**：状态持久化；停用后 `loadActive` 报 `PLUGIN_DISABLED`，不加载运行时对象；停用/回滚按当前激活版本范围收敛授权（同范围保留，范围变化清理旧记录），显式撤回或卸载清除运行授权。
5. **卸载 `uninstall(id,purgeData:)`**：已启用插件若依赖该 id 报 `DEPENDENCY_IN_USE`；默认保留数据时，市场 `data/<id>/` 与显式 `pluginStateDirectory/<id>/` 均不触碰，重装后原数据可读。`purgeData:true` 仅清理被选插件的市场 `data/<id>/` 与显式 `pluginStateDirectory/<id>/`，不影响其他插件目录：
   - **预检**：任何登记/包变更前校验 pluginId、各根目录、目标目录与隔离目录；拒绝符号链接目标/隔离目录、非目录路径或解析后越出根目录的路径，失败保留原登记与包并抛 `MarketException`：`PLUGIN_ID_INVALID` / `PLUGIN_DATA_PATH_UNSAFE`；递归删除内部符号链接时只删除链接本身，不跟随到链接目标。
   - **提交前暂存/回滚**：把每个现有目标原子重命名到各自根目录下的 `.plugin_purge/<pluginId>/staged-*`；任一目标暂存失败时把已暂存目录全部重命名回原路径，登记与包不变并抛 `PLUGIN_DATA_PURGE_FAILED` 或对应预检错误；若回滚本身失败，数据保留在隔离目录并抛 `PLUGIN_DATA_PURGE_ROLLBACK_FAILED`，明确提示数据位置而不是伪称已恢复。
   - **提交点**：以 registry 写入成功并同步内存登记为提交点；registry 写入失败会回滚所有暂存目录到原路径，卸载不生效。
   - **提交后清理与重试**：提交成功后卸载已生效，暂存目录删除失败时抛 `PLUGIN_DATA_PURGE_INCOMPLETE`（插件保持已卸载，不伪称数据已清），剩余暂存保留在 `.plugin_purge` 中，可通过 `pendingPurgePaths()` 查询，并用 `retryPendingPurge({pluginId})` 重试清理（`PluginStoreService` 提供同名透传方法）；包目录清理失败抛 `PLUGIN_UNINSTALL_INCOMPLETE`。提交后清理失败的这两个错误码仍会让 `PluginStoreService.uninstall` 撤回运行授权并递增 revision 以触发宿主清理会话，然后向上抛出错误。
   - **进程中断的恢复边界**：提交前进程中断时 registry 仍保留该插件，隔离目录中的暂存属于未提交数据；此时 `retryPendingPurge` 单项与批量都会跳过并保留这些暂存（不当作已提交垃圾删除），不会误删。当前实现不自动把这类未提交暂存恢复到原路径，需人工核对 `.plugin_purge/<id>/staged-*` 后再处理；进程内可捕获的暂存/提交失败则走上述自动回滚。
6. **加载 `loadActive(id)`**：从 registry 找 activeVersion，要求 enabled，再读取制品+签名+公钥重新验签、校验 id/version 槽一致与目标宿主兼容，最后返回 P1 `ExternalPlugin`。落盘制品被改、发布者从信任集合移除、包缺失/损坏均以 `MARKET_CORRUPT` 或 `PUBLISHER_UNTRUSTED` 等错误拦截。

读取上限：`registry.json` ≤1 MiB（超限 `REGISTRY_INVALID`），落盘 `.gnplugin` ≤9 MiB（超限 `MARKET_CORRUPT`），`.sig.json`/`.publisher.json` 各 ≤128 KiB；以流式分块累计，超出上限即停止读取，不先整体载入内存。

错误类型 `MarketException(code,message)`。写操作通过 Future 队列串行，首次自动加载/创建 `registry.json`。`installedPlugins()` 是已加载内存视图，首次操作前以异步 `get` 触发加载。

## 3. 验证

`flutter test --no-pub test/plugin_marketplace_test.dart test/plugin_purge_data_test.dart --reporter expanded --timeout 30s`：当前 18/18 通过；`flutter analyze --no-pub lib/plugins/marketplace lib/plugins/runtime/plugin_data_paths.dart lib/plugins/sdk test/plugin_marketplace_test.dart test/plugin_purge_data_test.dart` 无问题。

覆盖：受信安装/加载/重开登记；未批准、未受信、签名错配、宿主不兼容写入前拦截；依赖缺失/版本不兼容/启用依赖阻止卸载；更新上一版本/回滚/旧版本更新被拒/非递增与安装旧版本被拒/同版本不同内容冲突；停用持久化与未知目标/无回滚点；落盘篡改与发布者移出信任；默认保留数据与 purgeData 清理被选插件的市场数据及实际 `FilePluginStorage` 根目录、其他插件数据保持；自定义根目录不猜测父路径；符号链接、非目录目标与越界 pluginId 拒绝清理且保留登记；多根暂存第二根失败时首根回滚、registry 提交失败回滚全部暂存、提交后清理失败保留暂存并可查询重试、进程中断后已安装插件的未提交暂存被单项与批量重试跳过保留；`PluginStoreService` 显式 `pluginStateDirectory` 透传、`AppState` 生产构造传入 `<dataDir>/plugin_state`；更新引入相互依赖时检测环、拦截且旧版本仍为活跃，无新版本残留；登记与制品超过读取上限时在解析前拦截。测试通过构造可选 `beforePurgeCleanup` 合成提交后清理失败；仅使用临时目录、合成 demo 插件与测试 Ed25519 密钥。

## 4. 未完成

- 真实 GitHub/AtomGit 拉取、镜像一致性、限流/重试、重定向策略与 P4 模板仓库在线发布未完成。
- 用户把发布者加入信任集合的 UI/首次信任（TOFU/指纹确认）、权限升级重新确认、来源切换提示未实现；当前 trustedPublishers 由构造注入。
- 市场浏览器/详情/导入仓库链接/更新差异/错误提示 UI 尚未实现；核心未接入生产 AppState/启动装配。
- 未在鸿蒙模拟器做真实安装/启停/回滚验收，也无真实网络插件；当前是离线核心检查点，不可视为 P5 完成。

## 统一插件市场仓库规范（2026-12-22）

- `GridNova-Campus-SWUST-Plugins/spec/README.md` 给出可复制到任意学校/社区仓库的标准：catalog 条目字段、不可变版本目录、manifest/flows/views 白名单、精确 HTTPS 权限、无私有代码/私钥、SemVer 升级与回滚。
- `spec/schemas/` 提供 manifest/flows/views/proposal/action JSON Schema，`spec/templates/school_plugin.template.json` 使用 `[SCHOOL_*]` 占位符。
- `tools/validate_repo.py` 仅用 Python 标准库校验：目录/清单/权限/features 与 catalog 一致、附件存在且 sizeBytes/SHA-256 匹配、拒绝提交 signing-key.json；本仓库运行结果为 `OK catalog plugins=1 validated`。
- `tools/validate_repo.py` 现在同时校验 `plugins/` 与 `plugins-v2/` 下进入 `catalog.json` 的版本目录（manifest schemaVersion 1/2、摘要与大小、离线签名包四项字节、manifest 字段一致）；`plugins-v2/` 的整条版本链结构与分支派生关系另用 `tools/validate_v2_chain.py` 校验：manifest 与 `spec/schemas/plugin_manifest.schema.json` 契约、flow op/视图节点是否在宿主支持集合内、生成脚本 `--check` 可复现、补丁二次应用守卫、验证器入口形态、分支派生造成的切片回退，以及已提交历史目录是否被改动。`tools/compose_v2_cumulative.py` 用于在内存中按序叠加多条分支补丁，核对能否合成包含全部分支切片的 cumulative 版本。

## 已上架的声明式 v2 插件（2026-12-28）

- `cn.swust.campus-v2` **0.1.95** 已用受控离线私钥签名并登记进 `catalog.json`：`channel: beta`、`hostRange >=1.31.0 <2.0.0`、发布者 `ed25519:c152c23e418c28d8`、制品摘要 `be130d7651cc9ac334e9bce31966da060027fd21024dac4a01351c2541d70f8d`、制品大小 793,355 字节；目录内含 `plugin.gnplugin`、`plugin.sig.json`、`publisher.json`、`plugin.gnplugin.zip` 与版本说明。
- 该版本只进入 GitHub 远端；AtomGit 镜像因仓库凭据失效尚未同步，恢复凭据后需要补推目录与制品。
- 版本链边界：历史版本目录与旧生成脚本的 `hostRange` 按提交时声明冻结，不改写（改写会改变 digest 并使已签包失效）；当前宿主协议只作为链头版本的安装门禁。审计结论见插件仓 `AUDIT_V2_CHAIN_2026-12-28.md`。

## catalog@2 标准化元数据（2026-12-23）

- 插件仓库目录标准升级为 gridnova-plugin-catalog@2：每个插件条目必填 version（当前插件版本 SemVer）、channel（stable/beta/experimental）、hostRange（插件协议兼容范围，须与 manifest 一致）、supportedAppVersions（基础软件版本范围）与 tags。
- tags 为 1..12 个不重复小写标签；强制包含归属标签 gridnova.campus.plugin，官方自维护插件可加 gridnova.official。
- 同一插件 id 在 catalog 只登记一个当前版本，历史版本目录保持不可变用于回滚。
- 应用端 PluginCatalogEntry 解析这些字段并在商店卡片与安装确认弹窗展示插件版本、渠道、基础软件兼容范围、标签；只要声明 tags 就必须包含归属标签。下载验签后额外比较 catalog.hostRange 与制品 manifest.hostRange，不一致以 CATALOG_HOST_RANGE_MISMATCH 拒绝。
- 旧目录缺省 tags/hostRange 等字段继续兼容解析；官方仓库 tools/validate_repo.py 严格拒绝缺失或不合规的新提交，并校验单 id 当前版本唯一、SemVer、标签、渠道与清单一致性。
