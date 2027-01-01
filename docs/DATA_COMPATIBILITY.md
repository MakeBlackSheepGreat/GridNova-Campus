# 数据升级兼容约束

这是 GridNova Campus 的长期发布门禁：新版本必须能读取并保存旧版本数据，不得以升级、插件化重构或迁移安全存储为由重建空库、静默丢弃课程/成绩/设置或让用户旧数据失去解密能力。

## 必须保持

- **密文与密钥身份**：沿用 `vault.sbk`、`vault.sbk.bak` 与既有设备密钥读取路径。旧密文必须用原设备密钥解开；导出备份保持可读。改变包装格式时先读旧格式并保留回退，不可直接换掉旧密钥。
- **鸿蒙密钥迁移特别注意**：现有 `DeviceKeyStore` 在鸿蒙上使用应用私有目录 `device_key.b64`。将来接入系统安全存储必须先在原机读取并验证旧设备密钥，再安全迁移/重新包裹为系统密钥库条目，失败时继续保留旧路径；不能直接切换后端把旧密钥当作不存在（否则旧保险库会显示“打不开”或要求重建）。BYOK 新密钥不可复用此旧回退作为生产安全存储。
- **文档结构增量演进**：新字段必须可选，缺失时使用与旧行为一致的默认值；未知/旧备份版本按支持范围迁移或在导入前明确拒绝，不能把旧文件覆盖为空。当前 `pluginFlags` 缺失默认空映射，默认插件启用状态来自内核默认值而非用户覆盖；`updateSource`/`autoCheckUpdates` 等旧缺失值有默认回退。
- **课表派生 id 的口径**：课程 id 由 `semesterId`+课程名+教师派生，时段 id 再由课程 id、星期、起止节与周次编码派生（`lib/plugins/runtime/generic_tables.dart:442,460`）。插件课表解析（`parse_timetable_table`/`parse_timetable_tables`）对缺失周次的时段，id 从「空集合编码」改为「按默认 `[1]` 编码」，使默认周次与显式 `1周` 落到同一时段 id，跨表/跨页重复的时段才能按 id 去重；宿主自建课程的 `custom-` id 与「空集合 = 每周都有」的存储语义不变。该口径变化不删除、不改写既有记录：宿主 `Repository.merge` 按来源与学期整体替换该来源时段，并保留 `adjustedFrom != null` 的用户调整（`lib/data/repository_merge_part.dart:25-30`），其他来源与学期的记录不受影响。同一时段若以新旧两种 id 并存（跨来源或插件自有存储），按自然键（课程 id + 星期 + 起止节 + 周次）合并，不得按 id 直接比对后删除或覆盖。
- **来源隔离的学业数据与学籍快照**：`planCourses`、`planRequirements` 条目新增可选 `sourceId`（宿主下发的完整来源标识，含插件命名空间）；`VaultDocument.profilesBySource` 按 `sourceId` 保存各来源学籍快照，顶层 `profile` 仍是旧库兼容与展示主记录。旧库缺少 `sourceId` 的条目按旧版/手工来源原样保留，缺少 `profilesBySource` 时按空映射读取；插件同步只替换当前来源快照，空方案/空要求/空学籍不覆盖已有值；同来源局部更新只在自身旧快照上字段合并，主 `profile` 仅在主记录为空、同来源更新或历史无来源调用时变化，其他来源只写 `profilesBySource`，不互相覆盖。
- **清理、删除来源与备份/回滚路径**：`Repository.removeSource(id)` 同步删除该来源的 `profilesBySource` 条目、来源方案/要求快照，并在主 `profile` 归属该来源时清空主记录；销毁/重建保险库、锁定/切库、明文备份导入、加密迁移与恢复只使用新文档自身的 `profilesBySource`，不得夹带旧文档映射；旧备份导入后来源映射为空，含来源快照的备份/迁移原样往返。写回失败回滚与 `SyncDocumentCheckpoint.restore` 必须恢复 `profilesBySource` 以及来源方案/要求，保持列表与映射引用可用。
- **旧版字段的只读投影**：`pdfPlan`、`sources`、`campus` 继续按原始 JSON 保存，保存与重开逐字段往返，未经插件显式写回不得改写其中内容。`lib/data/legacy_vault_view.dart` 为 `data.read` 快照提供只读归一化视图（培养方案课程、旧来源配置、脱敏认证状态），用于插件展示或按自身来源规则采用；该视图不写入保险库、插件状态与插件会话，也不输出 Cookie、原始手机号、学号与姓名。旧 `campus.cookies` 缺少服务端明确有效期，按 D-32 规则不可转成宿主持久会话，升级后需重新登录，由 `legacy.session.not_restorable` 说明码告知插件。宿主不把旧 `pdfPlan` 自动合成为 `planCourses`，避免无依据的修读状态、学年与学分进度，以及与插件来源记录重复。
- **保存安全**：沿用先写临时文件、备份旧主文件、原子替换的路径；保存失败保留内存旧文档与原文件。恢复/导入失败不得覆盖现有数据。
- **插件与市场隔离数据**：升级不得删除本地插件开关、市场登记或插件私有数据；市场卸载默认保留数据，显式清除才删除。
- **插件持久会话**：`plugin_sessions.sbk` 是与 `vault.sbk` 同目录的独立设备绑定 AES-GCM 文件，复用既有 `KeyStore`/`VaultFormat` 加密壳，只保存宿主侧脱敏会话元数据与 Cookie：服务端明确带 `Expires`/`Max-Age` 的原样保存，登录页签发的会话级 Cookie 仅在插件已授权的精确源范围内、按宿主 TTL 上限（7 天）截断保存（记录里带 `sessionOnly` 标记，恢复后仍须服务端复核）；不进入明文备份、跨设备迁移包或插件可读写的 `plugin_state`。升级不得删除仍有效的会话文件或生成明文替代；解密、格式、权限/同意指纹、保险库绑定或会话/Cookie 过期校验失败时按空会话失败关闭，不影响保险库与插件业务数据。会话级 Cookie 的到期时间按宿主 TTL 上限（7 天）截断，不等于服务端延长；宿主 TTL 上限为 7 天；恢复成功后仅进入待验证态，经服务端复核成功才显示已登录。停用、卸载、撤回运行授权、登出、导入/恢复/销毁/切换保险库或发布者变化必须清除对应会话记录与运行时 Cookie。停用与授权范围变化（权限扩大、撤回同意）只挂起：清运行时 Cookie、保留加密记录并输出 `authBlockReason`，重新启用或重新确认权限后沿用原 Cookie 恢复待验证态。同发布者、同一来源身份与同一权限快照的版本更新/回滚保留授权与会话记录；本地安装包的来源身份按插件归一为 `local://bundle`，换包文件名不算范围变化。
- **销毁本地数据范围**：`destroyVault` 经 `lib/data/local_data_wipe.dart` 按固定白名单清理保险库与备份、插件商店、`plugin_state`、插件会话、后台任务记录、Agent 聊天/密钥、鸿蒙回退设备密钥与打开计数；只删除数据根目录内的已知名称，符号链接只删除链接本身。逐项返回结果，未清干净时必须通过 `statusMessage` 与数据管理页提示，不得显示「已销毁」成功文案。该操作不等同于卸载插件的「保留数据」路径。

