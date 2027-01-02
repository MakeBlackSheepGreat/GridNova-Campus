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
## 10. 第七轮（宿主同名课程收敛）：去重彻底解决，课程列表 32 → 16 门

### 10.1 现象与根因

0.5.23 去掉新教务课程行的 `id` 之后，课程列表仍然同名重复（截图 `build/b3-login/93-list-p1.png` 之前的 `91` 轮，共 **32 门**）。
真正的根因在宿主：课程 id 的归属规则在同步侧变过两次（先是教务课程号 `kch`，后改为「学期 + 课程名」派生），
**按旧规则写进库的行不会因为规则变化自动消失**。于是同一门课留下两条：旧的带时段、新的「无排课」，
或两边各挂一半时段。

### 10.2 修法（宿主）

`lib/data/repository_merge_part.dart` 新增 `_collapseDuplicateCourses()`，在每次带课程/时段的合并末尾执行：

1. 按「学期 + 课程名」分组非 `custom` 课程行；
2. 组内以**挂着时段最多**的那条为准，其余行上的时段改挂到它（保持 id 不变、只改 `courseId`），再删掉其余行；
3. 改挂后按 `_sessionKey`（学期 + 时段签名）再收敛一次，避免同一格出现两遍；
4. **同名但教师不同且都不为空时不合并**——同名不同老师往往真是两个教学班，合并会把其中一个班从课表上抹掉；
5. `custom` 来源（用户自建）完全不参与，自建同名课程是正当记录。

### 10.3 真机验证（0.5.28 + 宿主收敛）

| 项 | 结果 | 证据 |
| --- | --- | --- |
| 全量同步 | 「1 个数据源已保存，1 个数据源部分保存（未保存：**新教务培养方案**）」——`emit` 类错误全部消失 | `build/b3-login/90-sync-collapse.png` |
| 课程列表 | **32 门 → 16 门** | `build/b3-login/98-settings-after.png`、`99-p1.png` |
| 合并效果 | 「复变函数与积分变换」一条、含 2 个时段（周一 9-10 / 周三 1-2）；「大学物理实验A1」一条、含 4 个时段；「计算机…基础」一条、含 8 个时段 | `build/b3-login/99-p1..p4.png` |
| 仅存的同名对 | 「程序设计基础B（C语…）」谭顺华（周五 5-6）与陈淼（周四 5-6）——**教师不同，属两个教学班**，按设计保留 | `build/b3-login/99-p3.png` |
| 课表 | 周三 5-6 只剩一格「程序设计基础B（C语…」，不再叠两条；无「未命名课程」 | `build/b3-login/A0-timetable-after.png` |

### 10.4 测试

`test/repository_course_collapse_test.dart`，4/4 通过：

| 用例 | 钉住的行为 |
| --- | --- |
| 同名课程合并成一条，时段改挂到保留的那条 | id 不同的同名课程必须收敛，时段不能变成孤儿 |
| 改挂后签名相同的时段只留一条 | 改挂不能让同一格出现两遍 |
| 自定义课程不参与同名合并 | 用户自建同名课程是正当记录 |
| 同名但教师不同的课程不合并 | 两个教学班都要在课表上 |

`flutter analyze --no-pub lib` 无问题。

### 10.5 仍在的遗留

- **新教务培养方案**：`PARSER_TABLE_NOT_FOUND`。选择器已放宽到 `table` 仍 0 张，0.5.28 的诊断步骤
  在 `plugin_state` 里写入了 `plan_page_head` 键但值为空——说明 `extract` 也没取到内容，即 `syncPlanPage`
  本身可能是空响应。下一步应改为把页面长度与 URL 一起落到存储，或直接在卡片详情里显示，再判断是
  「会话对该页无效」「SPA 外壳」还是「JSON 响应」。这不属于 B3 的去重范围，单独跟踪。
## 11. 第八轮（0.5.29 / 0.5.30）：培养方案页真相 = zftal SPA 外壳，没有表格

### 11.1 诊断链的三次修正

| 版本 | 改动 | 结果 |
| --- | --- | --- |
| 0.5.28 | `extract(pattern='^[\\s\\S]{0,400}', group=1)` | 写入 `plan_page_head` 但恒为空串 |
| 0.5.29 | 去掉 `fetchPlanPage` 的 `echarts=1&layout=default` 参数；把最终 URL 写进 `plan_page_url` | URL 确认正确，但 head 仍空 |
| 0.5.30 | 正则改 `^([\\s\\S]{0,400})`——**0.5.28/29 的 `group=1` 配的是一个没有捕获组的正则，所以永远取到空串** | **拿到真实页面开头** |

