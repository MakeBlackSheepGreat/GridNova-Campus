# 声明式底座能力缺口清单（v5.1.1 对齐用）

> 整理日期：2026-12-24。来源：[SWUST_V511_PARITY_MATRIX.md](SWUST_V511_PARITY_MATRIX.md) 的「需要的通用底座能力」列，对照当前 v2 运行时（`lib/plugins/runtime/declarative_views_v2.dart`、`declarative_flow*.dart`、`docs/PLUGIN_RUNTIME_V2.md`）。
> 原则：下列能力全部按通用能力设计，参数与数据由插件提供；不得在宿主写学校名称、域名、认证或校历规则。

## 1. 已有可复用，不计缺口

- 视图：`panel` `metric` `progress` `badge` `segmented` `collapsible` `collection` `when`（`segment/equals`、`toggle/equals`、`var/varEquals`、`var/varNotEquals`）`button` `styledText` `row` `column` `divider` `spacer`；页面内 `routes`；`settings.entry`；页面动作动态 `prompt`。
- 流程：`request`（GET/POST、JSON/form、json/html/text/base64、状态/响应头/最终 URL）、`crypto`（RSA PKCS#1 v1.5、AES-128-CBC）、`extract`（html/json/regex）、`assert`、`captcha`（宿主回调）、`map_records`（path/regex/default/weeks 转换）、`set`、`emit`、`storage_read/write/remove`、`gpa_projection`（含可达文本输出）。
- 宿主：`IoSessionNetworkTransport`（按插件隔离的内存 Cookie Jar、跨源清敏感头、不暴露 Cookie）、权限清单与 `data.read` 快照、`applyDeclarativeImport`（dryRun 预览、Repository.merge 按来源替换、失败回滚）、插件市场（签名、验签、安装、更新、回滚、启停）。

## 2. P0 通用界面组件缺口

| 编号 | 能力 | 说明 | 服务阶段 |
| --- | --- | --- | --- |
| D-01 | 对话框组件 | 标题、可滚动内容、文本输入（标签、键盘类型、校验）、按钮；打开与关闭后回填结果。用于绩点试算弹窗、确认类交互 | A2 |
| D-02 | 底部 sheet 组件 | 标题、可滚动内容、关闭按钮；用于考试详情、同步变更等 | A3/A8 |
| D-03 | 图表组件 | 分布条形图（含「非数值」计数）与学期趋势图，纯数据驱动、无第三方依赖 | A2 |
| D-04 | 月历组件 | 月份标题、周首、日格、日期标记（上课/放假）、上一月/下一月、日期点击回调 | A5 |
| D-05 | 行卡片与标签组件 | 成绩行（分数/绩点/学分/性质标签）、课程瓦片、考试卡、链接卡、班车卡、电话/设施卡；样式 token（配色/圆角/字号/间距）由插件传入，复用 v5.1.1 取值（0.1.22/0.1.23：`actionRow`、`sheet` row、`chips`、`divider` 缩进、`panel` 无内边距/`gap`、`row.flex` 已落地） | A2–A7 |
| D-06 | 分组标题与计数 | `SectionLabel` 等价物：标题 + 数量 + 可选徽标；`managedSections` 内置带图标标题，`_SectionLabel` 等价样式已具备 | A3/A5/A6 |
| D-07 | 拖拽管理列表 | 拖动排序、固定/取消固定、显示/隐藏、恢复默认、保存与失败提示（`manage` + `managedSections` + 插件 `storage.plugin` 已落地 0.1.22） | A6 |
| D-08 | 选择器组件 | 范围/学期下拉、类型菜单、排序菜单、分段内二级筛选 | A2/A3/A4 |
| D-09 | 日期与时段选择 | 复习任务日期、时段（开始/结束）、冲突提示 | A3 |
| D-10 | 外链打开动作 | 系统浏览器打开、失败返回状态（不弹原生错误） | A6/A7 |
| D-11 | 带参路由与详情页 | 在现有 routes 上支持参数（课程/班级/考试 id）与返回 | A4/A7 |

## 3. P1 通用计算与格式化动作

| 编号 | 能力 | 说明 | 服务阶段 |
| --- | --- | --- | --- |
| D-20 | 成绩统计动作 | 平均学分绩点、加权平均分、必修绩点；原始绩点优先、零学分/文字成绩排除、学分加权；与 v5.1.1 `grade_analytics.dart` 对拍 | A2 |
| D-21 | 成绩分析动作 | 五档分布（0–59/60–69/70–79/80–89/90–100）、非数值计数、学期趋势 | A2 |
| D-22 | 试算弹窗接线 | 在现有 `gpa_projection` 上补弹窗、默认值 3.50/3/85、字段校验、结果与错误文案 | A2 |
| D-23 | 学分模型动作 | 已修/在修/未修判定、计划外课程、通识选修要求、进度、按性质/修读情况/建议学期分组与二级筛选（0.1.24：`groupedCollection` + 快照 `natureGroup/studyStatus/semesterGroup/statusTag/courseTypeTone/creditText/planMetaLine` 已落地） | A4 |
| D-24 | 考试状态动作 | 进行中/即将开始/时间待确认/已结束分组、倒计时、周次换算、最近考试选取 | A3 |
| D-25 | 搜索/筛选/排序动作 | 类型包含匹配（必修/限选/任选/体育）、3 种排序（学分/分数/绩点，稳定）、名称/内容搜索 | A2/A3/A7 |
| D-26 | 日期与周次工具 | 学期起始日、周次、自然日差、ISO 日期解析与格式化 | A3/A5 |

## 4. P2 通用数据、会话与同步能力

