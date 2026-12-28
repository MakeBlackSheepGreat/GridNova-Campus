# 声明式 flow v2：认证会话、密码预处理、验证码与变量提取

> 状态（2026-12-24 更新）：本文保留 2026-12-22 起声明式 flow v1→v2 的切片记录与协议说明。后续运行时 v2 切片（页面动作、表单/验证码、插件存储、`settings.entry`、`ai.tool`、`background.sync`、`data.read`、v2 组件、`sourceSync`、`dialog`/`sheet`/`calendar`/`managedSections`/`actionRow`/`formSheet`、`data.write` 与会话恢复等）追加在 [PLUGIN_SDK.md](PLUGIN_SDK.md) 与 `docs/acceptance/v2-*.md`；当前通用底座缺口与进度见 [SWUST_V2_RUNTIME_GAPS.md](plans/SWUST_V2_RUNTIME_GAPS.md)，授权/隔离残留优先级见 [ARCHITECTURE_REVIEW.md](plans/ARCHITECTURE_REVIEW.md)。文中「尚未实现」「仍未接线」段落仅代表对应切片时点，不代表当前状态。

## 已实现（schemaVersion: 2）

### request

- GET/POST，`url`、`headers`、`json`/`form` 支持 `{{变量}}` 模板；危险请求头拒绝。
- `responseType`: json/html/text/base64。base64 保存原始响应字节（≤1 MiB），供验证码图片等使用。
- `saveAs` 保存正文/JSON；`saveStatusAs`、`saveHeadersAs`、`saveUrlAs` 保存状态、清洗响应头与最终地址到私有变量。v2 JSON 不强制 `ok:true`。
- 宿主 `IoSessionNetworkTransport` 管理按插件隔离的内存 Cookie Jar；只向请求附加 Cookie，不暴露 Set-Cookie/请求 Cookie 到变量、插件或 trace。手动重定向有上限，跨源清理敏感头。
- 宿主会话默认值（对应矩阵 `S-48`）：请求超时 25s、连接空闲 30s、显式自动解压、`findProxy` 固定 `DIRECT`（`bypassSystemProxy` 可关以改用宿主注入的代理设置）、默认 `User-Agent` 为不含学校信息的桌面形态串 `kHostHttpDefaultUserAgent`。插件仍可用 `headers.User-Agent` 按请求覆盖（例如登录页用移动端 UA、业务页用桌面端 UA）。
- 响应摘要钩子 `onResponse` 只收到方法、最终地址、状态码、重定向次数、响应字节数与耗时，不含请求头、响应头、Cookie、正文或变量值；最终地址经 `redactTraceUri` 去掉 query 与 fragment，避免一次性 token 进日志，钩子抛异常不影响请求结果或 Cookie 状态。
- 自签证书例外（`HostTlsExceptionPolicy` / `HostTlsHandshakeGuard`）：默认 `HostTlsExceptionPolicy.strict`，此时主 `HttpClient` 的 `badCertificateCallback` 恒为 `null`，完全走平台校验。例外必须同时满足「会话键匹配」与「连接的 host/port 与精确 HTTPS 源逐字匹配」，且该源必须属于插件清单 `permissions[].origins` 的已批准集合，否则构造策略直接抛 `TLS_EXCEPTION_ORIGIN_NOT_APPROVED`；共用一份策略时用 `approvedOriginsBySession` 按会话给出各自的批准源，别的插件的批准源不能充当本插件的例外依据。宿主不硬编码任何域名，也不提供「忽略全部证书」开关；`updateTlsExceptionPolicy` 可在用户确认/撤销后就地替换策略，Cookie 罐保留，例外会话的专用客户端被关闭丢弃。放行动作可通过 `onTlsExceptionAccepted` 记录会话键与精确源用于审计。
- 例外客户端的隔离（`S-48` 后续修复）：`HttpClient` 连接池按 host:port 复用，若例外与其它会话共用一个客户端，A 会话放行的握手会被 B 会话直接复用。因此有例外源的会话走 `_clientFor(sessionKey)` 单建客户端，回调只结算本会话在途目标（`HostTlsHandshakeGuard.acceptForSession`）；没有例外的会话共用严格主客户端。`HostTlsHandshakeGuard.accept` 保留给共用客户端的调用方，按 host/port 汇总所有在途会话、任一未授权即整体拒绝。
- 边界与残留：v5.1.1 的 `AcademicSession` 只为校本域放行自签证书，这条规则留在插件/宿主同意层，宿主运行时只提供上面的通用白名单机制；宿主 UI 侧「按源弹出自签证书确认并持久化」尚未接线，因此当前默认行为等价严格校验。