### 11.2 结论

`plan_page_url` = `https://jwxt.swust.edu.cn/xsxy/xsxyqk_cxXsxyqkIndex.html?gnmkdm=N105515`，
`plan_page_head` 实际内容是 zfsoft 前端框架的外壳页：

```html
<!doctype html>
<html><head>
<script type="text/javascript">
	var _path = "";
	var _stylePath = "/zftal-ui-v5-1.0.2";
	var _reportPath = "https://jwxt.swust.edu.cn/WebReport";
```

即：**这个 URL 返回的是 SPA 外壳，表格由前端脚本再请求接口后渲染**。所以 `parse_tables` 无论选择器写成
`table.table.text-center` 还是 `table`，实得都是 0 张——不是选择器写窄，是响应里根本没有表格。

### 11.3 下一步（明确到接口层）

1. 在 0.5.30 的 `plan_page_head` 基础上再存一段更大的切片（或直接存 `<script src>` 列表），
   找到前端请求的数据接口（zftal 常见形态：`/xsxy/xsxyqk_cxXsxyqk.html`、`...List.html` 或 POST JSON）。
2. 把 `fetchPlanPage` 改成请求该接口，`responseType: json`，解析方式从 `parse_tables` 改为 `map_records`。
3. 在那之前，培养方案这一项在同步摘要里保持「未保存」，不做假成功。

### 11.4 本轮同时修掉的构建侧坑

- `release_plugin.ps1` 要求版本目录里有 `README.md`，0.5.29 首次发版因缺它中断 → 生成脚本改为从上一版复制。
- 0.5.30 首次构建把 `diagPlanPageUrl` 又插了一次，导入报 `FLOW_INVALID: 流程内步骤 id 重复`（真机实测）
  → 生成脚本改为「已存在则跳过」。
## 12. 第九轮（0.5.31–0.5.34）：培养方案页定案——表单页，数据要 POST 回来

### 12.1 这一轮试了什么、服务端怎么回答的

| 版本 | 尝试 | 服务端/页面回答 |
| --- | --- | --- |
| 0.5.31 | 诊断扩大到页面 4000 字符 | 前后 12KB 全是 CSS 与隐藏域，`<table>` 计数 **0** |
| 0.5.32 | 改成数据页 `xsxyqk_cxXsxyqk.html?gnmkdm=N105515`（照搬成绩页的做法） | 服务端直接报错：**「请求的方法 cxXsxyqk 在对象 XsxyqkAction 中未定义！」** |
| 0.5.33 | 恢复 Index，另抓 4000–8000 / 8000–12000 两段 | 中段出现 `<form id="form" action="/xsxy/xsxyqk_cxXsxyqkIndex.html" method="post">`，即**本页是个查询表单**；尾段是各种状态勾选（学分未满、课程替代…） |
| 0.5.34 | 移除全部诊断步骤、恢复原 URL | 干净版本；同步详情 5 项里 4 项成功 |

### 12.2 定案

培养方案数据**不在这个 GET 请求里**：`xsxyqk_cxXsxyqkIndex.html` 返回的是查询表单页，
结果要靠 POST 回同一路径（表单隐藏域含 `xh_id`、`xxdm`、`xsdm`、`cjzt` 等，外加学年/学期），
页面由服务端渲染表格后才解析得到。未带会话抓包拿不到完整字段集，所以：

- 插件侧保留原始请求，如实把这一项标成 **`PARSER_TABLE_NOT_FOUND` 同步失败**，不做假成功；
- 0.5.34 已把 0.5.26–0.5.33 全部诊断步骤删除（此前会往插件存储写 12KB 页面片段）。

下一步（明确）：在真机做一次带会话的表单提交抓取，拿到 `xh_id` 等字段后，把 `fetchPlanPage` 改成 `POST` + `parse_tables`。

### 12.3 最终同步状态（0.5.34 真机，截图 `build/b3-login/F1-final-detail.png`）

| 数据项 | 结果 |
| --- | --- |
| 新教务课表 | **同步成功**：课程 +11、时段 +52、更新 24 |
| 新教务考试 | **同步成功**：考试 +8 |
| 新教务·学籍 | **同步成功**：学籍信息已更新 |
| 新教务成绩 | **同步成功**：更新 34 |
| 新教务培养方案 | 失败 `PARSER_TABLE_NOT_FOUND`（见 12.2，表单页需 POST） |

