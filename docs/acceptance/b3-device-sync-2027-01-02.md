# B3 真机同步复核：发现并修复三处真实缺陷（2027-01-02）

> 账号：用户本人手机号（脱敏 `192****3872`），校园网 `SWUST_IPC20_5G`，真机 `320244685900`。
> 登录成功：`已登录 · 校园统一身份 · 刚刚认证`（截图 `build/b3-login/12-after-login.png`）。

## 1. 第一轮（插件 0.5.21）：全量同步部分失败

| 源 | 结果 |
| --- | --- |
| 新教务系统 | 同步成功：课程 +0、时段 +19、考试 +8、更新 12 |
| 实验教务系统 | **失败**：`FLOW_VARIABLE_MISSING: filter_list 输入变量 aexpRows 不存在` |

提示条：「1/2 个数据源同步成功，共 39 条记录」（截图 `build/b3-login/12-after-login.png`）。

**根因**：`syncAexpLight` 的表头过滤步骤（`aexpRowsWithoutHeader`）把输入写成了 `aexpRows`，
而 `aexpRows` 在同一流程后段（`filterAexpCourse`）才产生——顺序错位，轻量同步必挂。

## 2. 修复 → 0.5.22

| 改动 | 说明 |
| --- | --- |
| 轻量表头过滤改读 `aexpRowsRaw` | 解析输出才是该步的输入 |
| 两个流程的 `mapAexpCoursesRaw` 去掉 `id` | 0.5.21 只改了全量那份 |
| 两个流程 `dedupeAexpCourses.uniqueBy` 改 `courseName` | 去掉 id 后按 id 去重会把课程压成一条 |

验证：`build_v2_0_5_22.py --check` 一致、SDK `VALID`、真机安装后 `activeVersion=0.5.22`。

## 3. 第二轮（0.5.22）：变量错误消失，但暴露跨源重复

- 全量同步提示：「同步部分完成：1 个数据源已保存，1 个数据源部分保存（未保存：新教务课表、新教务培养方案、新教务·学籍 等 4 项）」
- **课程列表实测出现同名课程两条**（截图 `build/b3-login/29-course-list.png`）：
  - 习近平新时代中国特色社会主义思想…（周一第 3-4 节）／（周五第 1-2 节）
  - 公共外语（日语）3（周六第 3-4 节）／（无排课）
  - 复变函数与积分变换（周一第 9-10 节）／（周三第 1-2 节）

**根因**：新教务 `syncJwglxtLight.mapCoursesRaw` 把 `id` 映射成 `kch`（课程号），
实验教务按宿主规则派生 id，两边永不相等 → 同一门课各写一条、时段各挂各的。
宿主文档写的是「课程 id 只由学期 + 课程名派生」，插件没有遵守。

## 4. 修复 → 0.5.23

- `syncJwglxtLight.mapCoursesRaw` 去掉 `id` 字段（课程号只留在 `code`）
- 验证：`build_v2_0_5_23.py --check` 一致、SDK 校验通过、仓库 `OK catalog plugins=1 validated`、链校验 `errors=0`
- 真机安装：`activeVersion=0.5.23`

## 5. 仍未解决的（第三轮实测）

0.5.23 上再跑全量同步，提示仍是「1 个数据源部分保存（未保存：新教务课表、新教务培养方案、新教务·学籍 等 4 项）」，
说明 **新教务的写回分支本身有问题**，与跨源去重是两个独立缺陷。下一步要读 `syncJwglxtFull` 的写回步骤与 `DeclarativeImportMapper` 的 `declaresRecordIntent` 判定，
确认是「读到了空记录被判为空」还是「记录键没声明导致跳过写回」。

课程列表去重的复验因页面导航误触未完成（截图 `build/b3-login/31-course-list-0523.png` 停在数据源页），下一轮重做。

## 6. 已确认的好消息

- **升级不掉登录**：0.5.21 → 0.5.22 → 0.5.23 三次换装后，页面仍显示「已登录 · 18 分钟前认证」，`plugin_sessions.sbk` 在位。
- 实验教务不再报变量错误，改为停在诚实的会话守卫（「登录状态已失效，请重新验证手机号」）。
## 7. 第三、四轮（0.5.23 / 0.5.24）：又暴露两处连锁缺陷

### 7.1 0.5.23 的回归：课程 0 门

0.5.23 去掉新教务课程行的 `id` 之后，`filterCourseId`（按 `field: id, notEmpty: true` 过滤）把所有课程行滤掉，
真机表现为 **「轻量同步：课程 0 门、时段 19 条」**（截图 `build/b3-login/40-auth.png`），课表写回因此被判为「未取到新数据」跳过。

修法（0.5.24）：该过滤字段改为 `name`。

### 7.2 0.5.24 后仍存在的问题

同步详情显示本次读取 46 条记录、2 项变化，新增记录是「上课安排 · **未命名课程**」（截图 `build/b3-login/42-detail-0524.png`）：

