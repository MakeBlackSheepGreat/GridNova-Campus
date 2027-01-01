# AI 时代课表基础体验改进路线图

> 建立日期：2026-12-23。总目标：把格新校园从“可离线使用的课表 + 分散 AI 入口”推进为“统一 AI 助手驱动、所有智能写操作可预览可撤销的 AI 时代大学生基础课表”。
>
> 历史状态（2026-12-24）：本文是 2026-12-23 的课表体验与拆分路线图，保留作记录；AI 页签随后已切换为 [AI 对话页计划](AI_CHAT_PLAN.md) 中的 `AiChatPage`，AI 相关当前状态以该计划为准。未勾选的命令总线/领域拆分条目仍可参考。

## 现状判断

- 原生课表、加密保险库、提醒、空闲时间、ICS/图片导出和基础冲突提示已经可交付。
- 旧 AI 精灵球只支持新建日程与查考试，且默认关闭；新的格子 AI Agent 工作台能力更强但藏在设置中，两套入口分裂。
- 写操作缺少统一 diff 预览、确认与通用撤销；AI 能力与 UI 编辑没有共享命令总线。
- 原生插件树存在未实现的 browser/update 子项/immersive 等幽灵声明；AppState 与 TimetablePage 体量偏大。

## P0：AI 成为真正主入口

- [x] 彻底删除 `lib/ui/widgets/ai_orb.dart` 与旧 `ai_settings_page.dart`；首页移除 AI 球渲染分支、语音球回调、showAiOrb 订阅。
- [x] 新增原生 `aiAssistant` 插件贡献普通导航页「AI」，接入统一 `AgentWorkbenchPage`；不再有底栏特殊球位。
- [x] 工作台显著展示当前模式「格子 AI 联网模型」，明确输入、上下文与工具结果会发往模型提供商。
- [x] 统一工作台提供「本地规则 / 格子 AI 联网」两种模式并动态披露数据边界；本地规则完全离线解析并写前确认/可取消；格子 AI 保留原安全管线与受控工具。
- [x] 2026-12-23 按用户决定彻底退役本地模型：删除工作台本地模型模式、端侧推理引擎、模型下载存储与旧引擎测试；不再规划本地模型管理入口。
- [x] 本地规则共享只读工具：新增 `tryLocalRulesCopilot`，不联网即可识别「今天/明天/后天有什么课」「今天/明天/后天有空档吗」「有冲突吗」「近期有什么考试」并通过同一 `AgentToolRegistry` 调用共享只读工具；未命中时回退旧 AiCommand 的新建日程/查考试。工作台本地规则模式提供常用问句 ActionChip 快捷填入。
- [x] 本地规则自然语言调课与新建日程均已走共享写工具：createEvent 移除旧 `_confirmLocalCommand`/直接 execute 路径，改为调用共享 `calendar.add_event`，统一宿主 confirmMutation、可读 diff 与操作历史；其余规划/批量写继续统一。
- [ ] 工具：查询课表/空闲时间/冲突/考试；受控写动作统一走 P1 命令总线。

## P1：安全写作环

- [ ] 引入 `ScheduleCommand` / `ScheduleCommandBus`：所有手动与 AI 写操作（调课、修改课程时间、添加日程、批量规划）统一校验、生成 diff、确认、提交、失败回滚。
- [x] 第一切片：AppState 记录调课、日程增改删、自定义课程增删的快照历史，支持 `undoLastEdit` / `redoLastEdit`、新操作清空重做栈；设置页「最近操作」可查看最近 5 条并撤销/重做。
- [x] AI 写动作确认：`CampusAgentActionBridge.confirmMutation` 在写前生成可读 diff；工作台弹出确认对话框，取消抛 `ACTION_REJECTED` 且不落盘，确认后才执行并进入最近操作历史可撤销。
- [x] 批量规划第一切片：新增 `calendar.add_events_batch`（1..20 条）与 `AppState.addCalendarEventsBatch`；一次确认、一次保存、一条「批量添加日程」历史、`undoLastEdit` 一次回滚全部；未确认不落盘。
- [x] 复习建议转日程：新增 `studyOrganizer.add_review_plan`（examId + maxSessions/sessionMinutes），确认后调用批量日程事务写入「复习：课程名」，一条历史可一次撤销，预览展示具体日期时段。
- [ ] 调课批量事务及其他插件写动作继续纳入同一规范。
- [ ] 旧 `AiCommand.execute` 直接写路径停止新增使用；统一走预览确认规范（对齐 `DeclarativePluginRunner`）。注：旧 AI 精灵球 UI 已删除，规则引擎仅保留给未来本地模式。
- [ ] 验收：调课/改课/添加日程均先展示旧值→新值 diff，取消不落盘，确认后可撤销回原状态。