| 编号 | 能力 | 说明 | 服务阶段 |
| --- | --- | --- | --- |
| D-30 | 插件数据集持久化 | 学期/课程/时段/成绩/考试/培养方案/校历/身份等多数据集命名空间存储，跨重启 | A8 |
| D-31 | 会话与凭据安全存储 | Cookie/会话跨重启保存，存宿主安全存储，不暴露给插件、trace、日志 | A8 |
| D-32 | 持久 Cookie 会话 | 跨重启恢复服务端明确 `Expires/Max-Age` 的 Cookie；待验证态复核、登出/撤销与过期清理 | A8 |
| D-33 | 验证码图片弹窗 | 宿主验证码 UI（现有 `captcha` 回调）；接入正式已安装插件运行器 | A8 |
| D-34 | 短信验证码状态 | 发送/倒计时/重发/错误文案，手机号校验 | A8 |
| D-35 | 同步任务与 background.sync | 宿主侧完成（2026-12-25 full suite 主验收 839/839 通过）：后台调度、宿主任务状态/步骤进度、全量/轻量档位路由、失败指数退避（封顶 60 分钟）、卸载即清理（商店 revision 订阅 + `pruneToInstalled` 兜底）；仍缺真实插件 `background.sync` 声明与设备验收——`0.1.37` 清单只有 `ui.navTab`×2 与 `settings.entry`，未声明后台贡献 | A8 |
| D-36 | 数据集写回动作 | 把流程输出写回应用数据（成绩/考试/培养方案/学籍/课表），支持 `planCourses/planRequirements/profile`、按来源替换、空快照保留旧值与失败回滚 | A8 |
| D-37 | 培养方案 PDF 下载与解析 | 通用宿主能力；链接发现放插件 flow；解析结果缓存与失败原因。宿主侧 2026-12-26 已落地通用 `pdf_text`：PDFium 文本提取、2 MiB 输入上限、页数/字符预算、`error`/`failedPages` 单页失败标记、`textEmpty` 与 `PDF_TEXT_EMPTY`（扫描版不再返回空成功）、`PDF_INPUT_*`/`PDF_PARSE_FAILED`/`PDF_ENGINE_UNAVAILABLE`/`FLOW_BUDGET_EXCEEDED` 稳定失败码，回归见 `test/pdf_text_runtime_test.dart` 12 条（真实 PDFium 解析本机合成 PDF + 桩引擎覆盖单页失败聚合）；解析结果缓存仍由插件用 `storage_write` 保存，培养方案页与附件链接发现属插件侧，D-37 未结项 | A4 |
| D-38 | 表格/HTML 解析覆盖 | 基于现有 `extract` + `map_records` 验证 5 类教务表格（jwglxt/aexp/matrix/generic）；不足处补通用解析动作。**部分完成（2026-12-26）**：新增 `parse_table_grid`（rowspan/colspan 网格、合并表头、单元格换行保留）与 `parse_table_index`（逐表枚举 `header/headerText/rowCount`，下标与网格同序）；表头分类与列语义仍由插件声明 | A8 |
| D-39 | 旧数据迁移映射 | 进行中：旧字段 round-trip 保持，`data.read` 新增只读归一化投影（培养方案课程/旧来源/脱敏认证状态、成绩匹配计数）；插件侧按自身来源规则采用旧方案的动作仍待插件实现 | A8 |

## 5. P3 发布与验收支撑

| 编号 | 能力 | 说明 | 服务阶段 |
| --- | --- | --- | --- |
| D-40 | 插件入官方 catalog | `cn.swust.campus-v2` 签名发布、摘要、权限/隐私声明、兼容 range | A9 |
| D-41 | 双形态设备验收 | Android 模拟器（当前在线）+ 鸿蒙三折叠（`hdc` 当前无设备，需重启 HDE 模拟器） | A9 |
| D-42 | 质量门 | `flutter analyze --no-pub`、`flutter test --no-pub`、插件仓库 `tools/validate_repo.py`、CI Release 工作流 | 全程 |

## 6. A1 实施顺序建议

1. 界面基础：D-01、D-02、D-04、D-05、D-08、D-09、D-10、D-11（先覆盖 A2 成绩页与 A3 考试页所需）。
2. 计算动作：D-20、D-21、D-22、D-24、D-25、D-26（以 [SWUST_V511_TEST_VECTORS.md](SWUST_V511_TEST_VECTORS.md) 为对拍）。
3. 数据与同步：D-30、D-31、D-32、D-33、D-34、D-35、D-36。
4. 进阶 UI：D-03、D-07、D-06、D-23；解析能力 D-37、D-38；迁移 D-39。

## 7. 备注

- 视觉 token（暖色纸张底、卡片圆角/阴影、分段 160ms 动画、标签配色等）直接按 v5.1.1 取值，通过插件样式参数与通用组件默认值对齐，不写进宿主分支。
- 现有 `gpa_projection` 的 `reachable` 文本输出已于 0.1.11 实测，见 `docs/acceptance/v2-draft-plugin-2026-12-23.md`。
- 本清单会随 A0 矩阵复核与 A1 实现更新；新增能力必须先证明通用性。

## 8. 实现进度（2026-12-24，A1 第 1–4 切片）

| 编号 | 状态 | 证据 |
| --- | --- | --- |
| D-03 图表组件 | 部分完成：`bars` 分布条形节点已实现；学期趋势先用 `collection` 渲染 | `test/declarative_bars_test.dart` 2 条 |
| D-01 对话框组件 | 完成：`dialog` 节点（字段、确认/取消、种子变量运行动作、弹窗内刷新结果） | `test/declarative_components_test.dart` |
| D-02 底部 sheet 组件 | 完成：`sheet` 节点 | 同上 |
| D-04 月历组件 | 基础完成：`calendar` 节点（上下月、选中日、标记点）；日期点击动作与图例在 A5 细化 | 同上 |
| D-10 外链打开动作 | 完成：`link`/`actionRow` 支持 `target: builtIn/external`（缺省 external），`builtIn` 走内置浏览器并保留失败提示 | 同上；2026-12-24 增补 |
| D-20 成绩统计动作 | 完成：flow v2 `grade_stats`，数值与 v5.1.1 实测（3.37 / 80.3 / 3.29 / 36.0 / 32.0）一致 | `test/grade_metrics_test.dart` |
| D-21 成绩分析动作 | 完成：flow v2 `grade_analysis`（五档 + 非数值 + 学期趋势列表） | `test/grade_metrics_test.dart` |
| D-23 学分模型动作 | 完成：flow v2 `credit_summary`（37.0/54.0、必修 30.5、选修 6.5/10.5、在修 7.0、还差 17.0、68.5% 与 v5.1.1 实测一致） | `test/credit_exam_metrics_test.dart` |
| D-24 考试状态/倒计时动作 | 完成：flow v2 `exam_overview`（四相位分组、最近一场、倒计时「还有 12 小时」、N 天后、第 N 周、明细行；排序与 v5.1.1 一致） | `test/credit_exam_metrics_test.dart` |
| D-22 试算弹窗接线 | 完成：`dialog` + 种子变量 + `gpaTrial` 无 prompt 流程；设备实测 3.50/3/85 → 3.01 + 不可达文案 | [v2-0.1.12-grades.md](../acceptance/v2-0.1.12-grades.md) |
| D-25 搜索/筛选/排序动作 | 完成：v2 `collection` 搜索/筛选 chips/排序菜单 + `filter_list`（equals/contains）动作；校务 0.1.14 已用 `filter_list` 实现只看不及格 | `test/declarative_collection_test.dart`、`test/filter_list_op_test.dart` |
| D-09 日期与时段选择 | 完成：v2 `dialog` 字段 `keyboard: date/time`、动态 `default/min/max/help`、系统日期选择器（范围约束）与 24 小时时间选择器；flow v2 `date_math` 支持日期偏移、今日下限钳制、ISO 日期/时间输出；校务 0.1.25 已用于安排复习 | `test/declarative_date_controls_test.dart`、[v2-0.1.25-exam-date-time.md](../acceptance/v2-0.1.25-exam-date-time.md) |
| D-08 选择器组件 | 主要完成：通用 `select`（动态 bind 选项、value/label 字段、当前值与 seed 动作）已落地；`exam_overview` 增加学期范围过滤与学期选项输出，校务 0.1.26 已用于考试范围；已有 `collection` filters/sorts 覆盖其它菜单基础 | `test/declarative_date_controls_test.dart`、[v2-0.1.26-exam-semester.md](../acceptance/v2-0.1.26-exam-semester.md) |

