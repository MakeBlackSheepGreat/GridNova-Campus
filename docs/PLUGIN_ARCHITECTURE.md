# 插件化架构（Plugin Architecture）

> 目标：格新校园的每个功能都是一个插件；主干只负责挂载、开关、依赖与槽位。
> 状态：Phase 0 —— 内核 `lib/plugins/plugin_kernel.dart` 与 5 条单元测试已落地，业务迁移分阶段进行。

---

## 1. 三层模型

```
主干（Trunk / PluginKernel）
  └─ 大插件（gridModule）        ← 一个板块，如「课表」「学业」「AI」
       ├─ 小开关（ToggleSpec）   ← 大插件自己的 option
       └─ 小插件（gridFeature）  ← 板块里的独立功能，自己也有开关
            └─ 贡献 → 槽位（Slots.*）
```

- **主干**：`PluginKernel`。不做业务，只做四件事：解析树、算开关有效值、收集槽位贡献、隔离故障。
- **大插件**：一个业务板块，等同 `gridModule(...)`，可带 `options`、`children`。
- **小插件**：板块内的一个功能，`gridFeature(...)`，可以继续嵌套。
- **槽位**：主干定义的扩展点。插件只能「往槽位里放东西」，主干界面只读槽位，互相不 import。

## 2. 主干树草案（按现有界面盘点）

```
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
  └─ innovation.classes        创新学分课程
campus  「校园」
  ├─ events                    校园活动/日程
  ├─ free.time                 空闲时间
  ├─ calendar.export           导出到系统日历
  ├─ calendar.sync             系统日历同步
  └─ notifications             通知中心
assistant  「智能助手」
  ├─ ai.command                AI 指令解析
  ├─ ai.local.model            本地模型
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
  └─ update.atomgit            AtomGit 更新源
appearance  「外观与交互」
  ├─ theme                     主题与配色
  ├─ font.scale                字号缩放
  ├─ motion                    动效/动画速度
  ├─ glass                     玻璃效果
  └─ immersive                 沉浸式模式
debug  「调试」
  ├─ debug.recorder            调试录制器
  └─ debug.console             调试控制台
```

说明：以上 id 为草案，迁移时以各功能模块的最终 id 为准；发布后不改名。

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
`install` 只能做轻量注册；网络连接、Timer、StreamSubscription 等放在 `onEnabled/onDisabled`。

## 4. 槽位与贡献

`Slots` 常量目前包括：`navTab`、`route`、`settingsSection`、`homeCard`、`timetableOverlay`、`aiTool`、`syncStep`、`migration`、`startupTask`、`platformAction`。

```dart
gridFeature('timetable.clock', '课表时钟', install: (i) {
  i.contribute(Slots.timetableOverlay, const ClockOverlay());
});
```

- 贡献是**声明式**的：开关变化后内核整体重建贡献，界面用 `kernel.slot<T>(Slots.x)` 读取并监听 `kernel`（`ChangeNotifier`）重建。
- 需要可变状态或资源的，放插件实例的 `State`/服务里，由 `onEnabled` 创建、`onDisabled` 释放，而不是塞进贡献值。
- 槽位类型安全：`slot<T>` 按类型过滤，错类型的贡献会被忽略。

## 5. 开关系统（两级）

| 层级 | 键 | 默认 | 说明 |
| --- | --- | --- | --- |
| 节点启用 | `<pluginId>.enabled` | true | 每个插件隐含的开关，控制整棵子树 |
| 选项开关 | `<pluginId>.option.<optionId>` | `ToggleSpec.defaultValue` | 大插件内的小开关，如「显示周末」 |

有效值规则：

```
isEnabled(id) = 祖先链所有 enabled != false
              && 自身 enabled != false
              && requires 中每个依赖 isEnabled
              && 自身 install 未抛错
option(id, o) = isEnabled(id) && (用户覆盖值 ?? 声明默认值)
```

