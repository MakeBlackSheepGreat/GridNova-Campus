# 06 核心状态拆分

[总计划](README.md) · [审计依据](../campus-audit.md) · P0

涉及 lib/ui/state、Provider、home_page.dart、开发分支工作流。按计划接续第 05 阶段，回归此前已交付的行为。

## 实施任务

- [x] 将页面浏览态与业务 UI 临时状态按课表、同步、提醒、日历、账号、外观六个域建立独立容器，保留 AppState 对外读写接口和存储格式。
- [x] 校园综合页通过 `context.select` 订阅学校档案，不跟随同步进度、周次和提醒状态重建。添加选择器重建次数测试。
- [ ] 后续逐步提取各领域行为与数据查询，覆盖剩余广泛监听点。

## 验收场景

- [x] 逐域运行单测与回归，锁定后重开保留页面、周次、筛选、滚动位置，并执行现有账号切换相关测试。
- [ ] 验证无关页面不因局部状态变更重建。已在 NX302J 验证同进程切页后状态保留；强制结束验收包后重新启动回到课表页，短期浏览状态不会跨进程保留。此为 `BrowsingState` 的当前定义，是否需要恢复上次页签仍未作产品决定。

## 审计基线与逐项要求

| 编号 | 行为 | 起始状态 | 依据与边界 |
|---|---|---|---|
| E07 | 拆分 AppState | 局部完成 | 新增 `domain_ui_state.dart`、`browsing_state.dart`，AppState 通过兼容访问器连接六个域的临时 UI 状态。行为和业务数据查询尚未迁移，后续继续分段拆分 |
| E08 | 缩小页面重建范围 | 有增量 | 校园综合页只订阅学校档案，`state_selector_test.dart` 验证无关通知不触发重建。页面仍有多个广域监听，需后续逐页选择化 |
| E09 | 跨模块自动化 | 通过 | 已加入调课、隔周、跨学期、考试分类、前后台状态、窄屏、同步差异、备份和本轮 R01–R03 用例 |
| A05 | 从后台回来丢失页面 | 通过 | NX302J 在考试页按 Home 后重开仍为考试，回课表保留周次。限同进程，系统杀进程后未验证 |
| A13 | README 测试数字过期 | 通过 | 上轮更新了徽章，本轮清理命令示例残留的 169。当前数量以每次 CI 日志为准 |

## 验收记录

阶段增量实现与本地回归完成。后续扩展项保留待办，整体阶段尚未关闭。

- `flutter analyze --no-pub`：通过，无提示。
- `flutter test --no-pub test/state_selector_test.dart test/schedule_regression_test.dart test/widget_snapshot_test.dart --reporter expanded`：通过，15 项。
- `flutter build apk --debug --no-pub`：通过，组件变更已构建。
- GitHub Actions `49066293962`：通过。
- `android/gradlew.bat -p android :app:testDebugUnitTest`：本机 JDK 25 版本兼容错误，详见第 04 阶段。
- 重建测量：学校选择页构建 1 次，调用无关 `refreshUi()` 后仍为 1 次。
- NX302J 进程恢复检查：验收包在设置页执行 `am force-stop` 后重开回到课表页；深色主题偏好仍由保险库保留。原用户包未停止或改动。
- 剩余风险：AppState 仍负责大量命令与查询。尚未切到六个独立 ChangeNotifier 或覆盖系统回收进程场景。
