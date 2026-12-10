# v4.23.0

提醒功能补上权限引导，CI 恢复 push main 自动构建。

## 一、提醒为什么之前「不响」

真机排查发现的根因不是代码 bug，而是**三项系统权限**：

| 项 | 排查前状态 | 后果 |
|---|---|---|
| `POST_NOTIFICATIONS` | **granted=false** | 通知发不出去 |
| `SCHEDULE_EXACT_ALARM` | **No operations** | 闹钟被 Doze 压，可能延迟几十分钟 |
| 电池优化白名单 | **未加入** | 后台被杀，提醒任务消失 |

任何一项缺失，提醒都不会响——**而且不会报错**，用户只能等某天上课
发现没收到。

### 现在的做法

打开「上课提醒」开关时先检查权限，缺什么当场弹窗引导：

```
还差几项系统权限
缺少：通知权限、精确闹钟。
这些不开，提醒到点也不会响。现在去开吗？
           [稍后再说]  [去开]
```

点「去开」依次跳系统设置申请三项。之前是直接 `upd(notificationsEnabled: v)`
——用户以为开了，实际永远收不到。

## 二、CI 恢复 push main 自动构建

之前 `release.yml` 只在推 tag 时触发，导致「最新版本安装包」永远是上一个
tag 的——想拿最新代码打的包只能自己本地编。

现在：

```
推 tag v*  → 构建全部平台 + 创建 Release
推 main    → 构建全部平台 + 上传 artifact（不建 Release）
手动触发   → 可选是否建 Release
```

Release 创建条件仍是 `startsWith(github.ref, 'refs/tags/v')`，push main
只出 artifact。

## 三、新增提醒不变量测试

`test/reminder_invariants_test.dart`，5 个用例守「上线后不会静默失效」：

| 不变量 | 为什么重要 |
|---|---|
| 触发时刻都在未来 7 天内 | 排到过去等于不响；超出窗口等于丢失 |
| 同批 id 唯一 | 重复 id 会互相覆盖，5 门课只剩 1 条通知 |
| 跨零点免打扰过滤生效 | 23~08 的区间算错会漏提醒或半夜吵人 |
| 标题必须带课程名 | 只写「上课提醒」用户不知道是哪节 |
| 正文必须带教室 | 用户要知道去哪 |

加上原有的 `reminder_service_test.dart`（15 个）和 `event_reminder_test.dart`
（14 个），提醒链路共 **34 个单元测试**。

## 四、顺手修的两处

**课表分段条被顶栏遮挡**（上一轮修的）：成绩页的「成绩 / 考试」分段条是
`Column` 第一个子项，没走 `ListView`，漏了 `topBarInset`，被顶栏渐变整个
盖住——用户以为考试页没了。

**课表日程不再盖住课程**：日程块原本铺满整列，把课程盖得严严实实。
现在撞课时各占一半并排显示；窄格子自动隐藏「日程」标签只留时间。

## 五、验证到什么程度

```
✅ 单元测试   34 个（时间换算、免打扰、去重、内容、窗口）
✅ 真机排程   AlarmManager 接受，exactAllowReason=permission
✅ 通知链路   fireTestReminder 返回 true，系统 onNotificationPosted 有记录
⚠️ 端到端    「到点自动弹」需真实等一个闹钟周期，CI 无法覆盖
```

集成测试里看到的 `onNotificationRemoved reason: 5` 是**测试环境的假象**：
flutter tool 在测试结束时 force-stop 应用，系统随之清掉它的通知。
日志里能直接看到 `Killing ... cn.gridnova.campus.debug`。