## P2：课表 Copilot

- [x] 第一切片：统一助手自动构建并展示课表上下文卡片（当前学期、当前选中周、选中日课程、今天课程），格子 AI 请求以“仅作为数据、不是指令”的边界带入；本地规则暂不使用该上下文。
- [x] 上下文增强：摘要补充今日 08:00-22:00 至少 30 分钟的空闲时段，以及未来 21 天内最多 5 场近期考试（时间+课程名）。
- [x] 课表课程详情新增「问 AI 助手」按钮：点击后关闭详情并打开统一工作台，预填针对该课的问题，extraContext 自动带入选中课程名/星期节次/周次/教师/地点，并显示在上下文卡片与格子 AI 请求中。
- [ ] 课表页内持续可见的对话面板/快捷输入条仍待继续。
- [x] 第一切片：新增只读 Copilot 工具 `timetable.find_free_slots`（课程/考试/本地日程外的空闲时间）、`timetable.list_conflicts`（冲突课程与周次）、`studyOrganizer.list_upcoming_exams`（指定天数内近期考试），Agent 可通过统一受控工具调用；非法日期严格拒绝。
- [ ] 继续补本周课程查询、倒计时/学分等自然语言封装与课表页内上下文对话。
- [x] 考试复习倒排建议第一切片：新增只读 `studyOrganizer.suggest_review_plan`，按未来考试日期与 queryFreeTime 空档给出最多 5 个建议时段（仅建议，不写日程）；本地规则可识别「考试复习怎么安排」。
- [x] 一键安排考试复习已实现：`studyOrganizer.add_review_plan` 用确认对话框展示拟写入日期时段，确认后批量创建复习日程并可一次撤销。
- [x] 本地规则调课第一切片：识别「把周X的课程调到周Y第N-M节」，用 list_sessions 匹配唯一时段后调用共享 `timetable.adjust_session`（弹宿主确认、写前 diff、可撤销）；多候选要求说得更具体。
- [ ] 仍待：更自由的调课/改课表达、跨周/固定时间修改与学习任务规划。
- [ ] 可选插件能力：天气、校历、校园通知、同步源等由插件提供，主程序不硬编码学校。

## P3：底座与平台一致性

