# 格新校园 12 阶段实施总计划

目标是完成[四大板块回查](../campus-audit.md)列出的修复、工程调整、功能与 UI，保留[原有七组成果](../campus-refactor.md)。基线为开发分支 `codex/campus-schedule-reliability` 的 `1ddc3e4`。70 项各有一个主责阶段，其中 21 项已通过、24 项部分完成、25 项未做。已通过项纳入回归。阶段文件中的起始状态保留供前后比较。

| 阶段 | 计划 | 优先级 | 主责编号 | 执行状态 |
|---|---|---|---|---|
| 01 | [原生日历](01-calendar.md) | P0 | R04 E02 E01 R01 A01 A03 | 代码与自动化验收完成，隔离 Provider 待验 |
| 02 | [通知可靠性](02-reminders.md) | P0 | A06 A07 A08 A09 A10 A11 E03 E04 E05 | 待实施 |
| 03 | [提醒管理中心](03-reminder-center.md) | P0 | E06 F04 | 待实施 |
| 04 | [教务同步与恢复](04-sync-recovery.md) | P0 | F03 E11 | 待实施 |
| 05 | [Android 桌面小组件](05-widgets.md) | P0 | F02 F01 | 待实施 |
| 06 | [核心状态拆分](06-state-refactor.md) | P0 | E07 E08 E09 A05 A13 | 待实施 |
| 07 | [课表与移动端布局](07-timetable-ui.md) | P1 | F09 U01 U02 U03 U04 U05 U06 U07 U08 U27 U28 U29 A04 R03 E10 | 待实施 |
| 08 | [调课与空闲查询](08-adjustment-free-time.md) | P1 | A02 E12 F08 | 待实施 |
| 09 | [成绩与毕业进度](09-academic-planning.md) | P1 | F05 F06 R02 U09 U10 U11 U12 U13 U14 | 待实施 |
| 10 | [考试周与复习计划](10-exam-week.md) | P1 | A12 F07 U15 U16 | 待实施 |
| 11 | [综合与设置](11-hub-settings.md) | P1 | U17 U18 U19 U20 U21 U22 U23 U24 U25 U26 | 待实施 |
| 12 | [地图、分享与迁移](12-extended-features.md) | P2 | F10 F11 F12 | 待实施 |

## 执行与交付

1. 按顺序逐阶段实现。先验证已有行为，再补缺口，记录失败样例与修复结果。01–04 建立课表、日历、提醒和同步一致性，05–06 验证多入口与状态边界，07–12 交付用户功能并复查此前行为。
2. 各阶段运行 `flutter analyze --no-pub`、`flutter test --no-pub --reporter expanded`。原生变更另跑 `android/gradlew.bat -p android :app:testDebugUnitTest` 和 `flutter build apk --debug --no-pub`。UI 记录窄屏、大字、深浅主题和设备证据。集成项 E10 贯穿全程，在 07 汇总、12 复核。
3. 账号和真实设备数据留在原处。使用合成数据、临时保险库、隔离设备或测试提供方。真实送达、实际落库及模拟验证分别记录。需要外部环境的验收保留待验标记，继续推进独立任务。
4. 每阶段单独提交至现有开发分支，更新本表、阶段文件与审计记录，检查 GitHub Actions。回退按阶段反向提交，持久数据变更保留旧格式读取和恢复路径。不得提交个人截图、账号或备份，不合并 main、不发布正式版。
5. 最终按 70 个编号逐项对账，核查 12 份验收记录与对应提交。缺少关键验证的项继续保留，全部达到验收条件才关闭总目标。