### 2027-01-01 会话身份与来源身份迁移

- **会话指纹**：记录里的 `fingerprint` 由「插件/发布者/来源/权限快照」改为只含插件 id 与发布者（`pluginSessionFingerprint`）。旧记录不删除：读侧用记录自带的原始来源与发布者重算旧式指纹，命中即就地改写为新指纹（`source` 同时归一为 `local://bundle`）。
- **授权指纹**：`pluginConsentFingerprint` 计算时对来源做 `pluginSourceIdentity` 归一；查询与 `retainAuthorizationFor` 同时接受「归一来源」与「原始来源」两枚指纹，升级前写入的授权记录继续有效。
- **已知一次性代价**：旧记录不保存来源原文，因此「旧记录 + 包文件名已变」这一种组合无法重算出同一指纹，会按授权范围变化挂起并要求重新确认一次；确认后与原 Cookie 一起恢复，不丢登录态。
### 2027-01-01 配置落盘开销与回退副本

- **应用侧（保险库）**：`Vault` 的保存改为「最新快照 → 单轮写入」。一次写循环只加密并落盘当前最新文档，写入期间到达的后续提交不再各触发一次整卷加密，只在其后按需再写一轮。设置项连点、滑块拖动、输入框连续编辑因此从 N 次写盘收敛到 1~2 次；每次提交仍在「包含自己变更的那次写盘完成后」才返回，失败也仍按整卷回滚。
- **插件侧（`plugin_state/<pluginId>/state.json`）**：写入改为「临时文件 → 轮转 `state.json.bak` → 原子替换」，不再先删主文件（旧实现的删除与搬入之间存在主文件不存在的窗口）。主文件缺失或解析失败时回退读取 `.bak`，不再把插件配置当成空状态。
- **插件侧读取缓存**：`FilePluginStorage` 在进程内缓存已解析的状态，按「文件修改时间+大小」与「进程内写入代次」双条件失效——同一根目录下的多个实例（插件页、后台调度、AI 工作台）仍能互相看到写入，同时避免一次同步里反复解析同一份最大 256 KiB 的状态。
## 回归测试

