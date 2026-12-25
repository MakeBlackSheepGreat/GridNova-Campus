# D-39 旧版保险库只读兼容投影（2026-12-25）

## 范围

- 新增 `lib/data/legacy_vault_view.dart`：`VaultDocument` → 中性只读视图（培养方案、旧来源、脱敏认证状态）。
- `lib/plugins/runtime/plugin_data_snapshot.dart`：`data.read` 快照新增可选 `legacy` 键。
- 测试：`test/legacy_vault_view_test.dart`。
- 文档：`docs/DATA_COMPATIBILITY.md`、`docs/PLUGIN_SDK.md`、`docs/plans/SWUST_V2_RUNTIME_GAPS.md`、`docs/plans/README.md`。
- 未触碰：`output/`、`docs/probe/captures/`、插件仓库、UI 页面、授权策略、模拟器与真机。

## 背景

v5.1.1 把培养方案 PDF 解析结果写在保险库 `pdfPlan`，旧数据源配置写在 `sources`，旧统一认证状态写在 `campus`。拆分插件后这些字段只做原样保留，插件页面没有读取路径，升级用户会看到「尚未获取培养方案」，同时旧登录态无法延用。D-39 需要把旧数据接入新版，且不把校本规则写进宿主。

## 实现

- 方案课程归一化：优先 `allCourses`（`DegreeCoursePlan.toJson` 写出的全量列表），其次旧 `courses`，最后 `degreeCourses`；支持 `code/courseCode/kch`、`name/courseName/kcmc`、`credit/xf`、`semester/semesterNumber/xq`、`hours/totalHours/zxs`、`isDegree/degree/isDegreeCourse` 别名。
- 保真规则：保留旧版「第 N 学期」序号、学时与学位标记；不推断学年、修读状态、成绩或绩点；课程名为空的行计入 `unparsedCount`；完全重复（课程号 + 学期 + 去空白名称）合并并计入 `duplicateCount`；未知嵌套字段继续留在 `pdfPlan` 原始 JSON 中。
- 完成度参考：按课程号优先、去空白名称兜底匹配当前 `grades`，输出 `gradeMatchedCount` 与 `gradeMatchedCredit`。只读，不修改成绩或方案。
- 旧来源：`id/kind/label/baseUrl/enabled/status/lastSyncAt/hasError`，不带凭据。
- 旧认证：`hasSession/cookieCount/phoneMasked/lastAuthAt/smsAvailable/rememberedServiceCount/hasStudentNo/hasDisplayName`；Cookie 原文、原始手机号、学号、姓名不进入快照。
- 说明码：`legacy.session.not_restorable`（旧 Cookie 无服务端有效期，按 D-32 规则不能转成宿主持久会话）、`legacy.plan.not_adopted`（保险库尚无插件写入的 `planCourses`）。
- 宿主不自动把旧方案写入 `planCourses`：旧数据缺少可核对的修读状态与学年，自动写入会让 `hasPlan` 与已修学分显示为无依据的数值；插件后续同步写入带来源的记录后还会与旧条目并存重复。采用动作由插件按其来源规则发起，写回仍走 `data.write` 事务。

## 验证

- `flutter test test/legacy_vault_view_test.dart --no-pub --reporter compact`：5/5 通过。
- 覆盖点：v5.1.1 合成备份（`test/fixtures/v511_synthetic_backup.json`）投影出 11 门课程、总学分 37.0、专业「软件工程」、版本 2024、成绩匹配 6 门/22.0 学分、`adopted=true` 且无说明码；`allCourses` 优先与别名解析、重复 1 行、缺名 1 行、`adopted=false` 时出现 `legacy.plan.not_adopted`；密钥不外泄（序列化结果不含 Cookie 值、完整手机号、学号、姓名）；旧格式密文保存后重开，`pdfPlan`（含未知键 `parserVersion`、`rawPages`）、来源地址、Cookie 与 `smsAvailable` 逐字段保持，视图 JSON 与保存前完全一致；空库快照不含 `legacy` 键。

## 未覆盖

- 插件侧「采用旧培养方案」动作、旧来源到插件源开关的映射、旧 Cookie 重新登录引导均属插件仓库工作，本轮未实现；相应页面在插件接入前仍只显示宿主快照中的 `legacy` 数据可用性。
- 无模拟器、真机、真实账号或真实教务验收；全部证据来自合成夹具与临时目录。
- 旧库若存在本模型之外的顶层文档字段，`VaultDocument` 仍不会保留；本轮仅保证 `pdfPlan` 内部与已知旧字段的往返。
