# 01 原生日历

[总计划](README.md) · [审计依据](../campus-audit.md) · P0

涉及 CalendarExporter.kt、PlatformBridge、AppState、notification_page.dart。以现有有效课表和原生导出逻辑为起点。

## 实施任务

- [x] 使用实际有效课次构建导出数据，绑定导出学期，调课、自定义课变更和完整同步成功后更新。
- [x] 按本地专用日历限定写入和清理范围。先暂存全部事件再发布新日历，失败时保留旧日历。权限不足或写入失败可重试。

## 验收场景

- [x] JVM 用例确认连续周重复规则、6/8 周逐条事件、暂存写入失败及发布失败行为。Dart 用例覆盖学期、日期、调课、无授权、空导出和异常课程数据。
- [x] 通过注入式替换用例模拟第 N 条失败、发布失败和旧日历清理失败。失败时不会移除旧日历或新发布日历。
- [x] 在独立包名的验收安装中使用 NX302J（Android 13）真实 Calendar Provider 验证隔周课程插入、重复导出替换和清理。两次导出各生成 2 个单次事件，清理成功；仅清理应用专用日历。授权撤销场景仍待验。

## 审计基线与逐项要求

| 编号 | 行为 | 起始状态 | 依据与边界 |
|---|---|---|---|
| R04 | 代码检查发现不连续周生成空重复规则后仅插入一次 | 部分 | `CalendarExporter.rows` 的 JVM 测试确认第 6、8 周两行，无第 7 周，连续周保留重复规则。仅指 Android 系统日历，真实写入与重新导出失败处置待验 |
| E02 | 日期查询与日历一致性 | 部分 | 今日课程和 MCP 空闲查询已改用 `Repository.sessionsOn`。仍需端到端验证跨学期查询、日历实例与课表逐次比对 |
| E01 | 统一有效课程 | 通过 | 仓库统一解析调课、隔周和重叠来源，课表、提醒、冲突检测、下节课取同一结果，见 R01 |
| R01 | 同一课来自两个教务源，课表 1 张卡，排程 2 条 | 通过 | `schedule_resolver.dart` 按周、课名、星期、节次、地点、教师和主题合并一致记录，保留自定义安排。复测 1 卡 1 提醒，异地冲突、隔周和单次调课有测试。字段不一致保留供核对 |
| A01 | 调课后仍在原时间提醒 | 通过 | 周三移周五后仅周五排程。见 `schedule_regression_test.dart`，实际响铃见 A08 |
| A03 | 后续调课破坏不连续周 | 通过 | 只移动已有的第 6、8 周。指定结束周逐周新增是另一个需求，见 E12 |

## 验收记录

实现提交待本阶段提交后补录。

- `flutter analyze --no-pub`：通过，无提示。
- `flutter test --no-pub --reporter expanded`：通过，392 项。
- `android/gradlew.bat -p android :app:testDebugUnitTest`：通过。使用 Flutter 配置的 Temurin JDK 21。系统 PATH 中 Java 25 与当前 Kotlin/Gradle 插件不兼容。
- `flutter build apk --debug --no-pub`：通过。
- GitHub Actions `Campus Checks` run `49056626784`：Analyze、Test、Android debug APK 与 Android JVM tests 全部通过。
- `git diff --check`：通过。
- ADB 发现 NX302J，Android 13。设备验收使用 `cn.gridnova.campus.deviceAcceptance` 独立包名、临时授权和合成课程。真实 Provider 两次导出各返回 2 条，后一次替换前一次，清理返回成功。原 `cn.gridnova.campus.debug` 包、保险库和账号未覆盖；未改动用户日历事件。
- 已知边界：Android Calendar Provider 不支持跨多次 ContentResolver 操作的原子事务。实现采用先暂存、再发布、最后清理旧日历的顺序。旧日历清理部分失败时，新日历保持有效，可能暂时出现重复日历，下一次成功导出会再清理。
- 回退：按总计划反向回退阶段提交。版本化设置对旧数据保持兼容，备份恢复会清除设备级日历授权偏好。不得通过清除应用数据或操作真实日历回退。
- 代码提交：`d17325b`，已推送到 `codex/campus-schedule-reliability`。
- 2026-12-13 再次真机复测：NX302J Android 13 隔离验收包两次导出各返回 2 个隔周事件，随后清理成功。Provider 保留设备原有 `My calendar`，未查到验收课程标题对应事件。授权撤销场景仍待验证。