### 宿主密码预处理 `crypto`

- `rsa_pkcs1_v1_5`: 用页面提供的 `modulus`/`exponent`（base64url/base64，公钥）按 PKCS#1 v1.5 加密 `input`，输出 `base64` 或 `hex`；仅公钥加密，无解密/私钥接口。
- `aes_128_cbc_pkcs7`: `key`/`iv` 须为 16 字节 UTF-8（兼容金智默认盐），PKCS#7 填充，输出 base64/hex；明文密码只存在解释器私有变量。
- 测试：RSA 输出定长 128 字节密文且不含明文；AES 用独立 cryptography 解密回测与明文一致。

### 变量提取与断言

- `extract`：`format` 为 `html`（CSS selector + 可选 attribute）、`json`（点路径/数组下标）、`regex`（pattern + group 0..9）；输入变量缺失或未匹配使用稳定错误码。
- `assert`：对变量支持 `equals/notEquals/contains/notContains/matches`，失败抛 `FLOW_ASSERTION_FAILED`，终止流程不产生半成品输出。
- `emit`：只把明确选择的变量写入 outputs；密码、验证码、Cookie、原始 HTML 默认不输出，broker trace 只记录步骤/类型/状态，不含值。

### 验证码挑战 `captcha`

- Flow 先用 `responseType: base64` 保存验证码图片变量，再执行 `captcha`；运行时解码 base64 成原始字节，调用宿主 `CaptchaHandler(FlowCaptchaChallenge imageBytes,hint)`。
- 无处理器抛 `FLOW_CAPTCHA_UNAVAILABLE`，用户取消抛 `FLOW_CAPTCHA_CANCELLED`，答案需 1..16 位字母数字，否则 `FLOW_CAPTCHA_INVALID`；答案只写私有变量，trace 只记录步骤。
- 正式应用内验证码弹窗/图片控件与已安装插件运行入口尚未接线，当前由宿主/测试注入回调。

## 第3切片时尚未实现（历史记录）

- 通用数据映射（课表/成绩/考试）与 AppState 写回/预览/回滚；
- 正式应用内运行已安装第三方声明式插件与验证码挑战 UI；
- 西南科技大学 CAS/教务流程的纯 JSON 重写、签名发布和真实账号验证。

## 证据

- `test/declarative_flow_v2_test.dart`：表单/头/URL 模板与 JSON 响应。
- `test/declarative_flow_v2_auth_ops_test.dart`：HTML/JSON/正则提取、断言失败、RSA/AES 预处理、验证码回调/取消/无处理器。
- `test/io_session_network_transport_test.dart`：真实回环 Cookie 隔离与重定向安全。
- `test/io_session_transport_defaults_test.dart`：默认超时/空闲/解压/直连开关、默认 UA 与请求级覆盖、脱敏响应摘要、TLS 例外策略的批准源约束与会话 + 精确源守卫（合成 `X509Certificate`，不入库任何私钥）。
- `test/external_runtime_probe_test.dart`：v1 全部兼容。

## 第3切片：数据映射与通用写回

### map_records

- 输入为变量（对象/数组），可选 items 为数组所在点路径；不写 items 时输入本身须为数组；最多 5000 行。
- fields 最多 32 项，每项声明 path（必填）、type（auto/string/int/double/bool）、可选 regex/group/default。缺字段、正则不匹配且无 default 时抛稳定提取错误。
- 结果保存为私有变量，可用 emit 明确输出；broker trace 只记录步骤与行数，不含单元格值。

### 中性标准 outputs 与宿主写回

