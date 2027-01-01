# B1 四项页面缺陷复验（2027-01-02，插件 0.5.17 / 宿主 1.41.0）

> 真机 `320244685900`（720×1612），调试包由当前 `main` 构建，插件 `cn.swust.campus-v2` 0.5.17。
> 交互一律用 `adb shell input tap` + `android layout` 取 `content-desc` 与 `bounds` 定位，不靠肉眼估计。

## 1. 门户页首屏服务清单为空 — 已修（同一根因）

| 步骤 | 证据 |
| --- | --- |
| 综合 → 教务数据查询（原生） | 页面正常打开，标题「教务数据查询」 |
| 首屏内容 | 直接出现「刷新新版教务服务清单」按钮与 9 条服务（报名申请 / 学籍异动申请 / 转专业申请 / 大类分流申请 / 推免申请 / 双学位报名 / 信息维护 / 学生电子签名维护 / 学生缴费） |
| 空态提示 | `尚未读取新版教务服务清单` 不再出现（`hasEmptyHint=false` 实测） |

结论：与学分页同源——`jwPortal` 页声明了 `onLoad: refresh`，而宿主此前在 route 分支切页后不执行目标页 onLoad。宿主修复后首屏即出服务清单，无需手动点刷新。

> 说明：页面顶部仍显示「需先登录教务会话」徽标，因为本轮换发布者重装插件后插件会话被清空（D-32 按发布者/来源绑定会话，属预期）；服务清单来自插件缓存，不代表已登录。

## 2. 校历学期卡点击无反应 — 仍未修，已定位到新的判别点

复现：校历页滚到「学期」列表，点「2025-2026学年第一学期」卡；前后 `screencap` 的 sha256 完全一致，月历标题仍是「2027 年 1 月」。

本轮用宿主临时诊断日志（`[diag] action=… seed=…`，定位后已回退）拿到的事实：

| 观察 | 含义 |
| --- | --- |
| `action=pickMonth source=user seed={calendarMonth: 2025-09}` | 点击命中，seed 从行字段 `startMonth` 正确解析 |
| 流程无 `PluginFailure` 日志 | `pickMonth` 本身跑通，不是流程报错 |
| 紧随其后 `action=refreshCalendar source=onLoad` | 用户动作成功后宿主按默认策略又跑了一次 onLoad |
| `_V2CalendarView.didUpdateWidget` 有 `oldWidget.month != widget.month` 分支 | 日历组件本身会响应 month 变化，不是渲染层迟钝 |

已排除：点按坐标错（同一坐标/同一 `tap` 节点形态在综合页「查看完整校历」行可正常跳转）、流程失败、组件不刷新。

剩两个候选，都需要改代码验证：

1. **宿主默认值每轮重灌**：`pluginHostContext` 提供 `calendarMonth`（默认当月），合并顺序为 `_data → seed → hostBefore`，且动作完成后再以 `hostAfter` 结尾覆盖。结果是点击时 seed 被默认值盖掉、输出又被盖回。
2. **页面数据不持久**：`pickMonth` 的结果只活在 `_data` 里，没有 `storage_write`；任何重新加载都会回到默认月。

下一步（下一轮做，二选一或都做）：插件侧把选中月份 `storage_write` 并在 `preview` 读回；宿主侧把「保留键（会话/同步状态，始终以宿主为准）」与「默认值键（calendarMonth/pullToRefresh，只在缺失时注入）」分开。

## 3. 调课「修改历史」点击无反馈 — 本轮未复验

## 4. 课程详情内容重复展示 — 本轮未复验

原因：本轮时间用在第 2 项的日志定位与宿主实验上（实验代码已回退，未入库）。第 3、4 项排下一轮。

## 5. 本轮质量门

- `flutter analyze --no-pub lib test`：无问题
- 本轮未改动 `lib/`（实验代码已回退），沿用上一轮的 `flutter test` 1779/1779
