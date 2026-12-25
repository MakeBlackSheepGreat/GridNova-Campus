# D-37 通用 PDF 文本提取底座（2026-12-26）

## 范围

- 新增：`lib/plugins/runtime/pdf_text.dart`（`PdfTextExtractor`、`PdfiumPdfTextExtractor`、`PdfTextResult`、上限常量）。
- 改动：`lib/plugins/runtime/host_broker.dart`（`extractPdfText`）、`declarative_flow.dart`、`declarative_flow_steps.dart`、`declarative_flow_parse_part.dart`（`pdf_text` 操作码与解析期校验、二进制响应上限常量对齐）。
- 测试：`test/pdf_text_runtime_test.dart`、`test/support/synthetic_pdf_builder.dart`（现场生成合成 PDF，不含真实教务资料）。
- 文档：`docs/PLUGIN_SDK.md`（`pdf_text` 章节）、`docs/plans/SWUST_V2_RUNTIME_GAPS.md`（D-37 行与第 30 切片记录）。
- 未触碰：`views`/UI 页面、插件仓 `cn.swust.campus-v2`、账号与保险库数据、`docs/probe/captures/`、`output/`。矩阵只改了 S-50 一行状态（见文末复核节），未改其它条目。

## 实现

- 插件用既有 `request.responseType: "base64"` 取得 PDF 字节（宿主从 `TransportResponse.bodyBytes` 编码），再以 `pdf_text` 交给宿主解析；插件流程内看不到解析库、文件路径或原生模块。
- `pdf_text` 仅 `schemaVersion: 2` 可用：`input` 为 base64 变量、`saveAs` 为结果变量，可选 `maxPages`（1..200，默认 40）与 `maxChars`（1..1000000，默认 200000，按页文本累计）。
- 解析走 PDFium：`PdfrxEntryFunctions.instance.init()` 后 `PdfDocument.openData` 逐页 `loadText()`，强制 `dispose`；`\r\n`/`\r` 统一为 `\n`，空页在 `text` 拼接时跳过。
- 输出 `{pageCount, extractedPages, pages:[{page, text, chars, truncated, error}], text, chars, truncated, truncatedPages, failedPages, textEmpty}`；页数或字符预算触顶置 `truncated`，`truncatedPages` 只统计被部分截断的页，`error`/`failedPages` 只标记抽取抛错的页（区别于「这页没有文字」）。
- 输入上限 `kPluginBinaryPayloadLimitBytes = 2 MiB`，同时用于 `request.responseType=base64` 分支（原 1 MiB）与 `pdf_text` 解码后字节校验；传输层 `IoSessionNetworkTransport.maxResponseBytes` 默认值未改，未放宽网络边界。
- 单轮 `pdf_text` 次数默认上限 2，由 `DeclarativeFlow.run(maxPdfTexts:)` 注入；超限 `FLOW_BUDGET_EXCEEDED`，与 `maxRequests` 相互独立。
- 轨迹只记录 `pageCount/pages/chars/truncated`；不记录 PDF 字节、页面文本、URL 或宿主错误文本。插件可见错误文案为中性描述（加密或损坏、引擎不可用、缺少文本层）。
- 未新增权限槽：解析不触网、不读宿主数据。宿主可通过 `HostBroker(pdfText:)` 替换实现，默认 `PdfiumPdfTextExtractor`。

## 已验证