课程列表在 0.5.34 上再同步一次后仍是 **16 门**（截图 `build/b3-login/F3-settings.png`），
说明宿主的同名收敛是幂等的，不会被重复同步破坏。

### 12.4 鸿蒙 P11 构建通道复核（本轮补做）

为排除「换个执行通道也许能构建」，本轮另开一个持久终端会话重跑 `flutter build hap --debug --no-pub`：
结果与之前一致——构建崩溃，报告里连 `storage.flutter-io.cn`、`cocoapods.org`、`github.com` 都报网络不可达，
说明本机沙箱同时限制了回环 socket 与外网。**两条通道都试过，P11 逐页验收在本机无解。**
## 13. 第十轮（0.5.35 / 0.5.36）：POST 也拿不到表格，收口为「页面内 AJAX」

### 13.1 0.5.35 的两个实验

| 实验 | 做法 | 结果 |
| --- | --- | --- |
| POST 提交 | `POST xsxyqk_cxXsxyqkIndex.html?gnmkdm=N105515`，`form` 带 zfsoft 惯用字段（`xnm`/`xqm`/`queryModel.showCount`/`queryModel.currentPage`/`sortName`/`sortOrder`） | 返回的仍是**同一个前端框架外壳**（`_stylePath=/zftal-ui-v5-1.0.2`），`<table>` 计数 **0** |
| 继续抓页面 | 12000–16000、16000–20000 两段 | 到 20000 字符为止只有隐藏域（`sfkfzts`、`sycdbjfs` 等）与导航栏；数据区还在更后面 |

### 13.2 定案（不再猜参数）

培养方案数据由页面内的 AJAX 二次请求取得，位置在 20KB 之后的脚本里。
**正确的下一步不是继续猜 URL/表单，而是一次带会话的抓包**（浏览器 DevTools 或宿主 CDP 通道），
记录页面加载时真正发出的请求（URL、方法、请求体），再照抄进 `fetchPlanPage`。

在拿到那条请求之前，这一项保持「同步失败」如实呈现，插件不再带诊断代码：
0.5.36 已把 0.5.26–0.5.35 的全部诊断步骤删除（此前往插件存储累计写入了 7 个页面片段键）。

### 13.3 收口状态（0.5.36 真机，截图 `build/b3-login/G0-final-0536.png`）

- 同步详情：读取 154 条记录，**5 项里 4 项成功**（课表、考试、学籍、成绩），培养方案失败
- 课程列表 16 门（幂等，重复同步不回升）
- `catalog.json` = `0.5.36` = 设备 `registry.activeVersion`（一致）
## 14. 第十一轮（浏览器抓包 + 0.5.38）：培养方案定案为「学校侧无数据」

### 14.1 用浏览器扩展在真实登录态下抓包（2027-01-02 19:00）

用 `browser-agent-control`（Edge 扩展通道，relay + 本机 CDP）在自己的后台工作标签打开
`xsxy/xsxyqk_cxXsxyqkIndex.html?gnmkdm=N105515`，**浏览器里是登录态、页面也能显示摘要**：

> GPA 3.516、计划总课程 96 门、通过 13、未修 58、在读 25、计划外通过 20

但页面上的 `<ul class="treeview">` **是空的**（`li` / `.title` / `table` 计数全为 0），
带 `xnm=2026&xqm=12` 再打开同样为空。页面脚本 `cxXsxyqkIndex.js` 的取数方式是：

```js
jQuery.post(_path+'/xsxy/xsxyqk_cxJxzxjhxfyqKcxx.html', Object.assign(paramCommon, {
  xfyqjd_id: xfyqjd_id, xh_id: #xh_id, cjlrxn, cjlrxq, bkcjlrxn, bkcjlrxq,
  xscjcxkz, cjcxkzzt, cjztkz, cjzt }), callback, 'json')
```

——**逐个树节点**取课程。树为空 → 一个请求都不会发。直接按该接口 POST（带页面自己的隐藏字段值）
返回的仍是错误页，进一步印证没有可取的节点。

所以此前所有「选择器放宽 / 改数据页 / POST 回 Index」的尝试注定拿不到表格：**服务端没有数据**。

### 14.2 改法：让「合法空」有正确表达