另：视图 `ValueRef` 文本已支持 `{{变量名}}` 模板插值（2026-12-24，第 2 切片），供组合文案使用。
第 4 切片：页面 `onLoad` 动作、`when` 的 `var/varEquals` 条件、`grade_stats` 的 `simGpa/simCredits` 输出；插件 0.1.12 已接入并在模拟器验收（成绩总览、分布/趋势、试算弹窗）。
第 5 切片（A2/A3）：v2 新增 `toggle` 节点与 `when toggle` 条件；插件 0.1.13 隐藏成绩开关、考试分段接 `exam_overview`（最近一场卡 + 三组列表）、试算弹窗结果区门控；模拟器验收见 [v2-0.1.13.md](../acceptance/v2-0.1.13.md)。
第 6 切片（A2）：v2 新增 `filter_list` 动作与快照 `scoreDisplay`；插件 0.1.14 只看不及格开关与 v5.1.1 风格成绩行卡片；验收见 [v2-0.1.14.md](../acceptance/v2-0.1.14.md)。
第 7 切片（A2）：`styledText.color` 支持变量绑定；快照新增 `scoreTone`、`metaLine`；插件 0.1.15 分数区间着色与绩点空值收敛；验收见 [v2-0.1.15.md](../acceptance/v2-0.1.15.md)。
第 8 切片（A3）：新增 `data.write` 能力、`HostCalendarBridge`、`calendar_add_event` / `calendar_remove_event` 动作、`filter_list.equalsVar`、按钮 `seed`、`exam_overview.nextStartsAt`、calendarEvent 快照字段与动作后自动刷新；插件 0.1.16 实现复习任务展示/安排/删除；验收见 [v2-0.1.16.md](../acceptance/v2-0.1.16.md)（D-36 部分落地：日历写入；D-09 仍待日期/时间选择器）。
第 9 切片（A4 首切片）：`dialog.closeOnConfirm`、`match_requirements` 动作、`credit_summary.mandatoryTotal`、快照 `planRequirements`；插件 0.1.17 重建学分页总览/通识选修/培养方案要求；验收见 [v2-0.1.17.md](../acceptance/v2-0.1.17.md)（D-23 已具备分组基础，维度切换与分组界面仍待 A4 后续）。
第 10 切片（A5 校历）：`semester_overview` / `holiday_overview` 动作、快照 `activeSemesterId`、`calendar` 节点今日高亮、`when var` 行内取值；插件 0.1.18/0.1.19 重做校历页（学期列表、查看跳月、月历、放假安排、我的日程）；验收见 [v2-0.1.19.md](../acceptance/v2-0.1.19.md)。
第 11 切片（A6 综合页）：v2 根列自动滚动（SingleChildScrollView）；插件 0.1.20 综合页对齐（外链、班车、电话、服务、特色培养）与班车时刻页；验收见 [v2-0.1.20.md](../acceptance/v2-0.1.20.md)。
第 12 切片（A7 创新班）：`collection` 新增 `header` 统计区、`groupField` 分组（组内保持原序、组间按数量降序同数按组名升序）、`groupCountTemplate`、`searchFields` 多字段搜索与 `{{count}}/{{groups}}/{{query}}` 模板；`tap` 行点击节点（`seed` 携带行字段到带参 route）；`paragraphs` 段落节点（小标题竖条）；`icon`/`padding`/`styledText.maxLines`/`panel.paddingLeft|radius`/`tone: card|muted`；`PageDefinition.titleRef` 支持 `{{变量}}` 动态标题与 `titleSize`，AppBar 背景随页面底色；`link` 新增 `variant: card|button`、`subtitle`、`icon`、`reportFailure`（静默失败）。插件 0.1.21 迁移 25 班完整数据并重做创新班列表/详情；验收见 [v2-0.1.21-innovation.md](../acceptance/v2-0.1.21-innovation.md)。
第 13 切片（A6 管理）：v2 新增 `manage`（管理按钮 + 可重排/固定/显隐/恢复默认的对话框，保存时以 `orderField`/`pinnedField`/`hiddenField` 作为种子传给插件 flow）与 `managedSections`（按顺序/固定优先/隐藏渲染声明式区块）；`storage_read.default` 支持 JSON 值；新增 `small`/`bannerTitle` 文本样式与一批通用图标名。插件 0.1.22 的 `refreshHub`/`saveHub` 通过 `storage.plugin` 保存 `hub_order`/`hub_pinned`/`hub_hidden`，综合页区块改为动态渲染；验收见 [v2-0.1.22-hub-manage.md](../acceptance/v2-0.1.22-hub-manage.md)。
第 14 切片（A6 行级交互）：新增 `actionRow`（图标/标题/副标题/内联徽标/trailingText/trailingIcon/url 或 action；`tel:` 拨号失败/异常提示与 v5.1.1 对齐，http(s) 走外部浏览器并提示「打不开浏览器，链接：…」）；`sheet` 新增 `variant: row`（行样式触发器、`subtitle`、`icon`/`trailingIcon`、`maxLines`）与透明底顶圆角 22 + 拖拽条 36×4 的通用底部 sheet 外观；新增 `chips`（时刻/标签 chips）；`divider` 支持 `indent`/`endIndent`/`thickness`；`panel` 支持 `padding: 0` + `gap`；`row` 支持 `flex` 权重。插件 0.1.23 重做综合页行级入口/班车 sheet/电话拨号/设施卡片；验收见 [v2-0.1.23-hub-rows.md](../acceptance/v2-0.1.23-hub-rows.md)。
第 15 切片（A4 学分页）：新增 `groupedCollection`（`dimensions` 分段维度、动态二级 chips `组名 · 数量`、切换维度清空筛选、分组头折叠/展开、分组门数与 sumField 学分合计、空态）与 `tag`（紧凑 8.5px 标签，支持 tone 绑定字段）与 `wrap`（行内标签/元信息流式布局）；`row` 支持 `flex`；`styledText` 新增 `tileTitle`/`micro` 样式；快照 `planCourses` 新增 `natureGroup`/`studyStatus`/`semesterGroup`/`statusTag`/`courseTypeTone`/`creditText`/`planMetaLine`；根列滚动底部改为 `bottomNavPadding(context)` 以避开悬浮底栏。插件 0.1.24 学分页标题改为「学分修读进度」、移除旧返回按钮、替换为三维度分组列表；验收见 [v2-0.1.24-credit-groups.md](../acceptance/v2-0.1.24-credit-groups.md)。
第 16 切片（A1 D-09 + A3）：v2 `dialog` 字段支持 `date/time`、ValueRef 默认值、日期 `min/max` 与 `help`，宿主调用系统日期/24 小时时间选择器并校验；新增 flow v2 `date_math`（偏移、今日下限、ISO 日期/时间）与 `exam_overview.nextDate`；插件 0.1.25 安排复习默认考试日前 3 天并钳制到今日、最大考试日，开始/结束时间使用选择器；模拟器实测范围禁用、选择、保存新增与删除清理；验收见 [v2-0.1.25-exam-date-time.md](../acceptance/v2-0.1.25-exam-date-time.md)。
第 17 切片（A1 D-08 + A3）：v2 新增通用 `select` 节点（动态选项/当前值/字段种子动作）；`exam_overview` 增加可选 scope 过滤、`semesterOptions` 与规范化 scope 输出，只列真有考试的学期并按开始日期倒序；插件 0.1.26 考试页接入「考试范围」下拉与 `setExamSemester` 动作；模拟器实测全部→2026-2027-1→2025-2026-2 切换并仅显示所选学期考试；验收见 [v2-0.1.26-exam-semester.md](../acceptance/v2-0.1.26-exam-semester.md)。
第 18 切片（A1/A3）：新增 `calendar_update_event`/`HostCalendarBridge.updateEvent` 与错误变量，更新时保留未提交字段；`assert` 支持空值、变量比较与自定义错误；弹窗返回结果、成功 Snackbar、集合行种子、`altWhen` 替代标签、`count_list`；集合 `hideWhenEmpty`；页面 `onTick` 按可见性启停并在重新可见时执行 `onLoad`；插件 0.1.29 完成考试复习校验/改期/空态/失效任务/范围持久化闭环；验收见 [v2-0.1.29-exam-review.md](../acceptance/v2-0.1.29-exam-review.md)。
第 19 切片（A8 前置）：插件 0.1.30 恢复 CAS 密码登录到 JWGLXT 课表预览的声明式请求链，直接访问 CAS、显式桌面 UA，并区分密码错误与未跳回教务；新增可复现合成验证工具 `tool/verify_v2_scrape.dart`；当前网络无法到达 JWGLXT，真实账号验收留待校园网/aTrust，见 [v2-0.1.30-jwglxt-scrape.md](../acceptance/v2-0.1.30-jwglxt-scrape.md)。
第 20 切片（A8 新版教务只读接口）：浏览器盘点 jw-base 的 6 组 19 个菜单服务与框架路由；`parse_table` 新增 `tableIndex`，可解析同一选择器下的多张 HTML 表；插件 0.1.31 增加教学评价计数/列表、学生选课开放状态、学业情况/培养方案三表、直接登录实验流程和官方入口；验收见 [jw-base-0.1.31-services.md](../acceptance/jw-base-0.1.31-services.md)。