- `test/plugin_vault_flags_test.dart`：插件开关覆盖写入保险库、重开后恢复、默认调试插件保持关闭；保存失败回滚。
- `test/vault_upgrade_compat_test.dart`：手工构造旧版 v1 加密保险库（无 `pluginFlags`、`independentReminders`、`autoCheckUpdates`、`updateSource` 等后加字段，无 `lastSuccessfulSyncAt`），新版本用同一把密钥打开；断言旧课程与手工设置保留、新增字段取默认；在其上写入新插件标志并保存，再重新打开断言旧课程、设置、新标志均保留，且导出明文备份可被 `parseBackup` 读回。
- `test/source_isolated_plan_sync_test.dart`：覆盖多插件/同插件多来源交错的 `planCourses`/`planRequirements`/`profilesBySource` 隔离与空快照保护、旧库无来源手工条目保留、跨插件同名短 `sourceId` 命名空间、预览与提交计数一致、删除来源清理、保存失败回滚、`SyncDocumentCheckpoint` 恢复、明文备份/加密迁移/销毁重建清除旧映射及独立库重启往返。
- `test/vault_robustness_test.dart`、`test/app_test.dart` 等继续覆盖密文损坏/错误 schema/重启读取；任何涉及持久化字段、密钥存储、保险库格式或市场目录变更的提交都应补或运行兼容回归。
- `test/plugin_session_persistence_test.dart`、`test/io_session_network_transport_test.dart`：覆盖设备绑定加密落盘、损坏/错误密钥失败关闭、7 天 TTL、持久记录/Cookie 过期、session-only Cookie 不落盘、精确源过滤、恢复待验证、`verifyExisting` 复核、同范围版本更新/回滚保留、停用/卸载/撤回授权/登出（清除 `.sbk/.bak/.tmp`）/切保险库清理和跨插件隔离。
- `test/local_data_wipe_test.dart`、`test/app_state_destroy_vault_test.dart`：覆盖销毁本地数据的白名单清理、未知文件保留、根路径非目录拒绝、插件状态隔离暂存目录清理、符号链接不跟随目标，以及 `destroyVault` 后插件商店/状态/会话/后台任务/Agent 数据与设备密钥不可用。
- 真机调试包升级回归：2026-12-22 在旧调试 HAP 创建合成课程 UpgradeCompatTest，重新构建 162,312,243 字节新调试 HAP 后 `hdc install -r` 保留数据覆盖安装，启动后课程仍显示在同一周次/节次。证据见 `docs/acceptance/P11-data-upgrade-device.md` 与 `build/verification/gridnova_compat_*.jpeg`（本地忽略目录）。
- `test/generic_table_flow_test.dart`：覆盖课表派生 id 的周次口径（默认周次与显式 `1周` 得到同一 `mxs-` id，两张表扫描后课程/时段各去重为 1 条，`sources` 仍逐表计数）与表头落在第 4/5 行的扫描结果与 `parse_timetable_table` 一致。