| 位置 | 改动 |
| --- | --- |
| 宿主 `lib/plugins/runtime/declarative_flow.dart` | `parse_tables` 按序号取表越界时，`allowEmpty` 现在真的生效（跳过并输出空列表）；此前无视 `allowEmpty` 直接抛 `PARSER_TABLE_NOT_FOUND`，插件声明了也救不回来 |
| 插件 0.5.38 | 解析后按「课程行数是否为 0」判定：emit `confirmedEmpty` + 一条可读 warning；同时移除空数据时会硬失败的 `p95RequirePlan` assert |

### 14.3 真机结果（0.5.38，截图 `build/b3-login/M0-detail-0538.png`）

同步详情新增「未取到的数据」区块：

> ⚠ 学校侧当前没有学业要求数据（页面的学分要求树为空），本次不覆盖已有培养方案

| 数据项 | 结果 |
| --- | --- |
| 新教务课表 | 同步成功：课程 +11、时段 +52、更新 24 |
| 新教务考试 | 同步成功：考试 +8 |
| 新教务·学籍 | 同步成功 |
| 新教务成绩 | 同步成功：更新 34 |
| 新教务培养方案 | **部分成功**（不再是「同步失败」），原因如上 |

### 14.4 测试

`test/declarative_table_index_test.dart` 新增用例：按序号取表越界时 `allowEmpty: true` 返回空列表、`false` 仍失败关闭 —— **9/9 通过**。
## 15. 第十二轮（浏览器实测纠正 §14 的结论）：数据是有的，问题在「表格由 JS 生成」

> 用户指出「先看截图，别猜」。按此重做后确认：§14 的「学校侧无数据」是**错的**。

### 15.1 实测过程与结果

| 步骤 | 结果 |
| --- | --- |
| 顶层打开 `…Index.html?gnmkdm=N105515`（少了 `echarts/layout`） | 只见摘要与图例，`jQuery` 未注入、树未初始化 → **这就是我之前误判的来源** |
| 顶层打开 `…Index.html?echarts=1&gnmkdm=N105515&layout=default` | **3 张表、7 个节点**，摘要 GPA 3.516 |
| 门户 SPA（`jw-base/#/04/N105515`）的 iframe 内 | 同样 3 张表；表头 `修读状态/成绩学年/学期/课程号/(空)/课程名称/学时/课程性质/学分/课程类别/最大成绩/绩点`，行数 67/31/21 |
| 原始 HTML 里搜课程名「军事技能训练」 | **搜不到** → 行数据不在 HTML 里 |
| 原始 HTML 里搜 `id="xh_id"` | 有：`<input type="hidden" name="xh_id" value="…" id="xh_id"/>` |
| 原始 HTML 里搜 `<li xfyqjd_id=` | **没有** → 树也是 JS 生成的 |

### 15.2 真正的数据源（已抓到并验证）

页面自己的 `loadKc()` 对每个末级节点发一次请求：

```
POST /xsxy/xsxyqk_cxJxzxjhxfyqKcxx.html?gnmkdm=N105515
form: fromXh_id=  xfyqjd_id=<节点>  xh_id=<隐藏域>
→ JSON 数组
```

实测（真实登录态，浏览器内同源请求）：

| 节点 | 行数 | 说明 |
| --- | --- | --- |
| `…zx1wfx` | 66 | 必修 |
| `…zx2wfx` | 30 | 限选 |
| `qtkcxfyq` | 20 | 其他课程 |

字段：`KCH_ID/KCMC/JHXF/XDZT/XNM/KCLBDM/KCXZMC/XNMC/CJXQMC/CJ/KCLBMC/XF/XBX/MAXCJ/KCH/JD/JYXDXNMC/JYXDXQMC/SFJHKC`。
最小请求体（只要这三个字段）即可返回，学期参数可省。

### 15.3 已实现与当前卡点

插件 0.5.43 起改成逐节点 POST 取 JSON（`p43XhIdRows → p43Nodes → repeat POST → map_records → planCourses`），
宿主侧无改动。真机上仍未取到行，探针定位如下（0.5.45/0.5.46）：

| 探针 | 值 | 含义 |
| --- | --- | --- |
| `plan_probe_tag` | `<input type="hidden" name="xh_id" value="…" id="xh_id"/>` | 页面**有**这个元素 |
| `plan_probe_li` | `NO-LI` | 原始 HTML 里**没有** `<li xfyqjd_id=` → 树是 JS 生成，节点 id 取不到 |
| `plan_probe_xhid` | 空 | `parse_html_records` 用 `#xh_id` 取值为空 |
| `plan_probe_req_first` | `EMPTY` | `planRequirementsRaw` 为空（与 NO-LI 一致） |