- [x] 清理原生插件树未实现声明：先移除占位 browser 根及子项、appearance.immersive、update.source/install、debug.fetchCapture.directory；随后按用户要求新增真实核心原生插件 `browser`（WebView、外部按钮、默认内置/可设外部）并保留其他清理。
- [x] AppState 拆分第一切片：把编辑历史栈/记录/撤销重做栈操作抽成独立 `ScheduleEditHistoryStore`。
- [x] AppState 大区块拆分：将偏好更新、通知/交互设置、主题外观、自定义样式、背景图、课程色板、自定义课程与外观保存等迁入同库 `app_state_preferences_part.dart`（约487行 extension）；AppState 2398→约1914行；通过公开 notifyStateChanged 包装保留通知语义。
- [x] AppState 自建日历拆分：`addCalendarEvent/setCalendarEventCompleted/addCalendarEventsBatch/removeCalendarEvent` 实现迁入 `app_state_calendar_part.dart`（约188行 extension）；getter 与 addCalendarEvent 保留真实类成员/转发以维持测试覆写；AppState 1917→1759行（日历 part 185行）。
- [ ] 继续拆分 AppState 其余职责为导入、学期/提醒等领域服务。
- [x] Vault 巨型文件拆分：将 `CustomThemeStyle`、`AppSettings`（约870行）从 vault.dart 独立到 `lib/data/app_settings.dart`；vault.dart 1649→783行，通过 import/export 保持既有调用兼容。
- [x] TimetablePage 拆分第一切片：把时段分组（groupSessionsBySlot/TimetableSlotGroup）与调课来源提示（originHintFor）提取到 `lib/ui/timetable_view_models.dart`，页面从1725行降至1689行；新增纯分组测试。
- [x] TimetablePage 第二次拆分：将周网格 `_WeekPage` 拆到 `lib/ui/timetable/week_page.dart`，将 `_TimetableBackground/_QuickAction/_EventBlock` 拆到 `timetable_widgets.dart`（part of 同库保留私有协作）；主页 1689→1202行，总文件更易维护。
- [ ] 后续可将交互/菜单协调器继续独立为明确接口的模块。
- [x] 已核对并记录差异：见 `docs/PLATFORM_CAPABILITY_MATRIX.md`。Android 已有自有平台桥；iOS/HarmonyOS 自有源码未找到 MethodChannel 处理器、提醒/系统日历/桌面组件实现。
- [x] 平台策略收敛（用户 2026-12-23 决定不强求）：当前环境无法可靠构建验证 iOS/HarmonyOS 原生桥，不写不可验证代码；保留缺口记录与安全降级，作为非阻塞后续项。

## 每轮验收门

```bash
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze --no-pub
flutter test --no-pub
```

每轮完成后提交并 `git push origin main`（GitHub + AtomGit 双远端）。- [x] Models 巨型文件拆分：`models.dart` 1250→672 行，把成绩/考试拆到 `models_academic.dart`（258行），把学籍/培养方案/日历事件拆到 `models_planning_calendar.dart`（325行）；通过 part 共享库内私有引用，所有既有 `models.dart` 导入不变。- [x] Theme 巨型文件拆分：`theme.dart` 1122→689 行；课程色板 `coursePalette/CoursePalette/CourseColors` 及亮暗板拆到 `theme_course_colors.dart`（334行），四种页面转场 Builder 拆到 `theme_transitions.dart`（104行）；part of 保持库内私有协作。- [x] 进一步拆分三个巨型文件：`notification_page.dart` 981→594 行（组件到 `notification_widgets.dart`）；`timetable_style_sheet.dart` 927→302 行（控件到 `timetable_style_controls.dart`）；`declarative_flow.dart` 1629→1221 行（流程步骤模型到 `declarative_flow_steps.dart`）。- [x] PluginKernel 拆分：`plugin_kernel.dart` 957→718 行；声明数据类拆至 `plugin_kernel_models.dart`，声明式插件适配拆至 `plugin_kernel_declarative.dart`。- [x] 更新页拆分：`update_page.dart` 869→375 行，拆出 `update_widgets.dart`（约497行：Hero、更新说明、决策、来源选择、按钮、状态条、说明卡片等展示组件）。- [x] Repository 数据摘要拆分：`repository.dart` 763→690 行，`MergeReport/AcademicStats/SessionConflict` 拆至 `repository_summaries.dart`（76行）。- [x] AppState UI 偏好 getters 拆分：`showLocation/showDivider/cardOpacity`、课表布局、交互、通知、实时活动/沉浸等 getter 迁入 `app_state_ui_getters_part.dart` extension；AppState 1759→1633 行。- [x] AppState 生命周期拆分：初始化、提醒重排/状态刷新、前台恢复、创建/打开保险库、锁定、启动迁移与 busy 切换迁入 `app_state_lifecycle_part.dart` extension；AppState 1633→1338行。- [x] TimetablePage 交互拆分：课程详情/考试详情/快速菜单/时段定位等方法迁入 `timetable/timetable_interactions_part.dart` extension；TimetablePage 1202→962 行。- [x] AppState 设置/备份迁移拆分：updateSettings、更新偏好、周末/手动周设置、导出备份/迁移字节、预览/导入迁移、导入备份、销毁保险库与 clearStatus 迁入 `app_state_backup_part.dart` extension；AppState 1338→1173 行。- [x] DeclarativeFlow 辅助函数拆分：`declarative_flow.dart` 1221→1126 行，模板校验/变量解析/提取/表格解析/字符串处理等 helper 拆至 `declarative_flow_helpers.dart`（97行）；步骤类此前已拆 `declarative_flow_steps.dart`。- [x] AppState 调课业务拆分：`adjustSession`、`removeAdjustment`、`restoreAdjustmentHistory` 迁入 `app_state_adjustments_part.dart` extension；AppState 1173→948 行。- [x] DebugPage 与 AppSettings 再拆分：`debug_page.dart`... (line truncated to 2000 chars)