第 21 切片（A8 插件 0.1.32）：主仓并行补齐声明式 `link`/`actionRow` 的显式 `target`（`builtIn`/`external`，缺省 `external`）与内置浏览器打开路径（协议见 `docs/PLUGIN_SDK.md`）；插件 0.1.32 清理旧空壳页/重复设置入口，全部 http(s) 跳转收口综合页分组并使用 `target: builtIn`，保留新版教务原生只读查询；短信登录改为单流程（仅手机号/动态码，服务列表接口证明已认证，凭据不落存储/输出/trace），登录后仅轻量/全量两种真实只读同步预览；合成回归与 `tool/plugin_sdk.dart validate` 通过，发布者签名后 `tool/plugin_sdk.dart verify` 通过（keyId=ed25519:c152c23e418c28d8，digest=5e0efbb2d18d7c82302ba46126cf285d01a4c3ba7b2bf278f488a0cf981bbd5a），离线 zip 已补齐四项；模拟器 `emulator-5554`（AVD `gridnova_api36`，debug 包 `cn.gridnova.campus.debug`）覆盖安装并经商店导入 0.1.32，冷启设置仅见「登录与同步」，综合页教学评价由系统 WebView `133.0.6943.137` 在前台 `MainActivity` 内显示官网统一认证及后退/前进/刷新，短信登录到达手机号单输入框（未填手机号、未发码，真实认证未验证）；关闭及更新刷新修复仅按 `test/browser_link_policy_test.dart`、`test/plugin_store_ui_test.dart` 既有测试证据记录，未单独模拟器复测；验收见 [v2-0.1.32.md](../acceptance/v2-0.1.32.md)。D-32 跨重启 Cookie 会话、D-35 同步任务/进度、D-36 多数据集写回、D-37 培养方案 PDF 仍缺：同步只做页面预览且全量未含历史学期课表枚举/学籍/培养方案 PDF；官方图形验证码/交互验证仅引导综合页内置浏览器手动完成，不做会话提取。