- `flutter test --no-pub test/pdf_text_runtime_test.dart`：12/12 通过。其中「合成 PDF 由宿主 PDFium 提取真实分页文本」用 `buildSyntheticPdf` 现场生成两页 PDF（`Curriculum Plan 2026` / `Course C01 Advanced Mathematics 4.0` / `Course C02 Physics 3.5`），真实 PDFium 返回 `pageCount=2`、两页文本与 `chars` 计数，`failedPages=0`、`textEmpty=false`、`broker.trace` 不含任何页面文字。
- 同批覆盖：页数预算 `maxPages:1` 返回 `truncated:true` 且 `pageCount` 仍为 2；`maxChars:10` 时只返回首 10 字符且 `truncatedPages:1`；折行 base64 正常解析；非 base64、纯空白、PNG 字节分别 `PDF_INPUT_INVALID`；2 MiB+1 输入 `PDF_INPUT_TOO_LARGE`；缺变量 `FLOW_VARIABLE_MISSING`；非文本输入 `FLOW_INPUT_INVALID`；`%PDF-` 头合法但内容损坏 `PDF_PARSE_FAILED`；无文本层页面 `PDF_TEXT_EMPTY`；桩引擎下单页抛错返回成功但 `failedPages=1` 且该页 `error=true`，两页全抛错时 `PDF_PARSE_FAILED`；连续 3 次解析默认在第 3 次 `FLOW_BUDGET_EXCEEDED`，`maxPdfTexts:3` 时通过；v1 文档 `FLOW_UNKNOWN_OP`；`maxPages` 0/201、`maxChars` 0/1000001、未知字段解析期 `FLOW_INVALID`；把 `PdfrxEntryFunctions.instance` 换成初始化即失败的实现时映射为 `PDF_ENGINE_UNAVAILABLE`；S-50 语义用例用合成传输验证 `Accept` 头透传、`saveStatusAs`、404 → `FLOW_HTTP_STATUS`（消息含 404）、2 MiB+1 → `FLOW_RESPONSE_TOO_LARGE`。
- 既有关联回归：`flutter test --no-pub test/declarative_flow_v2_test.dart test/declarative_flow_v2_auth_ops_test.dart test/declarative_flow_v2_resilience_test.dart test/declarative_flow_v2_map_records_test.dart test/declarative_flow_v2_batch_test.dart test/plugin_storage_runtime_test.dart test/external_runtime_probe_test.dart test/declarative_date_controls_test.dart`：40/40 通过（基类 base64 上限调整未破坏验证码图片与响应类型用例）。
- `flutter analyze --no-pub`（指定本轮 7 个文件）：`No issues found!`。
- 环境说明：本机 `flutter test` 读取 `.dart_tool/native_assets.yaml` 的 `windows_x64` 条目加载 `pdfium.dll`（`chromium/7811`）；若 Flutter 工具临时目录残留旧编译产物，需换独立 `TEMP` 目录重跑，否则会报 `Cannot copy file … output.dill`。

## 未覆盖

- 培养方案附件的链接发现、计划页渲染与「解析结果缓存」仍在插件侧：宿主不缓存解析结果，插件用 `storage_write` 保存已提取文本或课程行（受插件存储 256 KiB 约束）。
- 未接真实教务 PDF：本轮只用合成 PDF，未使用 `docs/probe/captures/`、真实账号或真实培养方案附件；超大附件（> 2 MiB）当前按 `PDF_INPUT_TOO_LARGE` 失败，需要另行评估上限与内存预算后再放宽。
- 未做模拟器/真机验收，未验证鸿蒙端 PDFium 可用性（该端不可用时按 `PDF_ENGINE_UNAVAILABLE` 失败关闭，本轮无设备证据）。
- 未做加密 PDF 的真实样本验证（`PDF_PARSE_FAILED` 分支只由损坏文件覆盖）。

## 复核：与 v5.1.1 PDF 语义的代码级差异（2026-12-26）

核对基准：`SWUST_V511_PARITY_MATRIX.md` 的 S-50（下载语义）、C-46（字节 5..24 MB、`%PDF-` 头、页数 >150 拒绝）、C-47（空文本即「PDF 缺少文本层，暂不支持扫描版」并以 issue 拒绝）、C-48（无课程表即拒绝）；只读矩阵与文档源码行号，未打开 `docs/probe/captures/`，未取真实 PDF。

