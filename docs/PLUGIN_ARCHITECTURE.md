# 插件化架构（Plugin Architecture）

> 2026-12-22 状态：P1 已接受外部声明式运行时基线，`lib/plugins/runtime/` 为尚未接入主流程的探针实现，见 [ADR-002](adr/0002-plugin-manifest-v1.md)；P2 已把内置内核升级为依赖图、串行异步增量生命周期、类型化命令/事件/能力目录，并将开关持久化到保险库 `pluginFlags`，见 [ADR-004](adr/0004-plugin-kernel-p2.md) 与 [P2 验收记录](acceptance/P2-kernel.md)。**P3 进行中**：外观、更新、调试已通过类型化设置槽位贡献（[设置检查点](acceptance/P3-settings-plugins.md)），课表、学业、综合页已由各自大插件通过类型化导航槽位贡献、主壳动态渲染（[导航检查点](acceptance/P3-navigation-pages.md)）；页面内部业务服务、状态与其他大插件继续迁移。**P4 进行中**：确定性制品、Ed25519 签名、CLI 与 GitHub/AtomGit 来源解析模型已离线通过，见 [插件 SDK](PLUGIN_SDK.md) 与 [P4 检查点](acceptance/P4-sdk-source-checkpoint.md)；真实模板仓库/在线拉取与市场安装仍待完成。 **P6 进行中（离线核心）**：OpenAI/Anthropic 非流式适配、预算循环与只读工具边界已实现，见 [Agent 运行时](AGENT_RUNTIME.md) 与 [P6 检查点](acceptance/P6-agent-loop-checkpoint.md)；UI、安全存储、P7 钩子、P9 PTC 与真实联网待完成。 **P7 进行中（离线核心）**：H0–H5 宿主安全管线、固定提示词预设、违法内容闸门、脱敏与工具数据隔离已接入可选流程，见 [Agent 安全](AGENT_SECURITY.md) 与 [P7 检查点](acceptance/P7-security-hooks-checkpoint.md)；生产语义分类器/流式输出/持久审计/H6/UI 与真实联网待完成。 **P9 进行中（PTC 核心与合成闭环）**：受限程序沙箱、宿主提案校验/待确认内存草稿、脚本模型输出程序→合成只读工具→提案的协议闭环已实现，见 [PTC 沙箱](PTC_SANDBOX.md) 与 [P9 检查点](acceptance/P9-ptc-checkpoint.md)；真实模型/浏览器工具、UI 预览确认与完整校务端到端待完成。 **P5 进行中（本地核心）**：受信安装、依赖、更新回滚、启停、数据保留与落盘完整性重验已实现，见 [市场核心](PLUGIN_MARKETPLACE.md) 与 [P5 检查点](acceptance/P5-marketplace-checkpoint.md)；真实远端/市场 UI/鸿蒙实机与生产接线待完成。市场、Agent 与正式浏览器仍是后续阶段；总目标见[重构总计划](plans/README.md)。本文第 1–8 节保留早期内核语义作为对照，已被 P2 替代之处以 ADR-004 为准。

> 目标：格新校园的业务功能以插件组织；主干只负责挂载、开关、依赖、宿主能力、安全与槽位。

---

## 1. 三层模型

```text
主干（Trunk / PluginKernel）
  └─ 大插件（gridModule）        ← 一个板块，如「课表」「学业」「AI」
       ├─ 小开关（ToggleSpec）   ← 大插件自己的 option
       └─ 小插件（gridFeature）  ← 板块里的独立功能，自己也有开关
            └─ 贡献 → 槽位（Slots.*）
```

- **主干**：`PluginKernel`。当前不承载业务，只做解析树、算开关有效值、收集槽位贡献和隔离安装故障。
- **大插件**：一个业务板块，等同 `gridModule(...)`，可带 `options`、`children`。
- **小插件**：板块内的一个功能，`gridFeature(...)`，可以继续嵌套。
- **槽位**：主干定义的扩展点。插件只能「往槽位里放东西」，主干界面只读槽位，互相不 import。

## 2. 主干树草案（按现有界面盘点）