宿主 DeclarativeImportMapper.fromOutputs 只识别与学校无关的标准化记录数组：
- semesters: id,name,startDate(ISO),totalWeeks
- courses: id?,semesterId,name,code?,teacher?,credit?,hours?,courseType?,campus?,remark?
- sessions: id?,courseId,semesterId,weekday(1..7),startSlot,endSlot(1..24),weeks(整数数组或 1-16,18 范围文本),location?,teacher?,topic?
- grades: id?,semesterId,courseName,courseCode?,credit?,score?,scoreText?,gradePoint?,courseType?,nature?,examType?,remark?
- exams: id?,semesterId,courseName,examDate?(ISO),startTime?,endTime?,location?,seatNo?,examType?,examBatch?,remark?

宿主规则：
- 缺省 id 由 sourceId+业务键经 stableId 生成；Provenance 写入 sourceId/fetchedAt；不保留任何学校字段名。
- AppState.applyDeclarativeImport(sourceId, outputs, dryRun=true)：默认仅深拷贝试算返回新增计数，不改状态；dryRun=false 时 Repository.merge(bundle, sourceId) 按来源替换旧时段/考试并写回保险库。
- 保存失败时恢复导入前的全部文档快照并抛 IMPORT_SAVE_FAILED；重复导入按来源替换，文档规模不增长。
- 测试：test/declarative_flow_v2_map_records_test.dart（2 条）与 test/declarative_import_test.dart（3 条，包含故障注入回滚）。

### 第3切片时仍未接线（历史记录）

- 声明式认证流程与宿主标准 outputs 的端到端“运行→预览→用户确认→写回”UI/服务编排；当前运行时、映射器和 AppState 方法均已具备，正式入口仍待实现。
- 正式验证码图片弹窗；西南科技大学 CAS/教务纯 JSON 流程与签名发布。

## 第4切片：set 常量模板、周次转换与西南科大纯 JSON 实验包

- 新增 flow v2 set：将 JSON 模板/常量写入私有变量，支持 {{var}} 插值（保持类型）。
- map_records 字段支持 path 或 value 二选一（value 可引用上下文变量，如 semesterId）；type 增加 weeks，可用整数数组或通用周次文本（如 1-16周(单)、1-3,5）生成去重升序周次。
- 插件仓库新增实验源码包 plugins/cn.swust.jwglxt-sync/0.1.0：纯 JSON flow v2，CAS 密码登录 + JWGLXT N2151 当前学期课表 + 标准课程/时段映射；权限仅 cas.swust.edu.cn/jwxt.swust.edu.cn。
- 合成 CAS/JWGLXT 传输验证通过：3 次请求、2 门课程、2 个时段，周次单双/范围正确，trace 不含合成密码或课程值。
- 该包仍是实验源码：未签名、未进入服务目录 catalog、未用真实账号验证；当前只覆盖密码流程（未含可选图形验证码分支）、仅课表（未含成绩/考试/学籍/培养方案）、未接入正式运行器/预览确认 UI。

## 第5切片：正式运行编排 DeclarativePluginRunner

- 新增 lib/plugins/runtime/declarative_runner.dart：
  - 构造需显式传入已安装 ExternalPlugin、AppState、NetworkTransport、PluginGrant、PromptHandler、可选 CaptchaHandler 与贡献槽位（默认 source.adapter）。
  - run() 组装 HostBroker（仅授予该插件 grant），执行 flow，收集 outputs，经 AppState.applyDeclarativeImport(dryRun:true) 返回 DeclarativeRunPreview；运行本身不修改保险库。
  - commit(preview, confirmed:true) 只接受本 runner 最近一次成功运行的预览，再调用 AppState.applyDeclarativeImport(dryRun:false) 事务式写回；confirmed=false 抛 WRITEBACK_CONFIRMATION_REQUIRED；旧预览被新运行替换后抛 WRITEBACK_PREVIEW_STALE。
  - discard() 可清除待确认预览；输出不包含验证码等私有变量，除非流明确 emit。
- 测试 test/declarative_plugin_runner_test.dart 通过：提示字段/验证码回调转发、run 仅预览、拒绝未确认、拒绝过期预览、确认后课程/时段/学期真实写回、预览变量不含 captcha。
- 应用内运行页面与表单/验证码弹窗尚未接线；服务层已可供 UI 调用。

