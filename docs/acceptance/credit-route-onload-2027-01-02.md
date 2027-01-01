# 学分页空白根因：路由子页不执行 onLoad（2027-01-02）

> 设备：真机 `320244685900`（720×1612，density 320），宿主调试包 `cn.gridnova.campus.debug` 由当前 `main` 构建，插件 `cn.swust.campus-v2` 0.5.16 → 0.5.17。
> 本页只记录本轮实测与修复证据；不含账号、Cookie、成绩明细等个人数据（截图为本人设备上的真实数据，不入库）。

## 1. 现象与排除

学分修读进度页（学业 → 学分进度「查看」）课程列表只有一句「这个筛选下没有课程」，而上方统计（14.0 / 193.5、必修 14.0、在修 27.8）与「按学期汇总」都有数据。

排除过程（都做了实证据）：

| 假设 | 排除方式 | 结论 |
| --- | --- | --- |
| 培养方案没同步 | 0.5.16 新增的「培养方案课程尚未同步」引导块未出现（`creditCourseCount != 0`） | 排除 |
| 数据没派生分组字段 | 宿主 `_planCourse`（`lib/plugins/runtime/plugin_data_snapshot.dart:387-436`）已派生 `natureGroup`/`studyStatus`/`semesterGroup` | 排除 |
| 分组值不在 `order` 里被丢弃 | `renderV2GroupedCollection`（`render/v2_composite_renderers.dart:1213-1230`）按值分组，`order` 外的值只排到末尾 | 排除 |
| 流程中段报错 | 临时给宿主加 `[diag] flow <id> step <step>` 与失败日志，真机复现：**`refreshCredit` 一步都没跑**（日志里只有 `refreshAcademics`、`restoreSession`、`setGradeFilters`） | 命中 |

## 2. 根因

`ExternalPluginPage._runActionWithSeedChecked` 的 route 分支（`lib/ui/external_plugin_page.dart:744-765`）切到目标页后**直接 return**，从不执行目标页声明的 `onLoad`。插件里有 8 个页面声明了 `onLoad`，其中 6 个是 route 目标页：

| 页面 | onLoad | 进入方式 |
| --- | --- | --- |
| credit | `refreshCredit` | academics.openCredit |
| auth | `refreshSources` | academics.openAuth / credit.openSources |
| calendar | `refreshCalendar` | hub.openCalendar |
| innovation | `refreshInnovation` | hub.openInnovation |
| jwPortal | `refresh` | hub.openJwPortal |
| plan | `refreshPlanState` | jwPortal.openPlan |

所以这些页面首屏只能拿到上一页留在 `_data` 里的字段，自己流程产出的变量（学分页 `creditCoursesView76`、门户页 `jwServices`）永远为空。这也解释了此前记录的门户页首屏「尚未读取新版教务服务清单」，属同一根因。

## 3. 修复

1. **宿主**：route 分支切页后按 `onLoad` 来源执行一次目标页声明的流程；`back` 不重跑，避免来回切换反复发请求；导航后确认仍停留在目标页才执行（`_page?.id != target.id` 则放弃）。
2. **宿主**：`groupedCollection` 新增 `expandAll`（协议 1.41.0）。学分页分组值来自数据（性质/学期），作者无法在 `initialExpanded` 里枚举；v5.1.1 对应页面是所有分组直接铺开，声明式默认全折叠时只剩折叠标题，读起来仍像「没有课程」。
3. **插件 0.5.17**：`credit` 页 `creditGroups` 声明 `expandAll: true`，`hostRange` 提到 `>=1.41.0`。

## 4. 验证

| 场景 | 结果 |
| --- | --- |
| 修复前（0.5.16 + 1.40.0） | 学分页只剩「这个筛选下没有课程」 |
| 修复后宿主（1.41.0）+ 0.5.16 | 统计、通识选修 1/5（三项要求）、按学期汇总 8 行、分组头「必修 83 门 177.5 分 / 限选 31 门 56.0 分」与筛选 chips 全部出现 |
| 再装 0.5.17 | 「必修」组默认展开，直接看到课程行（军事技能训练 0.5 85、高等数学A[1] 5.5 未修、程序设计基础B（C语言）在修 2.0 等） |
| 插件安装链 | 离线包导入 → 首次信任发布者 `ed25519:e6882200094bdc3a` → `activeVersion=0.5.17` |
| 质量门 | `flutter analyze --no-pub lib test` 无问题；`flutter test --no-pub` **1779/1779** |

新增回归：

- `test/external_plugin_route_onload_test.dart`：进入 route 子页会执行该页 `onLoad` 并渲染出结果（修复前渲染空串）。
- `test/declarative_grouped_expand_all_test.dart`：`expandAll` 缺省 false、显式 true、非布尔 `VIEW_INVALID`、true 时两组课程直接可见、false 时需点开。

## 5. 遗留

- 门户页（`jwPortal`）首屏服务清单未在本轮复验：点「教务数据查询（原生）」这一行没有触发跳转（坐标点按无反应），需单独定位是行点击区域还是路由问题；根因与本页相同，但结论要另出一份记录。
- 登录与同步（`auth`）、校历（`calendar`）、培养方案（`plan`）三页同样受益于本修复，但各自需要一次上机复验。