```text
timetable  「课表」
  options: showWeekend / showEvening / compact
  ├─ timetable.grid            课表网格
  ├─ timetable.clock           课表时钟/当前节次
  ├─ timetable.cards           课程卡片
  ├─ timetable.edit            调课/手动编辑
  ├─ timetable.exportImage     课表长图导出
  ├─ timetable.transfer        课表导入导出/分享
  └─ timetable.cards.style     卡片样式（字体、圆角等 option）
academics  「学业」
  ├─ grades                    成绩列表
  ├─ grade.analytics           绩点/成绩分析
  ├─ credit.progress           学分进度/培养方案
  ├─ exams                     考试安排
  ├─ plan                      学业规划
  ├─ innovation.classes        创新学分课程
campus  「校园」
  ├─ events                    校园活动/日程
  ├─ free.time                 空闲时间
  ├─ calendar.export           导出到系统日历
  ├─ calendar.sync             系统日历同步
  ├─ notifications             通知中心
assistant  「智能助手」
  ├─ ai.command                AI 指令解析
  ├─ ai.local.model            （已退役：本地模型支持已移除）
  ├─ ai.voice                  语音输入（依赖平台语音能力）
  ├─ ai.mcp                    MCP 服务
  └─ ai.settings               模型与提示词设置
sync  「同步与数据」
  ├─ sync.jwglxt               新版教务
  ├─ sync.aexp                 旧版教务
  ├─ sync.exam                 实验教务
  ├─ sync.orchestrator         同步编排
  ├─ sources                   数据源管理
  └─ backup                    备份/恢复/迁移（保险库写入等）
platform  「系统集成」
  ├─ platform.notifications    通知权限与发送
  ├─ platform.reminders        提醒排程/取消/测试
  ├─ platform.widgets          桌面小组件
  ├─ platform.liveupdate       实况窗
  ├─ platform.calendar         日历权限与读写
  ├─ platform.update.install   安装更新包
  └─ platform.haptics          振动反馈
update  「应用更新」
  ├─ update.check              启动检查更新
  ├─ update.download           下载/校验
  ├─ update.atomgit            AtomGit 更新源
appearance  「外观与交互」
  ├─ theme                     主题与配色
  ├─ font.scale                字号缩放
  ├─ motion                    动效/动画速度
  ├─ glass                     玻璃效果
  ├─ immersive                 沉浸式模式
debug  「调试」
  ├─ debug.recorder            调试录制器
  ├─ debug.console             调试控制台
```

说明：以上是早期界面盘点草案，不是迁移完成清单。最终 id 在 P1/P3 冻结；发布后名称保持稳定。新的边界表以[总计划](plans/README.md)第 4 节为准。

## 3. 插件接口（`GridPlugin`）

```dart
abstract class GridPlugin {
  String get id;                        // 全局唯一、稳定
  String get title;
  String get description => '';
  String get group => '';
  List<String> get requires => const []; // 依赖的插件 id
  List<ToggleSpec> get options => const []; // 本插件自己的小开关
  List<GridPlugin> get children => const [];
  void install(PluginInstaller i) {}    // 声明贡献，必须轻量、幂等
  void onEnabled() {}                   // 由关到开时（首次挂载不调用）
  void onDisabled() {}                  // 停用/销毁时释放资源
}
```

生命周期：`install → onEnabled(首次挂载后的后续启用)`；停用/重挂时先调 `onDisabled → onDispose`，再按新开关重建。
`install` 只做轻量注册；网络连接、Timer、StreamSubscription 等放在 `onEnabled/onDisabled` 或异步版本。P2 已补齐依赖图、串行异步销毁与宿主能力授权，见 [ADR-004](adr/0004-plugin-kernel-p2.md)。

## 4. 槽位与贡献

`Slots` 常量目前包括：`navTab`、`route`、`settingsSection`、`homeCard`、`timetableOverlay`、`aiTool`、`syncStep`、`migration`、`startupTask`、`platformAction`，以及工作区已开始增加的浏览器工具栏与菜单槽位。

```dart
gridFeature('timetable.clock', '课表时钟', install: (i) {
  i.contribute(Slots.timetableOverlay, const ClockOverlay());
});
```

- 贡献是声明式的：开关变化后内核整体重建贡献，界面用 `kernel.slot<T>(Slots.x)` 读取并监听 `kernel`（`ChangeNotifier`）重建。
- 需要可变状态或资源的，放插件实例的 `State`/服务里，由 `onEnabled` 创建、`onDisabled` 释放，而不是塞进贡献值。
- 槽位类型安全：`slot<T>` 按类型过滤，错类型的贡献会被忽略。

## 5. 开关系统（两级）

| 层级 | 键 | 默认 | 说明 |
| --- | --- | --- | --- |
| 节点启用 | `<pluginId>.enabled` | true | 每个插件隐含的开关，控制整棵子树 |
| 选项开关 | `<pluginId>.option.<optionId>` | `ToggleSpec.defaultValue` | 大插件内的小开关，如「显示周末」 |

有效值规则：

```text
isEnabled(id) = 祖先链所有 enabled != false
              && 自身 enabled != false
              && requires 中每个依赖 isEnabled
              && 自身 install 未抛错
option(id, o) = isEnabled(id) && (用户覆盖值 ?? 声明默认值)
```

- 关掉大插件 → 其下所有小插件、小开关一律无效。
- 小开关的覆盖值会保存；重新打开大插件后恢复用户上次选择。
- 带 `risky: true` 的选项在设置 UI 上应有二次确认/提示。
- 持久化通过 `FlagStore` 接口：P2 已将生产 `appPlugins` 绑定到加密保险库的 `settings.pluginFlags`，`defaults` 提供宿主默认值（如抓取调试关闭），测试可用 `MemoryFlagStore`。详见 [ADR-004](adr/0004-plugin-kernel-p2.md)。

## 6. 语法糖