## 第6切片：应用内运行页面与入口

- 新增 lib/ui/declarative_plugin_run_page.dart：
  - 从 PluginStoreService.loadActive 加载已启用插件；测试可注入 ExternalPlugin/Transport/Grant。
  - 运行前展示 manifest 权限/精确 origins 确认对话框；用户同意后通过 PluginGrant.fromManifestApproved 构造授权。
  - PromptHandler 用动态 AlertDialog 表单收集字段（secret 字段 obscureText）；CaptchaHandler 用图片 Image.memory + 输入框对话框。
  - run 完成后展示课程/时段/成绩/考试新增与更新计数预览，可放弃或确认写回；确认后展示真实写回结果。
  - 验证码/Prompt 对话框使用独立 StatefulWidget 管理控制器，随路由销毁释放。
- plugin_manager_page.dart：已启用且清单贡献 source.adapter 的第三方插件卡片显示「运行同步」，进入该运行页面。
- Widget 测试 test/declarative_plugin_run_page_test.dart：权限确认→Prompt 表单输入→只读预览（未提交）→确认写回，页面与调用状态验证通过。
- 说明：该 Widget 测试用内存状态替身验证界面编排；真实 AppState/Vault 写回与故障回滚由 declarative_plugin_runner_test.dart 和 declarative_import_test.dart 覆盖。

## 自签证书 TLS 例外一次性确认 UI（S-48，2026-12-28）

- 默认严格：`AppState.pluginSessionTransport` 默认 `HostTlsExceptionPolicy.strict`，普通网络请求不弹证书弹窗；清单声明 `network.request` 或持有安装/运行授权都不会自动放行自签证书。
- 触发条件：`ExternalPluginPage` 页面动作（含下拉刷新等用户动作）抛出 `SESSION_TRANSPORT_TLS` 时，宿主核对本次 flow 尝试中实际发出的 HTTPS 请求 origin 集合。仅当该集合恰好只有 1 个精确 origin、属于当前已批准的 `network.request` 源、且动作来源为用户操作时，才展示确认对话框。普通网络失败（`SESSION_TRANSPORT_NETWORK`/`TIMEOUT`/`HTTP`）、`PERMISSION_*`、多个候选 origin 或来源同步分组/自动后台动作只显示原错误，不弹窗、不授权。
- 确认与重试：对话框展示插件名、精确 HTTPS origin、错误类型（`SESSION_TRANSPORT_TLS` / 自签证书）以及自签证书可能导致该源会话 Cookie、登录凭据与浏览内容被窃取或篡改的说明（当前返回结果不含证书指纹，UI 不展示伪造指纹）。用户点击「仅信任此站点并重试」后调用 `AppState.authorizePluginTlsException` 持久化精确源授权并自动重试一次；同一次 flow 尝试最多重试一次，重试再次遇到 TLS 失败只显示错误、不再弹窗。点击「取消」或关闭对话框保持严格策略，不重试也不写记录。
- scope 复用：授权指纹绑定插件 id、发布者 keyId、安装来源、完整权限快照、用途 `tls-self-signed` 与精确 origin。同一 scope 已有记录时，后续 `SESSION_TRANSPORT_TLS` 直接自动重试一次，不再询问；权限/发布者/来源变化自动失效。
- 撤回入口：`PluginManagerPage` 的第三方插件卡片在存在有效 TLS 例外时列出「自签证书例外（仅限以下精确源）」，每个 origin 提供「撤回证书例外」，调用 `AppState.revokePluginTlsException`（回退 `PluginConsentStore.revokeTlsExceptionConsent` + `refreshPluginTransportPolicy`）立即删除记录并把策略重建为 strict。UI 不提供全局「信任所有自签证书」开关。
- 验证：`test/plugin_tls_exception_ui_test.dart` 覆盖默认取消、确认后单次重试且二次失败不再弹、同 scope 复用不再询问、网络错误与多候选 origin 不误弹、插件管理页撤回后恢复 strict。
