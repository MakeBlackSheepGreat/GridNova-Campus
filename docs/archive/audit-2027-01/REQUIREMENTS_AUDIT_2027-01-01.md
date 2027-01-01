# 项目整理与未完成盘点（2027-01-01）

本页记录本轮的清理结果、未提交改动的真实状态、过期文档清单与未完成需求盘点。结论只写有证据的部分；推断处标注「待核实」。

## 1. 清理结果

| 对象 | 体积 | 判断依据 | 处置 |
| --- | --- | --- | --- |
| `output/`（培养方案抓取、`_scratch`、`pdf`、`test-tmp`、4 个 zip） | 1.0 GB，985 文件 | 未被 git 跟踪；`docs/` 中只作为「审计未涉及的目录」被点名 | 已删除 |
| `.tmp/`（probe98、baseline、dump、sso-validate-probe、各种扫描脚本与日志） | 2.2 MB，112 文件 | 全是历史会话的临时脚本与日志 | 已删除 |
| 根目录 0 字节垃圾文件 `e.initiatorType`、`e.name).slice(-20)})`、`e.name).slice(-25)})` | 0 | shell 引号失误产生的空文件 | 已删除 |
| `build/` | 5.93 GB | Flutter 生成物，`.gitignore` 已排除 | 已删除（下次构建重新生成） |

合计回收约 **6.9 GB**。`third_party/`（156 MB）与 `tools/slu`（71 MB）是已跟踪内容，保留。

顺带修掉一处环境噪音：`analysis_options.yaml` 原先只排除 `third_party/**`，导致 `build/` 下的生成脚本被纳入质量门，`flutter analyze` 报 **1347 issues**。删除 `build/` 并补充 `build/**` 排除后，全量静态分析恢复 **No issues found**。

## 2. 工作树里有一批未提交的重构（重要）

`main` 的工作树相对 HEAD 有 **82 个文件改动（+3106 / −5555）**、3 个文件删除、1070 个未跟踪项。其中与源码相关的是：

- 删除 `lib/plugins/runtime/declarative_page.dart` 的 3604 行，改为新增 `lib/plugins/runtime/render/v2_*.dart` 六个文件与 `lib/plugins/contracts/plugin_primitives.dart`
- 新增 6 个测试：`agent_provider_profiles_test`、`declarative_render_registry_test`、`declarative_render_table_test`、`plugin_entry_name_contract_test`、`timetable_ask_ai_entry_test`、`v2_interaction_state_test`
- 删除 `lib/sync/document_checkpoint.dart`、`lib/ui/interaction_page_widgets.dart`、`lib/ui/motion_page_widgets.dart`
- `README.md`、`docs/AGENT_RUNTIME.md`、`docs/plans/AI_CHAT_PLAN.md`、`docs/plans/AI_TIMETABLE_IMPROVEMENT.md` 同步改动

**这批改动尚未通过质量门**，因此本轮没有提交：

| 失败用例 | 现象 | 判断 |
| --- | --- | --- |
| `test/semester_scoped_writeback_test.dart`「写回负载缺省 semesterId」 | 期望 `2026-2027-1`，实得 `2026-2027-2` | 与日期耦合：今天 2027-01-01 已进入春季学期，测试硬编码了旧学期 |
| `test/source_sync_flow_test.dart` 三条 | `Found 0 widgets with text "教务系统同步"` | 工作树改了同步区文案或结构，测试未同步 |
| `test/plugin_store_ui_test.dart`「插件管理页展示第三方插件」 | 组件断言失配 | 同上，待定位 |
| `test/declarative_calendar_mark_labels_test.dart` | 节假日角标断言 | 与日历日期耦合，待核实 |

另：全量 `flutter test` 跑到 `+1714 -6` 后在 `external_runtime_probe_test.dart` 处长时间无进展（两次读取间隔约 5 分钟，日志尾部不变），疑有挂起；本轮改用定向运行取证，未继续追这条。

## 3. 过期文档清单

