# 05 Android 桌面小组件

[总计划](README.md) · [审计依据](../campus-audit.md) · P0

涉及 AndroidManifest.xml、AppWidgetProvider、RemoteViews、Repository。按计划接续第 04 阶段，回归此前已交付的行为。

## 实施任务

- [x] 实现 2×2 下节课、4×2 今日剩余、4×4 今日与近期考试，支持点击进入对应页。
- [x] 同步、调课、跨日与尺寸变化时更新。锁定、退出或切换账号后清除详情，空课表提供可操作提示。桌面缓存跨日过期时显示刷新提示，并按系统最短周期请求更新。

## 验收场景

- [ ] 桌面与应用核对时间、地点、调课、冲突、今日列表和倒计时，覆盖无课及多组件实例。
- [ ] 隔离桌面测试添加、调整、移除、重启、锁定和解锁，验证无残留个人数据。

## 审计基线与逐项要求

| 编号 | 行为 | 起始状态 | 依据与边界 |
|---|---|---|---|
| F02 | P0 Android 桌面小组件 | 代码和自动化通过，桌面待验 | 新增三种 AppWidgetProvider、最小数据快照、锁定/销毁清理和对应页跳转。隔离桌面、多实例、真实系统调度待验证 |
| F01 | P0 今日与下节课 | 自动化通过，桌面待验 | 课表页已有时间、地点、冲突、调课和跨周行为；桌面快照复用课程时间、地点、今日剩余和考试数据。视觉与实时更新待桌面设备核验 |

## 验收记录

代码与自动化验收完成。代码提交 `e709312`、`33bba7f`，GitHub Actions `49064659227` 通过。没有在含用户数据的真机安装或添加桌面组件。

- `flutter analyze --no-pub`：通过，无提示。
- `flutter test --no-pub --reporter expanded`：通过，404 项。新增 widget 快照字段最小化、锁定内容清理与近期考试筛选测试。
- `flutter build apk --debug --no-pub`：通过，包含三个 Android AppWidgetProvider 与资源。
- `android/gradlew.bat -p android :app:testDebugUnitTest --stacktrace`：本机失败于 Java 25 被 Kotlin DSL 版本解析器拒绝（`IllegalArgumentException: 25`）。
- `git diff --check`：通过。
- 剩余风险：需要隔离设备实际添加和缩放三个组件，核对桌面启动路由、系统缓存刷新及进程被强制结束后的隐私显示行为。组件缓存仅含课程名、时间和地点，锁定、应用退出时主动清除。首次不提供持续倒计时，Android 桌面更新广播周期受系统调度。
- 回退方式：回退本阶段代码提交即可移除组件，保险库数据格式不变。