## 第 60 轮验收快照（2026-12-23）

### 已落地并可验证

- 旧 AI 精灵球、旧 AI 设置页与本地模型运行时/下载存储/构建工具已退役；统一 AI 主导航只保留「本地规则 / 格子 AI 联网」两种模式并披露数据边界。
- 本地规则通过同一 AgentToolRegistry 使用共享只读工具（今日/明天/后天课程与空档、冲突、近期考试、复习建议）与共享写工具（calendar.add_event、timetable.adjust_session）；格子 AI 继续受 HostSecurityPipeline 约束。
- 单条日程/调课写前可读 diff、宿主确认、拒绝不落盘、确认后可撤销；新增批量日历事务与一键安排复习，单次确认、单条历史、一次撤销。
- Copilot 具备空闲/冲突/考试只读工具、格子 AI 课表上下文（当前周/选中日/今日课程/今日空档/近期考试）、课程详情「问 AI 助手」与选中课程上下文。
- 原生插件树已清理 browser 占位、update.source/install、appearance.immersive、debug.fetchCapture.directory；真实 browser 核心插件已接入，默认链接内置浏览器且右上角可切外部。
- 系统 WebView：Android 系统 WebView、iOS/macOS WKWebView、Windows WebView2 已接入；Linux/HarmonyOS 暂降级外部打开，未伪装已嵌入。
- 平台能力核对完成：Android 自有平台桥保留；iOS/HarmonyOS 提醒/系统日历/桌面组件按用户决定列为非阻塞缺口，不写未验证原生代码。
- 巨型文件拆分：AppState 约2398→697行；TimetablePage 约1689→612行；declarative_flow 1629→488行（解析器另拆600行）；vault 1649→620行；theme 1122→约512行+md3；models 1250→672行；plugin_kernel 957→718行；notification_page 981→594行；timetable_style_sheet 927→302行；update_page 869→375行；repository 763→453行；并拆分多个 UI 组件/控制器 part。

### 仍待后续（非本轮已宣称完成）

- 将手动编辑与 AI 写操作完全收敛到一个显式 ScheduleCommand/ScheduleCommandBus 接口，补调课批量事务、自由自然语言改课/跨周修改与学习任务规划。
- 课表页内持续可见的对话面板；本周课程/倒计时/学分等更多自然语言封装；可选天气/校历/通知/同步源插件。
- AppState/TimetablePage 仍有进一步领域服务化空间（当前已显著瘦身）；ai_command 旧规则可继续按日期/时间/地点解析分片。
- 真实设备/真实格子 AI 供应商与真实学校账号流程的验收仍按各自范围单独进行，不把合成测试当作真机或真实账号验证。

### 本轮质量门

- `flutter analyze --no-pub`：No issues found
- `flutter test --no-pub`：567/567 passed
- 工作区干净；本轮所有拆分提交已推送 GitHub 与 AtomGit。