| 文档 | 过期点 | 建议动作 |
| --- | --- | --- |
| `docs/archive/campus-remediation-2026-12/campus-audit.md` | 状态是 2026-12-14 快照，记「25 项未做」；设备实测多项已具备（见第 4 节） | 保留原文，顶部加一行「状态已失效，现行状态见本页与对齐台账」 |
| `docs/plans/SWUST_V511_PARITY_PLAN.md` | 台账冻结在插件 `0.1.94`、宿主协议 `1.29.0`；实际插件已是 `0.4.1`，且 2026-12-31 有「0.2.3 重新以 0.1.111 为基线」的回滚记录 | 补一节「0.2.x 之后的版本链与台账重算」 |
| `docs/plans/SWUST_V511_PARITY_MATRIX.md` | 顶部写「设备仍停在 `.93`」 | 更新为设备 `activeVersion=0.4.1` |
| `docs/plans/README.md` | 基线 `da896fd`、779 项测试、2026-12-28 核对 | 更新基线与测试规模（当前 1714+ 用例） |
| 时间线 `tree-f9738e048e999e5c` 的 `sms-live` | 说明「需要在应用里输入本人手机号并接收验证码，没有验证码无法推进」 | 实际短信登录链路已验证可用（真码登录 `state=success`），应改写为真实待办 |
| 时间线 `tree-5894ea14fca9fd9a` 的 `verify-docs` | 说明「教务在线登录受运行时边界阻塞」 | 声明式抓取已可跑通真实登录与同步，阻塞理由过期 |

## 4. 设备实测（当前调试包，插件 0.4.1）

成绩页实测已具备（与归档审计的「未做」相反）：

- 平均学分绩点 / 必修绩点 / 加权平均分 / 学分进度（14.0 / 193.5，7%）与「查看」入口
- **成绩分析**：当前筛选分布（64 条，含「非数值成绩」分桶）、各学期绩点趋势
- **预计成绩与目标绩点试算**（即 F05 绩点模拟）
- 成绩明细 64 门：搜索、筛选（全部）、排序、眼睛图标（隐藏）
- 成绩 / 考试 双分页

综合页实测：顶部「入口访问说明」卡（离线/校园网/aTrust 区分）、校历与学业分组、教务数据分组，右上角有排序/固定入口。

结论：**归档审计里的 25 项「未做」不能直接当作现行待办**，需要按当前构建重新逐项核对。

## 5. 未完成需求盘点（三类来源）

### 5.1 时间线里仍是未完成状态的任务（9 项）

| 树 | 任务 | 现状说明 |
| --- | --- | --- |
| 新版教务适配插件 | `sms-live` | 描述过期，实际登录已通 |
| AI Agent 插件创作与事务动作闭环 | `verify-docs` | 阻塞理由过期 |
| 课表基础体验与统一助手改进 | `p0-unify`、`p1-undo`、`p2-copilot`、`p3-core`、`verify` | 2026-12-23 按用户要求暂停，共 5 项 |
| 声明式认证抓取运行时与西南科大插件迁移 | `swust-reimpl`、`verify-push` | 用户转向别的工作后暂停，共 2 项 |

### 5.2 插件与 v5.1.1 的对齐台账

`SWUST_V511_PARITY_PLAN.md` 最后一次重算：**352 条 = 107 已具备 / 245 部分 / 0 缺失**（G 14/46、E 13/27、C 12/43、L 10/14、H 22/14、I 27/5、A 9/36、S 0/60）。该数字停留在插件 `0.1.94`，此后又有 `0.2.x` 重基线到 `0.4.1`，**需要重算才可信**。

### 5.3 归档审计的 69 项（12-14 快照）

当时 21 通过 / 24 部分 / 25 未做。12 个阶段计划完成后，多数已落地；设备实测证明成绩与综合页的大部分「未做」实际已具备。剩余真正待核实的集中在：F02 Android 桌面小组件（设备验收）、F11 图片分享、F12 跨设备迁移、U06 智能周末、U07 当前时间线、U08 多视图、U20–U25 设置分组。

## 6. 建议的下一步顺序

1. 先把这批 82 文件的重构修绿（4 条文案/组件断言 + 2 条日期耦合），再提交，否则主干一直处于「代码与测试不一致」状态。
2. 顺手把日期耦合测试改成注入固定时钟，避免每到学期/节假日边界就红一片。
3. 重算对齐台账，得到可信的「插件还差多少」。
4. 按设备实测结果，把归档审计里已经具备的条目改判，剩下的再排期。