第 22 切片（A8 插件 0.1.33）：主仓通用层并行补齐数据源页复刻所需能力——`switchRow`、`formSheet`（多动作、seedFields、`countdownSeconds/countdownLabel` 60 秒倒计时、info/error、closeOnSuccess）、`button.icon/loadingField/disabledField/height`、`panel.toneField/gradient/borderToneField`、`icon.boxed`、`progress.height`、`badge.toneField`、`iconField`；flow v2 `map_value`（插件表查表）、`session_activate`/`session_logout`（仅进程内脱敏会话，不落盘）、`map_records` 行模板/`map`/`offset`；页面 `writeback:true` 强制 `data.write` 授权校验、dryRun→确认框→事务写回/取消不写/失败回滚，注入 `syncResultStatus/syncBusy/hasSyncResult/syncResultSummary/syncResultChanges/syncResultNeedsLogin/syncResultOffline` 与 `authState/authPhoneMasked/authLastAtText/authLastAtIso/needsReauth/authenticated/activeSemester*/recommendedFull/hasSuccessfulSync/lastSuccessfulSyncText/lastSuccessfulSyncAt`，并按 `recommendedFull` 自动执行登录 flow emit 的 `afterLoginFullAction/afterLoginWeeklyAction`。D-36 部分完成：页面 action 写回已覆盖 `semesters/courses/sessions/grades/exams`，`planCourses/planRequirements/profile` 仍未映射；D-32 跨重启 Cookie、D-35 后台同步/进度、D-37 培养方案 PDF 仍缺。实验教务 AEXP 仍需有界分页/循环 flow op 与 `parse_table` 对 `tablelist` 归一验证；老教务 matrix 仍需通用链接发现/多表分类/有界抓取循环，当前插件将两者如实标为「暂未接入」。插件 0.1.33 已签名验签（digest `ce76ba3c76b2566ea7d289ad9bcebf207b730c88326aa5cfb757f70d6705aa2d`）且四项 zip 商店导入成功；`emulator-5554` / AVD `gridnova_api36` 同一运行进程设置刷新为 0.1.33，数据源页三卡与手机号登录底部表单（手机号/短信动态码/获取动态码/登录）实测可见；未填手机号、未发码、未使用真实账号，**真实认证与真实教务同步均未验证**；验收见 [v2-0.1.33.md](../acceptance/v2-0.1.33.md)。

第 23 切片（A8 插件 0.1.34）：主仓提交 `666f21a` 落地 `map_records` 两阶段顺序无关解析、`itemsMissingAsEmpty/skipNonMapItems`、`default_var`、`parse_json`、`filter_list` 扩展、`parse_tables`、`http_pages`、`append_list`、`extract_links`、`fetch_urls`、`effectiveSourceId` 与页面 `sourceSync` 编排（启用源串行、逐源写回、单源失败继续、递归/重复保护、16 请求预算、trace 不记 URL/body）；提交 `241518d` 落地跨页面/跨重启的插件授权记忆与撤销，`writeback:true` 与全局动作编排继续受 `data.write`/同意门禁保护。插件 0.1.34 在真实 SDK 规范制品上验证 canonical 0.1.33 `fullSync` 修复，新增 AEXP/matrix 有界同步与三源开关/来源隔离；静态回归、9 组合成运行时回归与 `tool/plugin_sdk.dart verify` 通过，签名 digest `d343ea7e54a99b78b1a0ea0314b1a2bf0cf845e41b8a2f742418c4e0fc9bda42`（keyId `ed25519:c152c23e418c28d8`），zip 四项与磁盘一致；主会话全量 `flutter test --no-pub` **760/760 通过**；`gridnova_api36` 调试版商店导入后三源卡可见，首次四域授权后冷启动连续切换不再弹授权窗，热更新旧导航权限缓存待复核。真实反馈中 0.1.33 全量 `FLOW_VARIABLE_MISSING`、轻量误报失效已定位并在 0.1.34 合成回归覆盖；0.1.34 真实登录后的三源同步尚未实测。D-36 的 `planCourses/planRequirements/profile` 映射在工作区按 v5.1.1 与已确认协议继续接入（0.1.35 范围），D-32 跨重启 Cookie/会话恢复、D-35 后台同步与 D-37 培养方案 PDF 仍缺；验收见 [v2-0.1.34.md](../acceptance/v2-0.1.34.md)。

第 24 切片（A8 插件 0.1.35）：主仓工作区配套普通插件「安装/启用即授权」的同步策略、源卡短状态、`sourceSync.label` 可读名称、统一底部反馈/详情与仅在全部源成功时更新上次成功时间；运行时新增 `parse_html_records` 与 `session_activate.verifyExisting`，`DeclarativeImportMapper` 接入 `planCourses/planRequirements/profile`。插件 0.1.35 的 `syncJwglxtFull` 通过已确认学籍端点、学业情况页要求节点与三表课程生成学籍/方案写回（6 请求、空快照保留旧值），`restoreSession` 通过 `verifyExisting` 复核待恢复持久 Cookie，并在待验证态提供可达「恢复登录」按钮；`sourceSync` label 为 `新教务/实验教务/老教务`。静态回归、11 组规范制品合成运行时回归、`tool/plugin_sdk.dart validate` 与 `verify` 通过（digest `93a1998ff3bf1e5c1ac1c23b856de62199a8b7813d2761d9b005ab3800005041`，keyId `ed25519:c152c23e418c28d8`）；`plugin.gnplugin.zip` 四项与磁盘字节一致，签名后目录冻结。真实登录后学籍/方案与 Cookie 恢复未实测，模拟器/真机验收未做；D-35 后台同步、D-37 培养方案 PDF 仍缺；验收见 [v2-0.1.35.md](../acceptance/v2-0.1.35.md)。

第 25 切片（D-35 后台任务状态/进度，2026-12-24）：`DeclarativeFlow.run`/`ExternalPlugin.runFlow` 增加可选只读 `onStep` 回调；新增宿主侧 `PluginBackgroundTaskRegistry`，把任务阶段、步骤进度、当前步骤、错误码和时间写到 `<dataDir>/plugin_tasks/tasks.json`，不进入插件可写目录；`PluginBackgroundScheduler` 在运行、每步和终态更新登记，并保留 `sync.<id>.last/status/error` 兼容键。新增 `test/plugin_background_tasks_test.dart`，扩展调度器测试覆盖运行中进度、成功终态、失败错误码与间隔内不重复运行。未完成：全量/轻量路由、失败重试/退避、任务随卸载清理、真实插件 0.1.35 的 `background.sync` 声明与真实后台同步验收；见 [v2-background-task-state-2026-12-24.md](../acceptance/v2-background-task-state-2026-12-24.md)。