新增 `test/parse_html_records_selector_test.dart`（3/3 通过）证明：同一算子在等价 HTML 上
`[xfyqjd_id]`、`#xh_id`、`extract path='0.v'` 都正常 → 卡点在这份 357KB 页面的 DOM 解析，
或插件取到的 HTML 与浏览器 fetch 的并非同一份。

### 15.4 下一步（明确）

1. 节点 id 改从页面 JS 字面量用正则抓（`xfyqjd_id=\"...` 只出现在脚本字符串里），不再依赖 DOM；
2. 顺带确认 `#xh_id` 解析为空的原因：把 `syncPlanPage` 前 2KB 与浏览器 fetch 的开头逐字节比对；
3. 两条任一生效，`planCourses` 就能一次拿到 116 行。
## 16. 第十三轮（按用户提示复查「学生信息查询」页）：培养方案的真实位置

### 16.1 我之前的抓法错在哪

| 我做过的 | 问题 |
| --- | --- |
| 只盯「学业情况查询」（`xsxyqk_*`）页 | 那个页的学分要求树和课程表**都是 JS 生成**；行数据来自逐节点 `POST xsxyqk_cxJxzxjhxfyqKcxx.html`（必修 66/限选 30/其他 20 行）。它的 `<li xfyqjd_id>` 不在原始 HTML 里，所以 `parse_html_records` 永远空 |
| 打开页面时漏了 `echarts=1&layout=default` | 少了这两个参数，页面连 `jQuery` 都不初始化 → 我据此误判成「学校侧无数据」 |
| 没查「学生信息查询」页 | **培养方案的真身在这里**：该页标签栏里有「培养方案」，隐藏域 `jxzxjhxx_id=202531105`，点开后是 `jxzxjhgl/jxzxjhxxwh_cxDyJxzxjhxx.html?jxzxjhxx_id=202531105&gnmkdm=N100801`，**响应体直接是 PDF**（`%PDF-1.4`，11453 字节） |

### 16.2 证据

- 学生信息查询页文本与标签：`基本信息/学籍信息/学生照片/其他信息/联系方式/奖惩信息/成绩信息/选课信息/**培养方案**/学籍异动`
- 该页 HTML 内含 `name="jxzxjhxx_id" value="202531105"`
- 计划详情页响应：`%PDF-1.4`，10 个 Flate 流（已存 `build/plan-202531105.pdf`）

### 16.3 改动（0.5.47）

`loadPlanPdf`（应用里「培养方案」页的刷新动作）原来从学业情况页 `extract_links` 找 PDF 链接——那里没有可用链接，断言必挂。现在：

1. `profile`（学生信息页）之后用正则取 `jxzxjhxx_id`；
2. 拼出固定 PDF 地址 `jxzxjhgl/jxzxjhxxwh_cxDyJxzxjhxx.html?jxzxjhxx_id={{id}}&fromXh_id=&gnmkdm=N100801`；
3. 作为**首选候选**塞进 `planCandidates`，`bytes` 会先按它取 base64，再回退到旧链接。

### 16.4 真机现状（0.5.47）

应用内「学分修读进度」页本身已有完整培养方案数据（需修 193.5、必修 139.5、选修 54.0、按学期汇总 2026→2029 共 ~59 门），说明计划数据在本地是可用的；
同步卡片里的「新教务培养方案」项与这个页面走的是不同数据源，仍标「部分成功」，下一步把它接到同一条 PDF 链路上。
## 17. 第十四轮（0.5.48–0.5.50）：培养方案 116 门全部同步成功

### 17.1 做法

不再解析 JS 生成的 DOM，改成「计划号 → 推导节点 id → 逐节点取 JSON」：

1. 取学生信息页（`xsgrxxwh_cxXsgrxx.html?gnmkdm=N100801`）隐藏域 `jxzxjhxx_id`（=202531105）；
2. 节点 id 就是「计划号 + 后缀」：`<id>zx1wfx`（必修 66）、`<id>zx2wfx`（限选 30），外加固定节点 `qtkcxfyq`（其他课程 20）；
3. `POST xsxyqk_cxJxzxjhxfyqKcxx.html?gnmkdm=N105515`，表单 `{fromXh_id:'', xfyqjd_id, xh_id}` → JSON 数组；
4. `map_records` 直接按 `KCMC/KCH/XF/JHXF/KCXZMC/KCLBMC/XDZT/CJ/XNMC/XQMMC/JYXDXNMC/JYXDXQMC` 映射成 `planCourses`。