- 关掉大插件 → 其下所有小插件、小开关一律无效。
- 小开关的覆盖值会保存；重新打开大插件后恢复用户上次选择。
- 带 `risky: true` 的选项在设置 UI 上应有二次确认/提示。
- 持久化通过 `FlagStore` 接口：生产实现写入保险库文档的 `settings.plugins` 或独立偏好文件；测试用 `MemoryFlagStore`。

## 6. 语法糖

```dart
final timetable = gridModule(
  'timetable', '课表',
  group: '学习', description: '课表网格、时钟、导出',
  options: [toggle('showWeekend', '显示周末', defaultValue: true)],
  children: [
    gridFeature('timetable.clock', '课表时钟',
      install: (i) => i.contribute(Slots.timetableOverlay, const ClockOverlay())),
    gridFeature('timetable.exportImage', '课表长图',
      requires: ['timetable'],
      install: (i) => i.contribute(Slots.settingsSection, exportSection)),
  ],
  install: (i) {
    i.contribute(Slots.navTab, navTabTimetable);
    if (i.option('showWeekend')) {
      i.contribute(Slots.homeCard, weekendCard);
    }
  },
);
```

- `gridModule`（大插件）与 `gridFeature`（小插件）是同一个声明式构造的别名。
- 安装期句柄提供：`contribute(slot, value)`、`option(id)`、`onDispose(fn)`。
- 新功能接入 = 写一个 `gridFeature` 并挂到对应大插件下，不需要改主干或其它板块。
- 关闭/卸载插件不需要改代码：开关、依赖、贡献由内核管。

## 7. 故障隔离

- `install()` 抛异常 → 该插件记入 `kernel.failures`、`isEnabled` 为 false，已贡献的槽位内容回滚，其它插件不受影响。
- `requires` 指向不存在的 id 或缺失依赖 → 该插件视为不可用并记录原因。
- `onEnabled/onDisabled/onDispose` 的异常计入 `kernel.warnings`，不传播。
- 插件 id 重复在构造时直接 `ArgumentError`。
- 找不到槽位内容（插件全关）时界面必须能退回空态，不假设某插件存在。

## 8. 迁移路线（每步可单独验收）

| 阶段 | 内容 | 验收 |
| --- | --- | --- |
| 0（本次） | 内核 + 语法糖 + FlagStore + 单元测试 | `flutter test test/plugin_kernel_test.dart` 通过；本文档 |
| 1 | 在 `main.dart`/`AppState` 旁建立 `AppPluginRegistry`（生产主干树），先只注册「外观」「调试」「更新」三个已较独立的板块 | 应用启动无回归；开关关闭对应功能后界面/行为消失 |
| 2 | 抽离平台能力为 `platform.*` 插件，Android 端 18 个通道方法迁到 `PlatformPlugin` 内；鸿蒙 ArkTS 实现注册到同一组槽位 | Android 全量测试 + 鸿蒙模拟器冒烟 |
| 3 | 迁移「课表」「学业」「校园」到槽位导航、设置分组、首页卡片；`AppState` 只保留数据门面，业务算法下沉到插件服务 | 全量 `flutter test` + 关键页面黄金路径 |
| 4 | 迁移「AI」「同步/数据」「备份」；允许单独关闭 AI 或同步插件，验证不影响课表展示 | 开关矩阵测试 |
| 5 | 把开关 UI 做成自动生成（遍历树：大插件开关 + options + 子插件），接入保险库持久化；旧用户默认全部开启 | 设置页快照对比 |

原则：**不要一次性大爆炸式重写**。每阶段先用内核壳包住旧实现（旧函数/旧 Widget 原样贡献到槽位），行为不变；再逐步搬迁内部。

## 9. 约定

1. 插件 id 用点分层级：`<大板块>.<子功能>`，如 `timetable.clock`；大插件自身用板块名。
2. 插件之间不直接引用彼此的状态；跨插件通信用槽位或内核事件/共享服务接口。
3. 开关默认值必须保证「全部默认 → 与当前版本功能一致」。
4. 任何新功能默认以插件方式接入；主干只加槽位定义，不加 if 分支。
5. 测试：内核已有单元测试；每个迁移阶段补一个「关掉 X 后 Y 仍可用」的开关测试。