第 26 切片（D-35 后台档位路由/退避/卸载清理，2026-12-25）：`background.sync` 贡献新增可选 `mode`（`light` 默认 / `full`），仅该槽位允许，同一档位只允许一项且必须声明 `id`；`PluginBackgroundSyncRoute.fromManifest` 统一构造档位，调度器每插件每轮只跑一个到期档位并让轻量优先，全量在下一轮获得机会。请求预算改由该槽位可选 `maxRequests`（1..32）声明，缺省 8，超预算以 `FLOW_BUDGET_EXCEEDED` 失败；后台只读上下文由 `hostContext` 注入（`AppState.startPluginBackgroundTasks` 传 `pluginHostContext`），未注入时流程按缺省值运行。失败改为指数退避（默认 5 分钟起、每次翻倍、上限 60 分钟，`retryBaseDelay`/`retryMaxDelay` 可注入），任务状态新增 `attempts`/`nextAttemptAt` 并持久化，成功清零。每轮先 `pruneToInstalled` 清理卸载残留，`removePlugin` 按插件整体清理，`clearMemory` 供仍持有登记表的宿主丢弃进程内缓存。新增 `test/plugin_background_routing_test.dart` 7 条，定向 11/11 通过、`flutter analyze --no-pub` 无问题；见 [v2-background-routing-2026-12-25.md](../acceptance/v2-background-routing-2026-12-25.md)。未完成：真实插件 0.1.36 尚未声明 `background.sync` 的轻量/全量流程（插件侧契约依赖），真实后台同步未在设备上验收。

第 27 切片（D-39 旧版保险库只读兼容投影，2026-12-25）：新增 `lib/data/legacy_vault_view.dart`，把旧 `pdfPlan`（`allCourses`/`courses`/`degreeCourses` 三种键、`code/courseCode/kch` 等字段别名）归一化为中性课程视图，保留「第 N 学期」序号与学时/学位标记，统计无法投影行与完全重复行；按课程号或去空白名称匹配当前成绩，输出 `gradeMatchedCount`/`gradeMatchedCredit` 供插件展示旧方案完成度；`sources` 输出中性旧来源记录，`campus` 只输出脱敏手机号与布尔/计数字段，Cookie 原文不进入快照。`data.read` 快照新增可选 `legacy` 键与机器可读说明码 `legacy.session.not_restorable`、`legacy.plan.not_adopted`。宿主不自动把旧方案合成 `planCourses`，理由与插件侧采用路径见 [PLUGIN_SDK.md](../PLUGIN_SDK.md)。新增 `test/legacy_vault_view_test.dart` 5 条（v5.1.1 合成备份投影、别名/重复/缺失名、密钥不外泄、加密保存重开逐字段往返、快照键按需出现），定向 5/5 通过；验收见 [v2-legacy-vault-bridge-2026-12-25.md](../acceptance/v2-legacy-vault-bridge-2026-12-25.md)。未完成：插件侧「采用旧培养方案」动作、旧来源到插件源开关的映射、旧 Cookie 重新登录引导，均在插件仓库实现。

第 28 切片（D-35 卸载即清理，2026-12-25）：`PluginBackgroundScheduler` 新增 `pruneTasksForInstalled()`，并订阅 `PluginStoreService.revision`：`start()`/`runDue()` 建立订阅、`stop()` 解绑，卸载、回滚、授权变化后立即把 `plugin_tasks/tasks.json` 收敛到当前已安装集合，不再只依赖下一轮轮询；商店为空或读取失败时保留记录，下一轮 `runDue` 再试。新增 `test/plugin_background_routing_test.dart` 用例「卸载后商店 revision 变化立即清理该插件任务记录，不等下一轮调度」（内存与落盘都清空）与 `test/plugin_background_scheduler_test.dart` 用例「连续失败退避按指数翻倍并封顶 60 分钟」（40 → 60 → 60）。定向 16/16 通过，`flutter analyze --no-pub` 无问题；本轮收尾的主验收为主会话 full suite **839/839 通过**（2026-12-25）。未覆盖：停用（`enabled=false`）插件的 `running` 记录仍保留（属历史状态，清理会丢信息，故不改）；真实插件后台声明与设备验收仍缺——`0.1.37` 静态与合成验证通过（Python 静态回归、Dart 合成运行时回归、`plugin_sdk validate`、`validate_repo.py`），但未签名、未装模拟器，无设备与真实账号验收，清单未声明 `background.sync`，因此 D-35 不结项。

第 29 切片（v2 `when` 条件取反 `varNotEquals`，2026-12-26）：`when` 节点的 `var` 条件此前只有 `varEquals`，无法表达「数量不为 0 / 文本不等于某值」这类守卫，插件只能靠额外计算或重复动作绕过。现新增 `varNotEquals`，取值类型与比较口径同 `varEquals`（文本/数字/布尔，先 `==` 再 `toString()` 宽松比较），同一个 `when` 只允许一个比较值，两者同时出现或都缺失均解析期 `VIEW_INVALID`，变量缺失/`null` 时「不等于」成立。`schemaVersion` 保持 2，既有文档与 v1 行为不变；旧宿主会把该键当作未知字段拒绝。定向 `test/declarative_components_test.dart` 22 条（含新增 4 条）与 `test/declarative_views_v2_test.dart`、`test/declarative_when_route_test.dart`、`test/declarative_collection_test.dart`、`test/declarative_page_sync_writeback_test.dart` 共 19 条全部通过，`flutter analyze --no-pub` 无问题。用途：考试页四个分组改用 `varNotEquals: 0` 守卫，非空组才渲染。