- 实验/实验课类的课表行 `kcmc`（课程名称）为空，只有 `cdmc`（场地）与 `xm`（教师），
  于是会话的 `courseName` 为空 → 宿主按「学期 + 空名称」派生课程 → 生成「未命名课程」。
- 同时同步提示仍是「未保存：新教务课表、新教务培养方案、新教务·学籍 等 4 项」。

### 7.3 下一步（明确到字段）

1. `mapSessionsRaw.courseName` 增加兜底：`kcmc` 为空时回退到可用的课程名字段（需按真实课表响应确定字段名，例如 `kcmc` → `kcbm`/`cdmc` 组合），或在名字为空时**跳过该行并计数**，不要生成「未命名课程」。
2. 查 `syncJwglxtPlan` 的 `filterPlanRequirementId`（同样按 `id` 非空过滤）与培养方案/学籍写回为何被跳过。
3. 复跑全量同步后，用课程列表核对同名课程是否只剩一条。
## 8. 第五轮（宿主孤儿修复后）：拿到新教务的真实错误

数据源页新教务卡片显示「**部分成功**」，最近错误为两条（截图 `build/b3-login/51-cards.png`）：

```
FLOW_VARIABLE_MISSING: emit 输入变量不存在
PARSER_TABLE_NOT_FOUND: 页面中未找…（表格）
```

| 错误 | 归属 | 判读 |
| --- | --- | --- |
| `FLOW_VARIABLE_MISSING: emit` | 新教务某个 full 流程 | 某个 `emit` 的输入变量在该分支没有生产点（典型：可选数据缺失时前一步 `onFail: continue` 跳过了产出） |
| `PARSER_TABLE_NOT_FOUND` | 培养方案页 | `parse_tables` 的选择器 `table.table.text-center` 在真实页面上没命中 → 培养方案必然「未保存」 |

### 本轮已完成的宿主修复

「未命名课程」的根因在宿主：会话引用的 `courseId` 不在本次课程列表里、又没有课程名可对齐时，
宿主仍把时段写进库，界面上就成了「上课安排 · 未命名课程」。已改为**跳过并计数**：

- `lib/plugins/runtime/declarative_import.dart`：新增 `bundleCourseIds` 检查，孤儿时段计入 `orphanSessions`，摘要里输出「已跳过 N 条找不到对应课程的时段」
- 回归测试 `test/declarative_import_orphan_session_test.dart`：正常时段保留、孤儿时段跳过且摘要可见
- `flutter analyze --no-pub lib` 无问题

### 下一轮的三件事（都不需要用户参与）

1. 定位新教务那个 `emit`：逐个 full 流程找「有 emit、无生产点」的变量，补齐或改成条件发射
2. 培养方案选择器：用插件侧的一次性诊断（把页面 HTML 头部存进插件存储）或换用更宽的选择器（如 `table` + 表头特征）重试
3. 修完后复跑全量同步 + 课程列表核对同名课程只剩一条
## 9. 第六轮（0.5.25–0.5.28）：`emit` 修好、培养方案仍未取到表格

| 版本 | 改动 | 真机结果 |
| --- | --- | --- |
| 0.5.25 | 四个 full 流程在 `emit jwglxtNeedCaptcha` 前补 `storage_read captcha_jwglxt`；培养方案选择器 `table.table.text-center` → `table` | **`FLOW_VARIABLE_MISSING: emit` 消失**；未保存从 4 项降到 **1 项**（只剩培养方案） |
| 0.5.26 | 培养方案页诊断（`extract` 取页面开头 400 字符 → 存储） | 导入失败：`FLOW_INVALID: extract 含未知字段`（用了 `regex` 键） |
| 0.5.27 | 同上，改用 `pattern` 键 | 导入失败：`FLOW_INVALID: extract.pattern 正则无效`（`(?s)` 内联标志 Dart 不支持） |
| 0.5.28 | 正则改 `^[\s\S]{0,400}` | 导入成功、`activeVersion=0.5.28`；但 `plan_page_head` 未在 `state.json` 里读到（键路径或写入时机待查） |

### 当前真机状态（0.5.28）

- 新教务：**部分成功**，`PARSER_TABLE_NOT_FOUND: 页面中未找到目标表格（实得 0 张，期望序号 0）` —— 即使选择器放宽到 `table` 也是 0 张，说明**拿到的响应里根本没有表格**
- 实验教务：同步成功，时段 +20
- 未保存：**只剩「新教务培养方案」1 项**（原 4 项）
- 登录态：`已登录 · 1 小时前认证`，多次换插件不掉

### 下一轮要做的两件

1. 确认诊断键写入位置：`plugin_state/<id>/state.json` 的 `values` 结构里找 `plan_page_head`；读不到就改用页面上的可见提示（如把诊断值放进 `jwglxtCardDetail`）
2. 拿到页面真实内容后判断：是登录页（会话对培养方案页无效）、SPA 外壳（需要换接口），还是 JSON 响应（需要改解析方式）