### 17.2 三轮修正

| 版本 | 结果 | 修法 |
| --- | --- | --- |
| 0.5.48 | `IMPORT_INVALID: inPlan 须为布尔值`（说明行已取到） | 计划把 `SFJHKC` 映射为 bool |
| 0.5.49 | 同上——映射没生效：构建脚本「步骤已存在就跳过」，0.5.48 的旧 `p48*` 步骤被保留 | 构建时先删 `p48*` 再重建 |
| 0.5.50 | **全部 5 项同步成功，「培养方案课程 116」** | 干脆去掉 `inPlan` 字段映射（宿主有默认） |

> 另一个坑：同版本号重装会被商店忽略（digest 变了也不装），所以每轮都换版本号。

### 17.3 真机结果（0.5.50，截图 `build/b3-login/T0-detail-0550.png`）

| 数据项 | 结果 |
| --- | --- |
| 新教务课表 | 同步成功：课程 +11、时段 +52、更新 24 |
| 新教务考试 | 同步成功：考试 +8 |
| **新教务培养方案** | **同步成功：培养方案课程 116** |
| 新教务·学籍 | 同步成功 |
| 新教务成绩 | 同步成功：更新 34 |

顶部提示从「1 个数据源部分保存」变成 **「同步完成：2 个数据源已保存」**。
## 18. 第十五轮（0.5.51）：建议学期补齐，「83 门没有建议学期」消失

`zx1wfx`/`zx2wfx` 两节点的建议学期在 `JYXDXNMC`/`JYXDXQMC` 上，而「其他课程」节点 `qtkcxfyq`
的 `JYXD*` **全为空**、学期在 `XNMC`/`XQMMC` 上。所以拆成两段分别映射：

| 段 | 节点 | 建议学年/学期取自 |
| --- | --- | --- |
| `p51Plan*` | `<id>zx1wfx` + `<id>zx2wfx` | `JYXDXNMC` / `JYXDXQMC` |
| `p51Other*` | `qtkcxfyq` | `XNMC` / `XQMMC` |

真机（0.5.51，截图 `build/b3-login/W1-plan.png`）：学分修读进度页「有 83 门课没有建议学期」提示**消失**，
按学期汇总正常分到 2026-2027 → 2028-2029 各学期；同步详情仍为 5 项全部成功、培养方案课程 116。

### 18.1 P11 的一条新路（未完成，需要授权）

仓库已有 `.github/workflows/harmonyos.yml`（`workflow_dispatch` / `workflow_call` / `harmony/**` 分支触发，
ubuntu runner + ErBWs/setup-ohos + CPF Flutter OH 构建未签名 HAP）。若能在 CI 上出包并下载制品，
就能绕开本机沙箱的 native-assets 限制。当前卡点：`gh auth status` 报 token 失效，
且 git 凭证助手没提供可用 token → 需要用户提供一个 GitHub token（或手动 Run workflow 并下载 artifact）。
## 学分拆分的核对结论（2027-01-02 复核）

页面上显示的「必修 177.5 / 选修 59」是**对的**，不是旧数据残留。

按 `课程性质 × 课程类别` 对三个节点的全部 116 行分组求和（浏览器内直连接口）：

| 性质 | 类别 | 门数 | 学分 |
| --- | --- | --- | --- |
| 必修 | 公共课 | 44 | 93.5 |
| 必修 | 实践课 | 17 | 31.0 |
| 必修 | 专业课 | 19 | 46.0 |
| 必修 | （空） | 3 | 7.0 |
| **必修小计** | | **83** | **177.5** |
| 限选 | 实践课 | 10 | 15.0 |
| 限选 | 专业课 | 21 | 41.0 |
| 任选课 | 公共课 | 2 | 3.0 |
| **选修小计** | | **33** | **59.0** |
| 合计 | | 116 | 236.5 |

所以：

- 之前「必修 317」是**两套培养方案叠加**（177.5 + 139.5）造成的，已由跨来源去重修掉；
- 我当时说「真实必修 139.5」是**只统计了 `…zx1wfx` 一个节点**得到的，属于我的口径错误；
- 正确值就是 83 门 / 177.5 学分（占全部 116 门 / 236.5 学分的必修部分）。