第 30 切片（D-37 PDF 文本底座，2026-12-26）：主仓通用层新增 `lib/plugins/runtime/pdf_text.dart` 与 flow v2 操作码 `pdf_text`。`PdfiumPdfTextExtractor` 用 `pdfrx_engine` 的 `PdfDocument.openData` + `PdfPage.loadText` 在宿主进程内解析，输出 `{pageCount, extractedPages, pages[{page,text,chars,truncated,error}], text, chars, truncated, truncatedPages, failedPages, textEmpty}`，换行统一为 LF；`HostBroker.extractPdfText` 负责输入校验与脱敏轨迹（只记计数），不新增权限槽。预算：单次输入 2 MiB（`request.responseType=base64` 分支同时由 1 MiB 对齐到同一常量，传输层 2 MiB 上限未放宽）、单页文本受 `maxChars` 累计约束、单轮解析次数默认 2（`maxPdfTexts`）。失败码：`PDF_INPUT_INVALID`/`PDF_INPUT_TOO_LARGE`/`PDF_TEXT_EMPTY`/`PDF_PARSE_FAILED`/`PDF_ENGINE_UNAVAILABLE`/`FLOW_BUDGET_EXCEEDED`，插件拿不到宿主错误文本、文件路径、PDF 字节或页面文本轨迹。按 5.1.1 PDF 语义复核（S-50/C-46/C-47）后的修正：单页抽取抛错不再当成「这页没字」，用 `error`/`failedPages` 如实标记；全部页抛错与 0 页文档整份 `PDF_PARSE_FAILED`；无文本层（扫描版）不再返回 `text` 为空的成功结果，改为 `PDF_TEXT_EMPTY`，对应 v5.1.1「PDF 缺少文本层，暂不支持扫描版」的拒绝语义；base64 先剥空白，折行包裹可解析且不计入体积上限。验证：`test/pdf_text_runtime_test.dart` 12/12 通过，其中真实解析用 `test/support/synthetic_pdf_builder.dart` 现场生成的两页合成 PDF（纯 ASCII 测试文本），单页失败聚合用 `PdfrxEntryFunctions` 桩引擎（仅覆盖聚合逻辑，成功路径仍为真实 PDFium）；S-50 语义由合成传输覆盖 `Accept` 头透传、`saveStatusAs`、404 → `FLOW_HTTP_STATUS`、2 MiB+1 → `FLOW_RESPONSE_TOO_LARGE`。既有关联回归 `declarative_flow_v2*`、`plugin_storage_runtime_test.dart`、`external_runtime_probe_test.dart`、`declarative_date_controls_test.dart` 共 40/40 通过。未覆盖：培养方案附件链接发现、培养方案页渲染与解析结果缓存属插件侧（缓存由插件 `storage_write` 保存）；2 MiB 上限窄于 v5.1.1 的 5..24 MB 下载区间，传输层未做 `contentLength` 预检、也未关闭自动重定向，S-50 只按通用下载能力评为「部分」；未做模拟器/真机与真实教务 PDF 验收，未使用 `docs/probe/captures/` 或任何真实账号数据，D-37 不结项。验收记录见 [v2-d37-pdf-text-runtime-2026-12-26.md](../acceptance/v2-d37-pdf-text-runtime-2026-12-26.md)。

第 31 切片（D-38 表格网格解析，2026-12-26）：审 [SWUST_V511_PARITY_MATRIX.md](SWUST_V511_PARITY_MATRIX.md) 第 8 节解析相关条目后，用合成 HTML 逐项对照现有 `parse_table`/`parse_tables`/`parse_html_records`/`extract`/`map_records`，缺口与处置如下：① S-13 课表网格的 `rowspan`/`colspan` 与列占用——现有算子逐行取 `td` 文本会串列，本轮新增 `parse_table_grid` 覆盖；② S-14 单元格内多课程拆分——网格保留单元格原始换行（逐行归一空白），拆分仍由插件用 `map_records`/`extract` 正则声明；③ S-16/S-19 表头同义词与占位词——`parse_tables` 已支持别名数组、`optional` 与占位行跳过，未新增；④ S-26 表头行定位（`th` 数量与首格关键词）——前 8 行扫描加别名包含匹配已能定位，列数阈值属插件侧校验；⑤ S-31 分类打分与 S-34 `scanPage` 逐表扫描——涉及中文/校务词表与阈值，宿主不内置，插件可用 `parse_table_grid.header` 自行判定；剩余缺口是「通用逐表枚举器」（一次输出各表 `header` 与行数，供插件先分类再取网格），留待后续切片；⑥ 选课/评价（jw-base 0.1.31）是 JSON 接口与 `#iskxk` 隐藏字段，`map_records`/`extract` 已覆盖，无解析缺口。实现落在新文件 `lib/plugins/runtime/table_grid.dart`（纯函数、无 IO、无校本规则）与 flow 注册三处；`test/declarative_table_grid_test.dart` 10 条通过，既有 `declarative_flow_v2*` 三个文件 15 条回归通过。未做真实网络与真实页面验证。

第 32 切片（宿主插件协议版本 1.1.0，2026-12-26）：`when.varNotEquals`、`parse_table_grid`、`pdf_text` 属宿主能力新增，而商店、离线包、SDK 制品与运行时加载此前各自把 `hostVersion` 默认写成 `1.0.0`，声明 `>=1.1.0` 的插件在安装与制品解析阶段就会被拒，`hostRange` 也无法表达能力下限。现新增集中常量 `kHostProtocolVersion = '1.1.0'`（`lib/plugins/runtime/host_version.dart`），替换 `ExternalPlugin`、`PluginPackage`（含 `fromArtifactJson`）、`PluginMarketplace`、`PluginStoreService` 的默认值，`AppState` 未显式传值时一并采用。兼容性：既有插件 `>=1.0.0 <2.0.0` 不受影响；写死 `<1.1.0` 的插件被 `MANIFEST_HOST_INCOMPATIBLE` 明确拒绝；显式传入旧版本仍按旧版本判定。`test/host_protocol_version_test.dart` 5 条新增用例，插件商店/市场/离线包/SDK/Agent 安装/运行时探针 44 条回归通过。

第 33 切片（S-49 受控 HTTP 会话默认头与跳数，2026-12-26）：`IoSessionNetworkTransport` 之前只在内部分散处理重定向，默认跳数为 5，且不设默认 `Accept`。现集中 `kHostHttpMaxRedirects = 8`（构造缺省值，对齐 v5.1.1）与 `kHostHttpDefaultAccept`，每跳重设 UA/`Accept`、无请求体补 `Accept-Encoding`；303 → GET 并清空请求体、307/308 保留方法体、每跳吸收 `Set-Cookie`、跨源清除敏感头、缺失 `Location` 或超限抛 `SESSION_TRANSPORT_REDIRECT`、不安全目标抛 `SESSION_TRANSPORT_UNSAFE_URL`。新增 `test/io_session_redirect_policy_test.dart` 6 条真实回环用例（默认 8 跳与 `Accept`、303、307、9 次请求后失败、同源/跨源 `Authorization`、跨跳 Cookie）。与 v5.1.1 的差异：v2 对 301/302 的 POST 也改 GET，v5.1.1 仅对 303 改写，S-49 仍按「部分」登记；GBK/Big5 字符集（S-51）本轮未动。

