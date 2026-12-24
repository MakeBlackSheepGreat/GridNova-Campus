# 数据升级兼容约束

这是 GridNova Campus 的长期发布门禁：新版本必须能读取并保存旧版本数据，不得以升级、插件化重构或迁移安全存储为由重建空库、静默丢弃课程/成绩/设置或让用户旧数据失去解密能力。

## 必须保持

- **密文与密钥身份**：沿用 `vault.sbk`、`vault.sbk.bak` 与既有设备密钥读取路径。旧密文必须用原设备密钥解开；导出备份保持可读。改变包装格式时先读旧格式并保留回退，不可直接换掉旧密钥。
- **鸿蒙密钥迁移特别注意**：现有 `DeviceKeyStore` 在鸿蒙上使用应用私有目录 `device_key.b64`。将来接入系统安全存储必须先在原机读取并验证旧设备密钥，再安全迁移/重新包裹为系统密钥库条目，失败时继续保留旧路径；不能直接切换后端把旧密钥当作不存在（否则旧保险库会显示“打不开”或要求重建）。BYOK 新密钥不可复用此旧回退作为生产安全存储。
- **文档结构增量演进**：新字段必须可选，缺失时使用与旧行为一致的默认值；未知/旧备份版本按支持范围迁移或在导入前明确拒绝，不能把旧文件覆盖为空。当前 `pluginFlags` 缺失默认空映射，默认插件启用状态来自内核默认值而非用户覆盖；`updateSource`/`autoCheckUpdates` 等旧缺失值有默认回退。
- **保存安全**：沿用先写临时文件、备份旧主文件、原子替换的路径；保存失败保留内存旧文档与原文件。恢复/导入失败不得覆盖现有数据。
- **插件与市场隔离数据**：升级不得删除本地插件开关、市场登记或插件私有数据；市场卸载默认保留数据，显式清除才删除。
- **插件持久会话**：`plugin_sessions.sbk` 是与 `vault.sbk` 同目录的独立设备绑定 AES-GCM 文件，复用既有 `KeyStore`/`VaultFormat` 加密壳，只保存宿主侧脱敏会话元数据和服务端明确带 `Expires`/`Max-Age` 的 Cookie；不进入明文备份、跨设备迁移包或插件可读写的 `plugin_state`。升级不得删除仍有效的会话文件或生成明文替代；解密、格式、权限/同意指纹、保险库绑定或会话/Cookie 过期校验失败时按空会话失败关闭，不影响保险库与插件业务数据。`session-only` Cookie 不持久化且不延长服务端有效期，宿主 TTL 上限为 7 天；恢复成功后仅进入待验证态，经服务端复核成功才显示已登录。停用、卸载、回滚、撤回运行授权、登出、导入/恢复/销毁/切换保险库或发布者/来源/权限变化必须清除对应会话记录与运行时 Cookie。

## 回归测试

- `test/plugin_vault_flags_test.dart`：插件开关覆盖写入保险库、重开后恢复、默认调试插件保持关闭；保存失败回滚。
- `test/vault_upgrade_compat_test.dart`：手工构造旧版 v1 加密保险库（无 `pluginFlags`、`independentReminders`、`autoCheckUpdates`、`updateSource` 等后加字段，无 `lastSuccessfulSyncAt`），新版本用同一把密钥打开；断言旧课程与手工设置保留、新增字段取默认；在其上写入新插件标志并保存，再重新打开断言旧课程、设置、新标志均保留，且导出明文备份可被 `parseBackup` 读回。
- `test/vault_robustness_test.dart`、`test/app_test.dart` 等继续覆盖密文损坏/错误 schema/重启读取；任何涉及持久化字段、密钥存储、保险库格式或市场目录变更的提交都应补或运行兼容回归。
- `test/plugin_session_persistence_test.dart`、`test/io_session_network_transport_test.dart`：覆盖设备绑定加密落盘、损坏/错误密钥失败关闭、7 天 TTL、session-only Cookie 不落盘、精确源/过期过滤、恢复待验证、`verifyExisting` 复核、停用/卸载/撤回授权/登出/切保险库清理和跨插件隔离。
- 真机调试包升级回归：2026-12-22 在旧调试 HAP 创建合成课程 UpgradeCompatTest，重新构建 162,312,243 字节新调试 HAP 后 `hdc install -r` 保留数据覆盖安装，启动后课程仍显示在同一周次/节次。证据见 `docs/acceptance/P11-data-upgrade-device.md` 与 `build/verification/gridnova_compat_*.jpeg`（本地忽略目录）。
