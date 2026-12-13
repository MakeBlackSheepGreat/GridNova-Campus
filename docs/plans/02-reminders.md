# 02 通知可靠性

[总计划](README.md) · [审计依据](../campus-audit.md) · P0

涉及 ReminderScheduler.kt、ReminderService、AppState。按计划接续第 01 阶段，回归此前已交付的行为。

## 实施任务

- [x] 持久化完整候选队列和 AlarmManager 实际注册 ID，补排时过滤已过期与已注册项，失败项在下一次推进时重试。启动、时钟、时区、应用升级及精确闹钟授权变更后恢复。
- [x] 保险库保存失败时回滚课程增删、调课撤销、带提醒日程删除及提醒设置，避免新旧数据与既有提醒队列分离。
- [x] 对 0、48、49、100 条候选、过期过滤、注册失败重试和重复广播建立纯逻辑测试。

## 验收场景

- [x] 用固定时间值模拟 0、48、49、100 条，验证首条触发后窗口滑动、重复广播拒绝和失败注册项重新进入注册候选集。
- [x] 明确采用 AlarmManager，系统启动、时间/时区变化、升级和授权变化广播触发恢复。常驻 WorkManager 无法保证分钟级时效，本阶段不增加周期任务。
- [ ] 在隔离设备验证真实 AlarmManager 触发、重启、通知授权撤销、Doze、省电白名单与跨日表现。NX302J 上已有调试应用数据和排程，因此没有覆盖安装、清除数据或替换其闹钟。

## 审计基线与逐项要求

| 编号 | 行为 | 起始状态 | 依据与边界 |
|---|---|---|---|
| A06 | 自定义课增删后重排 | 部分 | `AppState.addCustomCourse/removeCustomCourse` 已在保存后重排。仍需用测试通知验证新增和删除后的实际送达 |
| A07 | 教务同步后重排 | 部分 | 成功保存后调用重排。待用测试源验证改时、取消、请求不完整、失败保留原提醒 |
| A08 | 超过 7 天后可能漏报 | 部分 | 候选 365 天，Android 首批登记 48 条。需验证第 49 条、跨天、重启、系统省电和离线恢复 |
| A09 | 浏览历史学期影响提醒 | 通过 | `ReminderService.plan` 按日期选学期，仍排到第 6、8 周 |
| A10 | 日程受课程提醒总开关影响 | 通过 | 课程、考试、自建日程各自开关。关闭课程仍能排日程，旧版关闭状态迁移已有测试 |
| A11 | 编辑日程先删后增 | 通过 | 原位更新保留 ID 和备注，保存异常可恢复原值。见 `schedule_regression_test.dart` |
| E03 | 自动重排与保存顺序 | 部分 | 本轮调课和撤销改为先保存再重排。补写入失败回滚、并发编辑和重排异常用例，见 A06、A07 |
| E04 | 持续补排 | 部分 | `ReminderScheduler.kt` 采用 AlarmManager 滚动补充，未引入原建议的 WorkManager。按 A08 验证，再决定是否需要独立周期任务 |
| E05 | 三类提醒与实际学期 | 通过 | A09、A10 覆盖独立开关和跨学期计算 |

## 验收记录

代码与本地自动化验收完成。阶段提交前补录 GitHub Actions 与提交号。

- `flutter analyze --no-pub`：通过，无提示。
- `flutter test --no-pub --reporter expanded`：通过，398 项。新增 6 项保存失败回滚用例。
- `android/gradlew.bat -p android :app:testDebugUnitTest`：通过。新增 5 项候选窗口、补排、重复事件 ID 和过期触发逻辑用例。
- `flutter build apk --debug --no-pub`：通过。
- GitHub Actions `Campus Checks` run `49059718071`：Analyze、Test、Android debug APK 与 Android JVM tests 全部通过。
- 代码提交：`98e36ea`，已推送到 `codex/campus-schedule-reliability`。
- 回退：反向回退阶段提交。提醒候选状态读取兼容旧版 JSON 数组，并迁移到带版本和 registered ID 的新格式。用户日历、通知和账号数据无需改动。
- 风险：真实 Android AlarmManager 系统行为和权限/省电组合尚未在隔离设备完成验收。手动通知投递仍需 A08 后续设备验证。