第 34 切片（D-38/S-31 通用表格枚举，2026-12-26）：补上第 31 切片遗留的「逐表枚举器」。新增 flow v2 `parse_table_index`（`table_grid.dart` 内 `summarizeHtmlTables`）：按跨文档、同选择器、文档顺序枚举所有表格，输出 `count` 与 `tables[{index,id,className,rowCount,colCount,header,headerText}]`；`index` 与 `parse_table_grid.tableIndex` 同一序列，`includeEmpty` 只影响是否列出空表、不改变下标，`rowCount` 排除占位行，宿主不内置中文/校务词表，分类由插件对 `headerText` 用 `filter_list` 声明。`test/declarative_table_index_test.dart` 8 条通过，覆盖顺序与下标、`includeEmpty`、合并表头、多文档、`allowEmpty` 两态、非法参数、端到端选表取网格、空页面。

第 35 切片（S-49 严格重定向策略 + S-51 字符集识别层，2026-12-26）：`request` 新增可选 `redirectMethodPolicy`（`browser` 默认 / `strict`），`TransportRequest` 增加同名字段由 `IoSessionNetworkTransport` 执行：`browser` 保持 301/302/303 的 POST → GET 清体，`strict` 对齐 v5.1.1 只有 303 改写、301/302/307/308 保留方法与体；解析期拒绝其他取值，v1 流程不开放该字段。字符集侧新增 `lib/plugins/runtime/http_charset.dart`：`charsetFromContentType`、`charsetFromHtmlMeta`（前 4 KiB，支持 `meta charset` 与 `http-equiv`）与 `decodeHttpBody`（头 → meta → UTF-8，严格失败宽松并标记 lossy）；GBK/GB2312/GB18030/CP936/Big5 在宿主没有可用纯 Dart 解码器时明确抛 `GBK_ENGINE_UNAVAILABLE`，不引入第三方依赖、不返回静默乱码；传输层 `body` 改用该解码器。测试：`test/io_session_redirect_policy_test.dart` 7 条（含 strict/browser 302 对照）、`test/request_redirect_policy_flow_test.dart` 3 条（默认/strict 透传与非法值解析期拒绝）、`test/http_charset_test.dart` 11 条（识别、边界、宽松解码、四类 GBK 声明、传输层 UTF-8 与两种 GBK 失败）。未完成：真实 GBK 页面解码（需固定解码器）、301/302 的浏览器语义是否在插件侧切换、真实教务响应头形态验证。

第 31 切片（培养方案附件链接发现 + CI PDFium 入口修正，2026-12-26）：`extract_links` 新增可选 `unwrapQueryParam` 与 `pdfSignalsOnly`，把「预览页包裹 → 真实附件」与「PDF 信号/非 PDF 扩展名判定」落到通用层：内层地址支持相对路径、必须是 HTTPS 且与 `baseUrl` 同源、不带 userInfo，否则丢弃候选；`pdfSignalsOnly` 只认路径/查询值/文字里的 `.pdf`，并排除 office/压缩包/图片/音视频/可执行扩展名。输出形状保持 `{label,url}`，仅解包时追加 `unwrapped` 与 `wrapperUrl`，既有插件与精确断言不受影响；匹配词与参数名全部由插件声明，宿主不写校本字段。同时修正 PDF 引擎入口：`PdfiumPdfTextExtractor` 现在按 `Pdfrx.pdfiumModulePath` → 环境变量 `PDFIUM_PATH`（文件存在时）→ 打包原生资产的顺序解析 PDFium；此前直接调 `PdfrxEntryFunctions.instance.init()` 不读 `PDFIUM_PATH`，导致 CI（Linux，工作流用 `PDFIUM_PATH` 提供 `libpdfium.so`）把可用引擎误报为 `PDF_ENGINE_UNAVAILABLE`。验证：`test/plan_link_discovery_flow_test.dart` 4/4、`test/pdf_text_runtime_test.dart` 12/12、`test/declarative_flow_v2_batch_test.dart` 7/7（含 `extract_links` 精确输出断言）与 `declarative_flow_v2*`、`external_runtime_probe_test.dart` 共 24/24 通过，`flutter analyze --no-pub lib test` 无问题。未覆盖：插件 0.1.40 侧尚未接入这两个参数（插件仓与 UI 不在本切片范围），培养方案页渲染与解析结果缓存仍属插件侧；无设备证据。

第 32 切片（C-45/C-50/C-52/C-54 插件接入，2026-12-26）：新增 `request.urlVar`，让「先发现链接、再请求该链接」成为可能——`request.url` 是模板，变量会按参数值做百分号编码，整条 URL 会被编成 `https%3A%2F%2F…` 并被宿主按非 HTTPS 拒绝（`TRANSPORT_UNSAFE_URL`）；`urlVar` 直接取变量里的完整 URL 只做 trim，仍走 `network.request` 权限、精确源、16 次请求与 2 MiB 二进制边界，`url`/`urlVar` 互斥且解析期校验。插件侧新建 `cn.swust.campus-v2@0.1.41`（由 0.1.40 复制，只改 `flows.json`/`manifest.json`/`README.md`，视图与既有 30 个流程不动）：新增 `loadPlanPdf`，链路为 GET 培养方案页 → `extract_links`（`includeTextAny: ["培养方案","培养计划"]`、`unwrapQueryParam: "file"`、`pdfSignalsOnly: true`、`max: 3`）→ 空候选断言 → 首链接 → `request`（`urlVar`、`Accept: application/pdf`、`responseType: base64`）→ `pdf_text`（`maxPages: 150`、`maxChars: 400000`）→ `extract` 取 `text` → 非空断言 → emit `planPdfLink/planPdfText/planPdfPageCount/planPdfTruncated`。稳定失败分支：`FLOW_ASSERTION_FAILED`（无候选）、`FLOW_HTTP_STATUS`、`PDF_TEXT_EMPTY`、`PDF_PARSE_FAILED`、`PDF_INPUT_TOO_LARGE`/`FLOW_RESPONSE_TOO_LARGE`、`PDF_ENGINE_UNAVAILABLE`、`FLOW_BUDGET_EXCEEDED`。验证：主仓 `test/plan_pdf_flow_recipe_test.dart` 2/2（inline 夹具，不读插件子仓）、插件仓 `tools/verify_v2_0_1_41_plan_pdf.dart` 对 0.1.41 制品输出「声明 + 成功路径 + 五个失败分支」全 OK。未覆盖：插件视图仍未提供该流程入口（`jwPortal` 的 `loadPlan` 仍指 `loadAcademicPlan`），C-48 课程表识别与 C-54 下载语义判定未做；未签名、未装模拟器、无真实教务数据。

其余 D-11、D-26、D-30..D-42 仍待实现，按第 6 节顺序推进；D-05（通用卡片族）、D-06、D-07、D-08、D-09、D-23 已完成主要能力。