- **二进制 2 MiB 边界**：三条限制现在同一常量 `kPluginBinaryPayloadLimitBytes`（传输层默认 `maxResponseBytes`、`request.responseType=base64`、`pdf_text` 解码后长度）。边界行为：raw 恰好 2 MiB 通过，2 MiB+1 在 base64 长度预检即失败（`PDF_INPUT_TOO_LARGE`），不进入解码；折行 base64 先剥空白再判长，避免换行被误算体积。与 v5.1.1 的 5..24 MB 区间相比本批上限更窄，属产品取舍，未放宽传输层；传输层不做 `contentLength` 预检，超限在读取过程中才截断。
- **每页错误/截断语义**：原实现把单页 `loadText()` 抛错当成空页、并把「整份无文字」当成功返回，会让扫描版或解析异常静默变成 `text: ''`，插件据此写回空培养方案并在界面报成功。现改为：单页抛错 → 该页 `error: true` 且累计 `failedPages`；全部已返回页抛错或 0 页 → `PDF_PARSE_FAILED`；已返回页总字符为 0 → `PDF_TEXT_EMPTY`。`truncated`/`truncatedPages` 仍只表达页数与字符预算，不混入失败语义。
- **插件提示可用性**：稳定错误码可直接映射到用户提示——`PDF_TEXT_EMPTY`「扫描版无文本层，暂不支持」、`PDF_PARSE_FAILED`「附件损坏或被加密」、`PDF_INPUT_INVALID`「下载到的不是 PDF」、`PDF_INPUT_TOO_LARGE`「附件超过 2 MiB」、`PDF_ENGINE_UNAVAILABLE`「当前宿主不支持」、`FLOW_BUDGET_EXCEEDED`「本轮解析次数超限」。部分页失败时流程仍成功，插件可用 `failedPages`/`error` 决定是否提示「仅识别到部分页面」。
- **矩阵状态**：S-50 由「缺失」改为「部分」，理由为通用 `request` 已覆盖 `Accept`/Cookie/非 2xx/体积上限并交 `pdf_text` 解析（合成传输用例），但仍有 2 MiB vs 5..24 MB、无 `contentLength` 预检、传输层自动重定向、无 get/postForm/postJson 命名包装四项差异，且无设备证据。C-46/C-47/C-48 的课程表识别、专业/年级校验与文案仍属插件侧，未改状态。
- **计数口径**：`SWUST_V511_PARITY_PLAN.md` 与 `docs/plans/README.md` 里的「91/104/157」总量未随本行改动重算，需要主会话在集成时统一重排；本切片不动这两个文件。

## 补充：CI 失败的根因与修正（2026-12-26）

- 现象：CI run `51819936853` 中 `test/pdf_text_runtime_test.dart` 的 S-50 用例失败，报 `PluginFailure(PDF_ENGINE_UNAVAILABLE): 宿主 PDF 解析引擎不可用`（`pdf_text.dart` 的 `_ensureEngine`）；同文件另有损坏 PDF、解析次数预算与页数预算三条用例在其它分片以同一错误失败。本地 Windows 全量通过，差异在引擎加载路径。
- 根因：工作流 `release.yml` 已在 Linux 上把 `PDFIUM_PATH` 指向下载好的 `libpdfium.so`，但实现只调 `PdfrxEntryFunctions.instance.init()`；`pdfrx` 里读取 `PDFIUM_PATH` 的是 Dart 入口 `pdfrxInitialize()`，因此该环境变量被忽略，`flutter test` 进程又拿不到 `flutter_tester` 目录下的 `libpdfium.so`，于是可用引擎被误判为不可用。
- 修正：`PdfiumPdfTextExtractor._ensureEngine` 在 `Pdfrx.pdfiumModulePath` 为空时读取 `PDFIUM_PATH`（文件存在才采用）再初始化，形成「显式注入 → 环境变量 → 打包原生资产」的解析顺序。宿主不需要改工作流或插件；三者都不可用时仍按 `PDF_ENGINE_UNAVAILABLE` 失败关闭，不静默降级。
- 该修正只影响引擎定位，不改变解析结果、预算或错误码语义；本机以 `PDFIUM_PATH` 指向 `.dart_tool/lib/pdfium.dll` 重跑 `test/pdf_text_runtime_test.dart` 12/12 通过。CI 侧是否转绿需要下一次工作流实跑才能确认，本切片不声称已验证 CI 通过。

## 补充：培养方案附件链接发现（`extract_links`，2026-12-26）