```dart
gridModule(
  'timetable', '课表',
  group: '学习', description: '课表网格、时钟、导出',
  options: [toggle('showWeekend', '显示周末', defaultValue: true)],
  children: [gridFeature('timetable.clock', '课表时钟', install: (i) => i.contribute(Slots.timetableOverlay, const ClockOverlay()))],
);
```

- `gridModule` 与 `gridFeature` 是同一个声明式构造的别名。
- `PluginInstaller.onDispose/onAsyncDispose` 登记的清理函数按插件归属保存，在停用、重装、失败回滚或关闭时撤销；命令与事件订阅同样随插件作用域清理。
- 新内置功能接入 = 写一个 `gridFeature` 并挂到对应大插件下；外部插件接入走 P1 之后的市场运行时，不使用这个闭包入口。

## 7. 故障隔离现状

- `install()` 抛异常会让该插件记入 `kernel.failures`，并回滚它已贡献的槽位、命令、监听与 disposer。
- `requires` 缺失、自依赖、依赖环或依赖失效时阻断依赖者；原因见 `failures/blockedReasons/unavailableReason`。
- 异步启用失败会撤销安装结果并阻断依赖者；停用/disposer 异常计入 `warnings` 后继续清理。写入持久存储失败时内存覆盖与贡献保持旧值。
- 插件 id 重复在构造时直接 `ArgumentError`。
- 这些是进程内异常隔离，不是安全沙箱；外部包和插件代码执行边界的约束见总计划。

## 8. 早期迁移顺序（已被新路线替代）

早期文档曾规划「内核、平台、课表、学业、AI、自动设置页」六步。它只描述内嵌模块的演化，没有覆盖外部仓库、插件市场、BYOK Agent 与跨端浏览器，故由[总计划](plans/README.md)的 P0–P11 取代，本节不再作为验收依据。

## 9. 目标扩展：外部插件运行时与市场

本节是待 P1 ADR 定稿的设计基线，不表示已实现。

- **两种来源**：内置大插件随主包编译；市场大插件由独立仓库发布声明式包。两者共享稳定 id 和权限词表，但安装路径与信任级别分开。
- **声明式包建议布局**：`manifest.json`（身份、版本、兼容范围、权限、依赖、贡献点、入口）、页面/流程描述、解析与校验规则、资源与文案、许可证和制品签名。具体 Schema 在 P1 冻结。
- **执行**：宿主解释声明式页面与流程，调用自己的能力代理；外部包没有任意 Dart、ArkTS、原生动态库或通用脚本入口。浏览器会话、密钥、网络限制由宿主掌握。
- **市场核心归宿主**：解析 GitHub/AtomGit 链接、校验签名和摘要、隔离暂存后原子安装、依赖和兼容求解、版本回滚、权限升级确认。插件 UI 只能调用受控市场 API，无权批准自身。
- **权限与数据**：按域名范围和会话授予网络能力；按命名空间隔离设置与数据；卸载默认保留数据；关闭插件立即撤销订阅、计时器和授权。

## 10. 目标扩展：Agent 与浏览器

- **BYOK Agent**：OpenAI / Anthropic 适配器放在宿主；密钥进系统安全存储，主模型只看到脱敏上下文与工具结果。
- **PTC 基础循环**：模型在受限解释器中生成只调用白名单工具的程序，由宿主校验并执行。工具围绕浏览、取数、解析、校验和输出提案；Agent 没有文件、Shell、进程能力，也不直接安装插件。
- **强制钩子**：输入闸门、上下文封装、工具授权、结果脱敏、输出校验与安装前审核由宿主固定执行；安全规则不可由提示词或插件覆盖。违法内容在入口与出口严格阻断并保留可测试的审计证据。
- **极简 WebView**：系统 ArkWeb/WebView 经宿主桥接，站点会话隔离；受控 CDP 子集把导航、DOM、网络响应与交互能力暴露给 Agent，而非直接开放原始调试端口。
- **BrowserProfile**：按手机/平板/桌面模板生成一致的 UA、Client Hints、语言、视口、时区与触控配置，用于学校站点兼容；验证码由用户输入，标识配置不以规避站点风控为目标。

## 11. 下一步阅读

- [重构总计划与 P0–P11 验收门](plans/README.md)
- [项目架构现状](ARCHITECTURE.md)（描述重构前的 Flutter 单体，迁移时同步标注）
- [布局规则](layout-rules.md)
- [测试与设备验收边界](TESTING.md)

## 2026-12-23 运行时 v2 重启（用户要求重做插件）

- 结论：旧声明式运行时只能表达有限文本/列表/菜单且只有内置插件能注册导航，无法承载 v5.1.1 原生 UI，必须升级运行时再重制校本插件。
- 已落地地基：manifest v2 可选贡献元数据；views.json schemaVersion 2 富组件 AST 与渲染；外部已安装插件通过 `ui.navTab` 动态贡献主导航；插件安装服务 revision 通知。
- 下一步（尚未完成）：页面动作绑定 flow 与结果回写、分段/搜索筛选的数据绑定、插件独立存储与状态、设置/AI 工具外部贡献、后台同步任务与可恢复会话；随后按 v2 重新制作校务插件并逐页对照 v5.1.1。