- 切片范围：`extract_links` 新增可选 `unwrapQueryParam` 与 `pdfSignalsOnly`，把「预览页包裹 → 真实附件」和「PDF 信号/非 PDF 扩展名判定」放进通用层；匹配词、参数名由插件声明，宿主不内置校本字段或文案。
- 语义：内层地址先按 `baseUrl` 解析相对路径，再做 HTTPS/同源/userInfo 校验，不通过就丢弃候选；`pdfSignalsOnly` 只保留路径、查询参数值或链接文字含 `.pdf` 的链接，并排除 office、压缩包、图片、音视频与可执行扩展名。输出保持 `{label,url}`，仅解包时追加 `unwrapped` 与 `wrapperUrl`。
- 验证：`test/plan_link_discovery_flow_test.dart` 4/4（合成培养方案页 HTML：解包、office/外站/新闻/脚本排除、去重、未开参数时原行为、跨源与非 HTTPS 与 userInfo 目标丢弃、非法参数 `FLOW_INVALID`）；`test/declarative_flow_v2_batch_test.dart` 7/7，原 `extract_links` 精确输出断言未变。
- 未覆盖：插件 0.1.40 的 flow 尚未使用这两个参数（插件仓与 UI 不在本切片范围），C-45/C-50/C-52/C-54 的插件侧链接发现与候选顺序仍待插件实现，本次不改矩阵状态。

## 补充：C-45/C-50/C-52/C-54 插件接入与 `request.urlVar`（2026-12-26）

- 插件制品：新建 `third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.1.41`（由 0.1.40 目录复制；只改 `flows.json`、`manifest.json`、`README.md`，`views.json` 与既有 30 个流程逐字节沿用 0.1.40，0.1.40 未被修改）。新增流程 `loadPlanPdf`：GET 培养方案页 → `extract_links`（`includeTextAny: ["培养方案","培养计划"]`、`unwrapQueryParam: "file"`、`pdfSignalsOnly: true`、`max: 3`）→ 空候选断言 → `extract` 取首链接 → `request`（`urlVar: planPdfUrl`、`Accept: application/pdf`、`responseType: base64`、`saveStatusAs`）→ `pdf_text`（`maxPages: 150`、`maxChars: 400000`）→ `extract` 取 `text` → 非空断言 → emit 四个字段。
- 宿主补齐：`request` 新增 `urlVar`。此前 `url` 模板会把整条 URL 当参数值编码成 `https%3A%2F%2F…`，被宿主判为 `TRANSPORT_UNSAFE_URL`，导致「先发现链接再请求」无法实现；`urlVar` 只做 trim，仍受 `network.request` 权限、精确源、请求预算与 2 MiB 二进制上限约束，`url`/`urlVar` 互斥并在解析期校验。
- 稳定失败分支：`FLOW_ASSERTION_FAILED`（无候选链接，消息为 C-45 原文「教务页面未提供可识别的培养方案 PDF 链接」）、`FLOW_HTTP_STATUS`（附件非 2xx）、`PDF_TEXT_EMPTY`（扫描版）、`PDF_PARSE_FAILED`（损坏/加密）、`PDF_INPUT_TOO_LARGE`/`FLOW_RESPONSE_TOO_LARGE`（超 2 MiB）、`PDF_ENGINE_UNAVAILABLE`、`FLOW_BUDGET_EXCEEDED`。
- 验证：主仓 `flutter test --no-pub test/plan_pdf_flow_recipe_test.dart` 2/2（inline 夹具，不读取插件子仓；成功路径断言解包后的附件地址、`Accept` 头、两页文本、`pageCount`/`truncated`，失败用例断言五个错误码）；`flutter test --no-pub test/plan_link_discovery_flow_test.dart test/pdf_text_runtime_test.dart test/declarative_flow_v2_batch_test.dart` 23/23；插件仓 `dart run tools/verify_v2_0_1_41_plan_pdf.dart <0.1.41 目录>` 输出「声明 OK / 成功路径 OK / 五个失败分支 OK」。
- 未覆盖：0.1.41 的视图没有新增 PDF 流程入口（`jwPortal` 的 `loadPlan` 仍指向 `loadAcademicPlan`），页面按钮与「未识别到课程表」提示（C-48）属插件 UI 侧；C-54 的下载语义判定（`download` 属性、`downfile/attachment/附件` 等关键字）未实现，仍只按 PDF 信号筛选；2 MiB 上限窄于 v5.1.1 的 5..24 MB；未签名、未装模拟器、未使用真实教务数据，因此矩阵对应行状态本轮不变。
