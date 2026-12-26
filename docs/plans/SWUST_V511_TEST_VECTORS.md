# v5.1.1 校本算法测试向量与公式说明

> 基准源码：tag `v5.1.1` 指向提交 `3e6b6799a9a47852af2ff09a5a491781be0240a0`（`v5.1.1^{commit}`，2026-12-21 17:42:23 +0800）。本文所有行号均指该提交，不使用主干后续重构后的行号。
> 用途：为后续 `cn.swust.campus-v2` 声明式插件提供可对拍的公式、边界与期望输出。全部夹具均为合成数据。
> 数值约定：浮点期望按 IEEE 754 double 计算；界面展示字符串按源码中的 `toStringAsFixed` 规则给出。标注“≈”的数值在测试中按 `1e-9` 容差比较。
> 整理日期：2026-12-24。

## 0. 通用数据口径

- 成绩记录 `GradeRecord` 的 `credit`、`score`、`gradePoint` 均可空；`score` 表示百分制数值，`scoreText` 保存“优秀/通过/不及格”等原文，`gradePoint` 是教务原始绩点。见 `lib/data/models.dart:714-758`（v5.1.1）。
- 培养计划课程 `PlanCourse` 的 `inPlan` 区分计划内外，`status == '4'` 判为已修完。见 `lib/data/models.dart:1095-1146`（v5.1.1）。
- 考试记录 `ExamRecord` 的 `examDate` 为本地日期，`startTime`/`endTime` 为 `HH:mm` 文本。见 `lib/data/models.dart:852-927`（v5.1.1）。
- 学期 `Semester.startDate` 是第 1 周周一，`weekOf` 为周次唯一换算入口。见 `lib/data/models.dart:271-313`（v5.1.1）。

## 1. 五分制单科绩点换算与成绩校验

### 1.1 公式与判定

源码位置：

- `GradeRecord.passed`：`lib/data/models.dart:771-780`（v5.1.1）。
- `GradeRecord.effectiveGradePoint`：`lib/data/models.dart:782-806`（v5.1.1）。
- 成绩解释 `explainGradeCalculation`：`lib/ui/grade_analytics.dart:126-149`（v5.1.1）。
- 满绩常量 `kMaxGpa`：`lib/ui/grades_page.dart:24-30`（v5.1.1）。
- 成绩分析面板使用解释文案：`lib/ui/grades_page.dart:417-534`（v5.1.1）。

单科绩点：

1. 若 `gradePoint != null`，直接返回原始值，不做 `0..5` clamp。
2. 若 `gradePoint == null` 且 `score == null`，返回 `0`。
3. 若 `score < 60`，返回 `0`。
4. 若 `score >= 60`，返回 `clamp(score / 10 - 5, 0, 5)`。等价于官方公式 `(score - 60) / 10 + 1`。

通过判定 `passed`：

- `score != null` 时只看 `score >= 60`，忽略 `scoreText`。
- `score == null` 时，文本含“不及格/未通过/不合格”为未通过；含“及格/通过/合格”为通过；含“优秀/良好/中等/A/B/C”为通过。

成绩解释与排除规则：

1. `credit == null` 或 `credit <= 0`：排除，文案固定为“学分为零或缺失，不计入学分加权统计”。
2. `score == null && gradePoint == null`：排除，文案固定为“成绩为文字状态，且没有教务绩点，不计入数值绩点”。
3. 有原始 `gradePoint`：采用“采用教务系统提供的原始绩点”。
4. 无原始绩点且 `score < 60`：采用“成绩低于 60，按学校五分制公式计为 0”。
5. 无原始绩点且 `score >= 60`：采用“按学校五分制公式“成绩 / 10 - 5”换算”。
6. 计入时文案末尾追加“；按 `<credit>` 学分加权”，`weight = effectiveGradePoint × credit`。

### 1.2 测试向量

| 编号 | 输入 | 期望输出 |
| --- | --- | --- |
| 1-1 | `credit=3, score=100, gradePoint=null` | `effectiveGradePoint=5.0`，`passed=true`，解释为“按学校五分制公式“成绩 / 10 - 5”换算；按 3.0 学分加权”，`weight=15.0` |
| 1-2 | `credit=1, score=60, gradePoint=null` | `effectiveGradePoint=1.0`，`passed=true`，解释为“按学校五分制公式“成绩 / 10 - 5”换算；按 1.0 学分加权”，`weight=1.0` |
| 1-3 | `credit=3, score=59.9, gradePoint=null` | `effectiveGradePoint=0.0`，`passed=false`，解释为“成绩低于 60，按学校五分制公式计为 0；按 3.0 学分加权”，`weight=0.0` |
| 1-4 | `credit=2, score=0, gradePoint=null` | `effectiveGradePoint=0.0`，`passed=false` |
| 1-5 | `credit=2, score=null, scoreText='优秀', gradePoint=null` | `effectiveGradePoint=0.0`，`passed=true`，`explainGradeCalculation.included=false`，文案为“成绩为文字状态，且没有教务绩点，不计入数值绩点” |
| 1-6 | `credit=3, score=98, gradePoint=4.8` | `effectiveGradePoint=4.8`，`passed=true`，解释为“采用教务系统提供的原始绩点；按 3.0 学分加权”，`weight≈14.4` |
| 1-7 | `credit=3, score=85.5, gradePoint=null` | `effectiveGradePoint=3.55`，`passed=true` |
| 1-8 | `credit=0, score=90, gradePoint=null` | `effectiveGradePoint=4.0`，`passed=true`，`explainGradeCalculation.included=false`，文案为“学分为零或缺失，不计入学分加权统计” |
| 1-9 | `credit=3, score=null, scoreText='通过', gradePoint=null` | `passed=true`，`explainGradeCalculation.included=false`，文案为“成绩为文字状态，且没有教务绩点，不计入数值绩点” |
| 1-10 | `credit=3, score=80, gradePoint=3.3` | `explainGradeCalculation.included=true`，`weight≈9.9`，文案为“采用教务系统提供的原始绩点；按 3.0 学分加权” |
| 1-11 | `credit=2, score=60, gradePoint=null` | `explainGradeCalculation.included=true`，`weight=2.0`，文案为“按学校五分制公式“成绩 / 10 - 5”换算；按 2.0 学分加权” |
| 1-12 | `credit=3, score=59.9, gradePoint=null` | `explainGradeCalculation.included=true`，`weight=0.0`，文案为“成绩低于 60，按学校五分制公式计为 0；按 3.0 学分加权” |

边界说明：

- 原生 `gradePoint` 原样返回，源码未对其做 `0..5` 范围校验。若上游给出越界绩点，`effectiveGradePoint` 保留上游值。
- `scoreText` 在 `score != null` 时不参与 `passed` 判定；例如 `score=59.9, scoreText='优秀'` 仍为未通过。
- 满绩展示值来自 `kMaxGpa = 5.0`，仅影响界面显示。

### 1.3 与当前主干 v2 的差异提示（2026-12-27 复核）

- 当前主干 `lib/data/models_academic.dart:93-99` 的 `effectiveGradePoint` 与 v5.1.1 一致；`lib/plugins/runtime/grade_metrics.dart:20-28` 的 `effectiveGradePointOf` 是同一公式的 Map 版本。
- 逐条解释文案由 `lib/plugins/runtime/grade_metrics.dart:121-160` 的 `explainGradeCalculationOf` 提供，经 `grade_analysis` 的 `explanations` 输出，四类文案与 v5.1.1 相同；预计分数的五分制换算在 `gpa_projection`（`lib/plugins/runtime/declarative_flow.dart:520-569`）。
- 当前 `lib/plugins/runtime/plugin_data_snapshot.dart` 的 `_grade` 输出 `score`、`scoreText`、`credit`、`gradePoint`、`courseType`、`nature`、`passed`，可用于复现本节规则。

## 2. 平均学分绩点 GPA、加权平均分与必修绩点

### 2.1 公式与计算口径

源码位置：

- 学期统计 `Repository.statsOf`：`lib/data/repository.dart:502-544`（v5.1.1）。
- 必修统计 `Repository._requiredStats`：`lib/data/repository.dart:546-564`（v5.1.1）。
- 累计统计 `Repository.cumulativeStats`：`lib/data/repository.dart:566-599`（v5.1.1）。
- 查询入口 `statsFor`：`lib/ui/state/grade_exam_queries.dart:38-44`（v5.1.1）。
- 成绩页取数与展示：`lib/ui/grades_page.dart:171-172`、`lib/ui/grades_page.dart:755-852`（v5.1.1）。

对统计范围 `G`（传入某个学期过滤后的成绩，累计统计传入全部成绩）：

1. `totalCredit = Σ (credit ?? 0)`，所有记录都累加，包含文字成绩、零学分和不及格记录。
2. `earnedCredit = Σ credit`，仅对 `passed == true` 的记录累加。
3. 平均学分绩点：
   - 取 `effectiveGradePoint > 0` 的记录，`P = Σ (effectiveGradePoint × credit)`，`D = Σ credit`。
   - `gpa = D > 0 ? P / D : 0.0`。
   - 绩点为 0 的挂科记录、文字成绩且无教务绩点的记录不进入 GPA 分母。
   - 源码在 GPA 循环中未额外检查 `credit > 0`；零学分且绩点为正的记录对 `P` 和 `D` 的贡献都为 0。非正学分属于异常输入，源码按原值参与算术。
4. 加权平均分：
   - 仅取 `score != null && credit > 0` 的记录，`S = Σ (score × credit)`，`C = Σ credit`。
   - `weightedAverage = C > 0 ? S / C : 0.0`。
   - 数值不及格成绩参与加权平均分；文字成绩和零学分记录排除。
5. 必修绩点：
   - 判定字段为 `'${courseType ?? ''}${nature ?? ''}'` 包含“必修”。
   - 仅取 `credit > 0 && effectiveGradePoint > 0` 的必修记录，`RP = Σ (effectiveGradePoint × credit)`，`RC = Σ credit`。
   - `requiredGpa = RC > 0 ? RP / RC : 0.0`，`requiredCredit = RC`。
   - 必修挂科记录（有效绩点 0）不进入必修绩点分母，`requiredCredit` 只汇总参与必修绩点计算的学分。

界面展示：

- 平均学分绩点显示 `stats.gpa.toStringAsFixed(2)`，后缀 `/ 5.0`（`lib/ui/grades_page.dart:783-805`）。
- `requiredCredit > 0` 时才显示必修绩点，保留 2 位小数（`lib/ui/grades_page.dart:838-845`）。
- 加权平均分大于 0 时保留 1 位小数，否则显示 `--`（`lib/ui/grades_page.dart:846-851`）。

### 2.2 测试向量

下表中每门课写作：`类型/学分/分数/原始绩点/文本`；`null` 表示空值。

| 编号 | 输入 `G` | totalCredit | earnedCredit | gpa | weightedAverage | requiredGpa (requiredCredit) | failedCount |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 2-1 | 必修/3/90/null/null；选修/2/80/null/null；必修/1/50/null/null；选修/2/null/null/“通过”；选修/0/100/null/null；必修/2/70/3.3/null | 10 | 9 | ≈3.514285714（显示 3.51） | 77.5 | 3.72 (5) | 1 |
| 2-2 | 必修/1/59.9/null/null | 1 | 0 | 0.0 | 59.9 | 0.0 (0) | 1 |
| 2-3 | 必修/2/null/null/“优秀”；选修/0/100/null/null | 2 | 2 | 0.0 | 0.0 | 0.0 (0) | 0 |
| 2-4 | 必修/2/60/null/null；必修/3/100/null/null | 5 | 5 | 3.4 | 84.0 | 3.4 (5) | 0 |
| 2-5 | 必修/3/85/0/null | 3 | 3 | 0.0 | 85.0 | 0.0 (0) | 0 |
| 2-6 | 学期 `s1`：2 学分 90 分；学期 `s2`：2 学分 70 分 | 累计 4 | 累计 4 | 累计 3.0；`s1` 4.0；`s2` 2.0 | 累计 80.0；`s1` 90.0；`s2` 70.0 | 0.0 (0) | 0 |

向量说明：

- 2-1 中 `a` 的绩点为 4.0，`b` 为 3.0，`c` 为 0，`d` 无绩点，`e` 学分 0，`f` 使用原始 3.3。GPA 分子为 `4×3 + 3×2 + 3.3×2 = 24.6`，分母为 `3 + 2 + 2 = 7`；加权平均分子为 `90×3 + 80×2 + 50×1 + 70×2 = 620`，分母为 `8`；必修绩点分子为 `4×3 + 3.3×2 = 18.6`，分母为 `5`。
- 2-5 表明原始 `gradePoint=0` 优先于 85 分换算；80 分以上仍可通过，但 GPA 与必修绩点都排除该记录。
- 2-6 中累计 GPA 为 `(4×2 + 2×2) / 4 = 3.0`。

### 2.3 与当前主干 v2 的差异提示（2026-12-27 复核）

- `lib/data/repository.dart:276-364` 的 `statsOf`、`_requiredStats`、`cumulativeStats` 与 v5.1.1 逐行等价，GPA、加权平均分、必修绩点与 `requiredCredit` 无需改动。
- `lib/plugins/runtime/grade_metrics.dart:50-118` 的 `grade_stats` 输出同一口径的 `gpa`、`weightedAverage`、`requiredGpa`、`requiredCredit`；`computeGradeAnalysis`（`:239`）的分布与学期趋势同 v5.1.1 `grade_analytics.dart`，并已输出 `recentComparison` 与前 5 条 `explanations`。
- `lib/plugins/runtime/plugin_data_snapshot.dart` 的 `requiredGpa` 原先自带一份实现，存在三处偏差：只读显式 `gradePoint`（不回退有效绩点）、只检查 `courseType`（未拼接 `nature`）、`gradePoint == 0` 仍计入分母。现已改为复用 `computeGradeStats`，与 `grade_stats` 同源。反例：必修 3 学分 85 分（无原始绩点）+ 必修 2 学分 90 分（`nature` 为必修）+ 必修 4 学分 50 分（原始绩点 0），v5.1.1 必修绩点为 `(3.5×3 + 4.0×2) / 5 = 3.70`，旧快照实现给 `0.00`。
- 分布文本 `bucket90Text`..`bucketFailText` 与 `numericGradeCount` 原先未做范围校验（>100 落 90–100、<0 落 0–59）。现统一走 `gradeDistributionCounts`（`lib/plugins/runtime/grade_metrics.dart:199-236`），越界与缺失分数计入新增字段 `bucketNonNumericText`，与 v5.1.1 的「非数值成绩」桶一致。
- `plugin_data_snapshot.dart` 的 `gpa`、`weightedAverage`、`totalCredit`、`earnedCredit`、`failedCount` 仍直接取 `Repository` 统计，与 v5.1.1 主统计口径一致；插件自行重算 GPA 时需沿用本节「排除有效绩点 0」的规则。
- 回归证据：`test/plugin_data_snapshot_test.dart` 的「requiredGpa 按 v5.1.1 口径」「分布桶把越界分数与文字成绩算作非数值」两条用例，`test/grade_metrics_test.dart` 的「gradeDistributionCounts 与 v5.1.1 分桶边界一致」用例。
- 旧文档提到的 `lib/plugins/modules/swust_legacy/*`（`grade_analytics.dart`、`swust_agent_actions.dart`）已从主干移除，不再作为口径依据。

## 3. 目标绩点试算 GpaSimulation

### 3.1 公式、边界与文案

源码位置：

- `GpaSimulation` 数据类：`lib/ui/grade_analytics.dart:36-52`（v5.1.1）。
- `simulateGpa`：`lib/ui/grade_analytics.dart:151-198`（v5.1.1）。
- 试算弹窗与输入校验：`lib/ui/grades_page.dart:548-644`（v5.1.1）。

输入为 `grades`、目标绩点 `t`、预计课程学分 `c`、预计分数 `s`。

参数校验：

- 当 `t < 0 || t > 5 || c <= 0 || s < 0 || s > 100` 时抛出 `ArgumentError('成绩模拟参数超出有效范围')`。
- 源码未显式拦截 `NaN`/`Infinity`；当前 v2 `gpa_projection` 额外拦截非有限数。

计算步骤：

1. 有效成绩集合 `I`：`credit > 0 && (score != null || gradePoint != null)`。挂科记录（有效绩点 0）仍属于 `I`。
2. `C = Σ_{g∈I} credit`，`P = Σ_{g∈I} (effectiveGradePoint × credit)`，`N = |I|`。
3. `currentGpa = C == 0 ? 0.0 : P / C`。
4. 预计单科绩点 `g_p = s < 60 ? 0.0 : clamp(s / 10 - 5, 0, 5)`。
5. `projectedGpa = (P + g_p × c) / (C + c)`。
6. 所需单科绩点 `required = (t × (C + c) - P) / c`。
7. `reachable = required <= 5`。
8. `requiredScore`：
   - `!reachable`：`null`；
   - `required <= 0`：`0.0`；
   - `0 < required < 1`：`60.0`（低于 60 分的课程绩点为 0，最低可用通过分为 60）；
   - `required >= 1`：`clamp((required + 5) × 10, 0, 100)`；
   - `required == 5` 时 `requiredScore = 100.0` 且可达；`required > 5` 时不可达。

弹窗文案：

- 默认输入：目标绩点 `3.50`、预计学分 `3`、预计分数 `85`（`grades_page.dart:552-554`）。
- 非数字输入：`请输入有效数字`（`grades_page.dart:608-616`）。
- 范围异常捕获 `ArgumentError`：`请检查目标绩点、课程学分和预计分数范围`（`grades_page.dart:628-632`）。
- 结果标题：`试算后绩点 <projectedGpa.toStringAsFixed(2)>`（`grades_page.dart:591`）。
- 可达时：`达到目标约需 <requiredScore.toStringAsFixed(1)> 分（按当前<N>门有效成绩计算）`（`grades_page.dart:593-594`）。
- 不可达时：`按输入学分计算，目标超过五分制上限`（`grades_page.dart:595`）。

### 3.2 测试向量

表中 `grades` 每项写作 `学分/分数/原始绩点`；`null` 表示无原始绩点。

| 编号 | grades | 输入 `(t, c, s)` | currentGpa | N | projectedGpa | required | reachable | requiredScore |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 3-1 | 3/80/null | (3.5, 3, 90) | 3.0 | 1 | 3.5 | 4.0 | true | 90.0 |
| 3-2 | 3/80/null | (4.5, 1, 100) | 3.0 | 1 | 3.5 | 9.0 | false | null |
| 3-3 | 空列表 | (3.0, 2, 70) | 0.0 | 0 | 2.0 | 3.0 | true | 80.0 |
| 3-4 | 5/100/null | (3.0, 2, 50) | 5.0 | 1 | ≈3.571428571（显示 3.57） | -2.0 | true | 0.0 |
| 3-5 | 空列表 | (0.25, 2, 60) | 0.0 | 0 | 1.0 | 0.25 | true | 60.0 |
| 3-6 | 空列表 | (1.0, 1, 60) | 0.0 | 0 | 1.0 | 1.0 | true | 60.0 |
| 3-7 | 空列表 | (5.0, 1, 100) | 0.0 | 0 | 5.0 | 5.0 | true | 100.0 |
| 3-8 | 3/59.9/null | (2.0, 1, 80) | 0.0 | 1 | 0.75 | 8.0 | false | null |
| 3-9 | 空列表 | (0.0, 1, 59.9) | 0.0 | 0 | 0.0 | 0.0 | true | 0.0 |
| 3-10 | 空列表 | (0.0, 1, 60) | 0.0 | 0 | 1.0 | 0.0 | true | 0.0 |

异常向量：

| 编号 | 输入 `(t, c, s)` | 期望 |
| --- | --- | --- |
| 3-11 | (3.0, 0, 70) | 抛出 `ArgumentError('成绩模拟参数超出有效范围')` |
| 3-12 | (-0.1, 2, 70) | 抛出同一异常 |
| 3-13 | (5.1, 2, 70) | 抛出同一异常 |
| 3-14 | (3.0, 2, -0.1) | 抛出同一异常 |
| 3-15 | (3.0, 2, 100.1) | 抛出同一异常 |

边界说明：

- 3-4 的 `required <= 0` 分支返回 0 分；目标已低于当前累计绩点，预计分数取 0 仍可达。
- 3-5 的 `required=0.25` 落在 `(0, 1)`，即使只需 0.25 绩点，源码也返回 60 分，因为 60 分以下绩点为 0。
- 3-8 表明 `simulateGpa` 会把挂科记录计入 `C` 与 `N`，这一点与第 2 节 `Repository.statsOf` 的 GPA 分母不同。

### 3.3 与当前主干 v2 的差异提示

- v5.1.1 `simulateGpa` 接收成绩列表并自行计算 `currentGpa`、`C`、`P`、`N`。
- 当前运行时 `gpa_projection`（`lib/plugins/runtime/declarative_flow.dart:349-398`，解析见 `declarative_flow_parse_part.dart:372-396`）改为接收外部变量 `currentGpa`、`currentCredits`，并按 `points = currentGpa × currentCredits` 反推总学分绩点；同时额外校验 `currentGpa ∈ [0,5]`、`currentCredits >= 0`，并拒绝 `NaN`/`Infinity`。
- 当前运行时输出为字符串：
  - `projectedGpa`：`toStringAsFixed(2)`；
  - `requiredScore`：不可达输出 `不可达`，可达输出 `toStringAsFixed(1)`；
  - `reachable`：当前工作区版本输出 `可达` / `不可达`（`declarative_flow.dart:398`，测试见 `test/gpa_projection_flow_test.dart:133-160`）。
- 异常类型与文案不同：v5.1.1 抛 `ArgumentError`，当前运行时抛 `PluginFailure('FLOW_INPUT_INVALID', ...)`；v5.1.1 弹窗的两条中文错误文案需由插件视图层复现。
- 关键口径风险：`plugin_data_snapshot.dart:56-58` 提供的是 `stats.gpa` 与 `stats.totalCredit`。`stats.gpa` 排除了有效绩点 0 的记录，`stats.totalCredit` 却包含所有记录学分，直接传给 `gpa_projection` 无法还原 `P`。
  - 例：2 学分 50 分 + 3 学分 90 分，目标 3.5、预计 1 学分 90 分。
  - v5.1.1 `simulateGpa`：`C=5, P=12, currentGpa=2.4`，`projectedGpa=16/6≈2.67`，`required=9`，不可达。
  - 使用快照输入 `gpa=4.0`、`totalCredit=5`：`gpa_projection` 得 `points=20`、`projectedGpa=4.00`、`required=1`、输出 `60.0`、`可达`。
- 插件实现 `gpa_projection` 时，应传入由有效成绩集合重算的 `C`、`P`（可用 `currentGpa=P/C` 且 `currentCredits=C`），不要直接使用 `stats.totalCredit`。

## 4. 成绩分析统计：分布分桶与学期趋势

### 4.1 分桶与趋势规则

源码位置：

- 分数分布 `gradeDistribution`：`lib/ui/grade_analytics.dart:54-84`（v5.1.1）。
- 学期趋势 `semesterGradeTrend`：`lib/ui/grade_analytics.dart:86-124`（v5.1.1）。
- 成绩分析面板调用：`lib/ui/grades_page.dart:417-534`（v5.1.1）。

分布分桶：

1. 固定输出 6 项，顺序为 `90–100`、`80–89`、`70–79`、`60–69`、`0–59`、`非数值成绩`。
2. 数值区间为左闭右开；最高桶额外包含 100：
   - `[90, 100]` 进入 `90–100`；
   - `[80, 90)` 进入 `80–89`；
   - `[70, 80)` 进入 `70–79`；
   - `[60, 70)` 进入 `60–69`；
   - `[0, 60)` 进入 `0–59`。
3. `score == null`、`score < 0`、`score > 100` 全部计入 `非数值成绩`；非法数值也归入该桶。
4. 分布使用当前筛选后的成绩列表 `filteredGrades`；学期趋势使用全部成绩 `allGrades`（`grades_page.dart:431-436`）。

学期趋势：

1. 先按 `semesterId` 分组。
2. 组内有效记录：`(credit ?? 0) > 0 && (score != null || gradePoint != null)`。文字成绩且无教务绩点、零学分或缺失学分记录排除。
3. 若有效记录学分合计为 0，该学期跳过，不输出摘要。
4. `count` 为有效记录条数，`credit` 为有效记录学分合计。
5. `gpa = Σ(effectiveGradePoint × credit) / Σ credit`；与第 2 节统计卡不同，这里包含挂科记录（有效绩点 0 仍计入分母）。
6. `weightedAverage` 只对有效记录中 `score != null` 的行计算，分母为这些行的学分合计；若该分母为 0 则输出 0。
7. 结果按 `semesterId` 字符串升序排序。

### 4.2 测试向量

分布向量：

| 编号 | 输入分数列表 | 期望计数 `[90–100, 80–89, 70–79, 60–69, 0–59, 非数值成绩]` |
| --- | --- | --- |
| 4-1 | `[100, 90, 89.5, 60, 59.9, 0, -1, 101, null]` | `[2, 1, 0, 1, 2, 3]` |
| 4-2 | `[59.99, 60, 89.99, 90, 100]` | `[2, 1, 0, 1, 1, 0]` |
| 4-3 | `[-0.01, 100.01, null]` | `[0, 0, 0, 0, 0, 3]` |
| 4-4 | 空列表 | `[0, 0, 0, 0, 0, 0]` |

趋势向量：

| 编号 | 输入成绩 | 期望学期摘要 |
| --- | --- | --- |
| 4-5 | `2026-1`：90 分/3 学分；60 分/1 学分；文字“通过”/3 学分；100 分/0 学分。`2026-2`：100 分/0 学分 | 仅输出 `2026-1`：`count=2, credit=4, gpa=3.25, weightedAverage=82.5`；`2026-2` 因有效学分 0 被跳过 |
| 4-6 | `2026-1`：50 分/2 学分；90 分/3 学分 | `count=2, credit=5, gpa=2.4, weightedAverage=74.0` |
| 4-7 | `2026-1`：无分数/原始绩点 3.0/3 学分；80 分/1 学分 | `count=2, credit=4, gpa=3.0, weightedAverage=80.0` |
| 4-8 | `2026-1`：70 分/原始绩点 4.5/2 学分 | `count=1, credit=2, gpa=4.5, weightedAverage=70.0` |
| 4-9 | 输入顺序先 `2026-2027-2`（80 分/1 学分），后 `2025-2026-1`（80 分/1 学分） | 输出顺序为 `2025-2026-1`、`2026-2027-2`；每项 `count=1, credit=1, gpa=3.0, weightedAverage=80.0` |

### 4.3 与当前主干 v2 的差异提示

- 当前 `lib/plugins/modules/swust_legacy/grade_analytics.dart` 与 v5.1.1 的分布、趋势实现及 `lib/plugins/modules/swust_legacy/swust_agent_actions.dart:83-124` 的调用口径一致。
- 当前 `lib/plugins/runtime/plugin_data_snapshot.dart:19-34` 的预计算分桶与 v5.1.1 不同：
  - 它只判断 `score != null`，`score < 0` 落入 `<60` 桶，`score > 100` 落入 `90–100` 桶；
  - 快照没有“非数值成绩”字段；
  - `numericGradeCount` 统计所有非空 `score`，包含越界数值。
  - 对向量 4-1，v5.1.1 非数值桶为 3；快照会把 `-1` 计入低谷、把 `101` 计入高分段。
- 当前快照没有预计算趋势，插件需要用 `grades` 原始列表按本节公式复算。

## 5. 学分修读进度、计划外课程与通识选修

### 5.1 修读状态与学分汇总

源码位置：

- `PlanCourse.completed`：`lib/data/models.dart:1143-1146`（v5.1.1）。
- 修读状态 `StudyStatus`：`lib/ui/credit_model.dart:23-43`（v5.1.1）。
- `GeneralRequirementStatus`：`lib/ui/credit_model.dart:45-104`（v5.1.1）。
- 学期分组：`lib/ui/credit_model.dart:114-154`（v5.1.1）。
- 学分总览 `CreditSummary`：`lib/ui/credit_model.dart:156-230`（v5.1.1）。
- 学分页调用：`lib/ui/credit_page.dart:119-152`、`lib/ui/credit_page.dart:510-566`（v5.1.1）。
- 通识要求定义：`lib/school/swust_school.dart:68-88`、`lib/school/school.dart:177-210`（v5.1.1）。

分类与判定：

1. `completed` 当且仅当 `PlanCourse.status == '4'`。
2. `StudyStatus.of`：
   - `completed` 优先返回 `completed`；
   - 非 completed 且 `status == '1'` 返回 `ongoing`；
   - 其余（`'3'`、空值、其他值）返回 `pending`。
3. 源码注释存在冲突：`lib/data/models.dart:1091` 注释把 `1` 和 `3` 都写成未修，`lib/ui/credit_model.dart:39-40` 注释和实际代码把 `1` 当作已选未出成绩。本文按实际代码 `1 => ongoing` 记录；教务 `XDZT` 服务端原始含义待核实。

`CreditSummary.from` 公式：

- `planOnly = courses.where((c) => c.inPlan)`。
- 学分取值 `creditOf(c) = c.credit ?? c.planCredit ?? 0.0`（源码里 `sum` 使用该顺序）。
- `earned = Σ creditOf(c)`，范围为全部课程中的 `completed`（包含计划外）。
- `ongoing = Σ creditOf(c)`，范围为计划内且 `status == '1'`。
- `pending = Σ creditOf(c)`，范围为计划内且 `pending`；计划外未修不进入该值。
- `requiredTotal = Σ creditOf(c)`，范围为全部 `planOnly`；包含已修、在修、未修。
- `isRequired(c) = (c.courseType ?? '').contains('必修')`。
- `planCompleted = planOnly.where(completed)`：
  - `requiredEarned = Σ creditOf(c)`，其中 `isRequired(c)`；
  - `electiveEarned = Σ creditOf(c)`，其中 `!isRequired(c)`，空 `courseType` 也归入选修。
- `electiveTotal = Σ creditOf(c)`，范围为 `planOnly` 且 `!isRequired(c)`。
- `planEarned = requiredEarned + electiveEarned`，只含计划内已修。
- `remaining = max(requiredTotal - planEarned, 0)`。
- `ratio = requiredTotal > 0 ? clamp(planEarned / requiredTotal, 0, 1) : 0.0`。
- 计划外已修记录进入 `earned`，不进入 `planEarned`，不减少 `remaining`，不提高 `ratio`。

通识选修判定：

1. 校级要求共三项（`swust_school.dart:68-88`）：
   - 国家安全教育 1 学分，匹配词 `['国家安全']`；
   - 美育通识课 2 学分，匹配词 `['美育', '艺术', '音乐', '美术', '鉴赏', '书画', '舞蹈', '戏剧']`；
   - 其他任选通识课 2 学分，匹配词 `['通识']`。
2. `GeneralRequirement.matches`：拼接 `"$courseName ${category ?? ''}"`，对非空匹配词做子串 `contains`（`lib/school/school.dart:203-209`）。
3. `GeneralRequirementStatus.from`：只遍历 `completed` 课程，不检查 `inPlan`；命中后累加 `credit ?? planCredit ?? 0`（`credit_model.dart:88-103`）。
4. `satisfied = earned >= required`；`remaining = max(required - earned, 0)`。
5. 源码没有实现“其他任选通识排除前两项”的去重逻辑，也没有在课程名与类别之外增加类别互斥。同一门课可能同时命中多项；例如课程名含“国家安全”且类别含“通识”时，会同时计入国家安全教育与其他任选通识课。此行为按实际代码记录，是否属于业务缺陷待核实。

学期分组：

- 分组键取 `semesterName ?? '未安排学期'`，未使用 `suggestedSemester`。
- 排序时 `未安排学期` 固定放最后，其余按学期字符串倒序。
- `SemesterGroup.credit` 使用 `credit ?? planCredit ?? 0`；`completedCredit` 使用 `credit ?? 0`，不回退 `planCredit`。
- 空分组的 `allCompleted` 在 Dart `every` 语义下返回 `true`；正常分组列表不产生空组。

### 5.2 测试向量

学分总览向量：

| 编号 | 输入课程 | earned | ongoing | pending | requiredTotal | requiredEarned | electiveEarned | electiveTotal | planEarned | remaining | ratio |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 5-1 | 计划内/必修/4/credit=3；计划内/限选/4/credit=2；计划内/必修/1/credit=4；计划内/任选/3/credit=2；计划外/必修/4/credit=3；计划内/必修/null/credit=null/planCredit=1 | 8 | 4 | 3 | 12 | 3 | 2 | 4 | 5 | 7 | ≈0.416666667 |
| 5-2 | 计划内/必修/4/credit=null/planCredit=2；计划内/必修/4/credit=null/planCredit=null；计划外/必修/4/credit=4 | 6 | 0 | 0 | 2 | 2 | 0 | 0 | 2 | 0 | 1.0 |
| 5-3 | 仅计划外/必修/4/credit=5 | 5 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0.0 |
| 5-4 | 计划内/必修：status=4/credit=2；status=1/credit=3；status=3/credit=1；status=null/credit=4；status=2/credit=2 | 2 | 3 | 7 | 12 | 2 | 0 | 0 | 2 | 10 | ≈0.166666667 |
| 5-5 | 计划内/必修/4/credit=2；计划内/选修/4/credit=1；计划外/选修/4/credit=4 | 7 | 0 | 0 | 3 | 2 | 1 | 1 | 3 | 0 | 1.0 |

通识要求向量（按三项顺序输出 `国家安全 / 美育 / 其他通识`）：

| 编号 | 输入课程 | 期望命中与学分 |
| --- | --- | --- |
| 5-6 | 课程名“国家安全教育”，类别“通识必修”，status=4，credit=1 | 国家安全：`earned=1, satisfied=true`；美育：`0, false`；其他通识：`earned=1, satisfied=false, remaining=1`（因类别含“通识”同时命中） |
| 5-7 | 课程名“艺术鉴赏”，类别=null，status=4，credit=2 | 国家安全：0；美育：`earned=2, satisfied=true`；其他通识：0（匹配词“通识”未出现） |
| 5-8 | 课程名“美育通识课”，类别=null，status=4，credit=2 | 国家安全：0；美育：`earned=2, satisfied=true`；其他通识：`earned=2, satisfied=true`（课程名同时含“美育”和“通识”） |
| 5-9 | 两门 `inPlan=false` 的已完成课程“通识任选A”“通识任选B”，各 credit=1，类别=null | 国家安全：0；美育：0；其他通识：`earned=2, satisfied=true`（不检查 `inPlan`） |
| 5-10 | 课程名“国家安全教育”，类别=null，status=1，credit=1 | 三项均 `earned=0`，均未满足（在修课程不统计） |
| 5-11 | 课程名“国家安全教育”，类别=null，status=4，credit=null，planCredit=1 | 国家安全：`earned=1, satisfied=true`；其余两项 `earned=0` |

学期分组向量：

| 编号 | 输入 | 期望 |
| --- | --- | --- |
| 5-12 | 四门课 semesterName 依次为 `2025-2026-2`、`2026-2027-1`、`null`、`null` | 分组顺序为 `2026-2027-1`、`2025-2026-2`、`未安排学期`；三个组的课程数依次为 1、1、2 |
| 5-13 | 同一组：已完成 credit=3；已完成 credit=null/planCredit=2 | `credit=5`，`completedCredit=3`，`count=2`，`allCompleted=true` |

### 5.3 与当前主干 v2 的差异提示

- 当前 `lib/plugins/modules/swust_legacy/credit_model.dart` 与 v5.1.1 行为一致；通识要求迁到 `swust_general_requirements.dart:25-44`，三项匹配词相同。
- 当前 `swust.credit_summary`（`swust_agent_actions.dart:125-154`）直接复用该 `CreditSummary` 与通识要求，输出口径与 v5.1.1 一致。
- 当前外部插件快照 `plugin_data_snapshot.dart:70-79` 使用 `AppState` getter，和 `CreditSummary` 存在差异（`lib/ui/state/app_state_academic_getters_part.dart:20-70`）：
  - `earnedCredit` 只取 `credit ?? 0`，不回退 `planCredit`，且包含计划外已修；
  - `planTotalCredit` 先取 `planCredit`，与 `CreditSummary` 的 `credit ?? planCredit` 回退顺序不同；
  - `remainingCredit = planTotalCredit - earnedCredit`，计划外已修会减少差额；v5.1.1 的 `remaining` 基于 `planEarned`，计划外已修不减少差额；
  - `creditRate` 分子使用全部已修 `earnedCredit`；v5.1.1 的 `ratio` 分子使用计划内已修 `planEarned`；
  - `earnedRequiredCredit` / `earnedElectiveCredit` 未过滤 `inPlan`，选修统计还要求 `courseType` 非空；v5.1.1 的选修已修基于计划内完成课程，空 `courseType` 归属选修；
  - 快照未提供 `ongoing`、`pending`、`requiredEarned`、`electiveEarned`、`electiveTotal` 与通识要求达成结果，插件需要从 `planCourses` 复算或扩展快照。

## 6. 考试状态、倒计时、自然日差与周次

### 6.1 状态、排序、倒计时与周次公式

源码位置：

- 时间解析与 `phaseAt`：`lib/data/models.dart:898-927`（v5.1.1）。
- 学期周次 `Semester.weekOf`：`lib/data/models.dart:292-313`（v5.1.1）。
- 当前周/范围内周/所属学期：`lib/data/repository.dart:619-660`（v5.1.1）。
- 最近考试 `nearestUpcomingExam`：`lib/ui/exams_page.dart:20-25`（v5.1.1）。
- 分组与排序：`lib/ui/exams_page.dart:247-269`（v5.1.1）。
- 未来 21 天筛选：`lib/ui/state/grade_exam_queries.dart:113-125`（v5.1.1）。
- 下次考试倒计时：`lib/ui/exams_page.dart:455-461`（v5.1.1）。
- 卡片自然日差与角标：`lib/ui/exams_page.dart:584-610`、`lib/ui/exams_page.dart:733-746`（v5.1.1）。
- 考试卡片周次：`lib/ui/exams_page.dart:405-408`、`lib/ui/exams_page.dart:654-666`（v5.1.1）。

时间解析：

1. 时间文本匹配 `^(\d{1,2}):(\d{2})(?::\d{2})?$`，允许 1 位或 2 位小时，秒可省略；小时 `<=23`，分钟 `<=59`。
2. `examDate == null` 或匹配失败或越界时，`startsAt`/`endsAt` 为 `null`。
3. 生成的 `DateTime` 使用 `examDate` 的年月日与解析出的时分。

状态判定 `phaseAt(now)` 按以下顺序：

1. `examDate == null`：`pending`。
2. `examDate` 的日期早于 `now` 的自然日：`finished`（即使时间缺失）。
3. `startsAt == null`：`pending`。
4. `now < startsAt`：`upcoming`。
5. `endsAt == null || !endsAt.isAfter(startsAt)`：`pending`。
6. `now < endsAt`：`ongoing`；否则 `finished`。

分组与排序：

- 列表按 `ExamPhase.ongoing`、`upcoming`、`pending`、`finished` 分组。
- 组内按 `startsAt ?? examDate` 排序；两者都空时按 `courseName` 升序，空值排在有日期记录之后。
- `finished` 组按上述时间倒序，其余组升序。
- `nearestUpcomingExam` 只在 `phaseAt(now) == upcoming` 的记录中选 `startsAt` 最早的一条；`pending` 与 `ongoing` 均不参与。选中后从“即将开始”组移除，显示在顶部“最近一场考试”卡片。
- `upcomingExamsAt(now)` 的窗口为未来 21 天：`limit = now + 21 days`，要求 `startsAt != null && startsAt.isBefore(limit) && (startsAt.isAfter(now) || phaseAt(now) == ongoing)`。恰好等于 `limit` 或 `now` 的边界按严格比较判断。

倒计时与自然日：

- `nearestUpcomingExam` 卡片倒计时 `_countdown(startsAt, now)`：
  - `start == null`：`时间待确认`；
  - `minutes = start.difference(now).inMinutes`（Dart 截断到整分钟）；
  - `minutes < 60`：`还有 <minutes> 分钟`；
  - `minutes < 1440`：`还有 <minutes ~/ 60> 小时`；
  - 否则按日期零点差：`还有 <自然日差> 天`。
- 普通考试卡片角标 `_daysUntil(target, now)` 只比较本地日期零点，跨零点即加 1 天：
  - 无日期显示紧凑行；
  - `days == 0` 且非进行中：`今天`；
  - `1..3` 天：`N 天后`，并标记 `isSoon=true`；
  - 大于 3 天：`N 天后`；
  - 进行中：`进行中`。

周次：

- `Semester.weekOf(date)`：
  - `base = DateTime.utc(startDate.year, startDate.month, startDate.day)`，`d = DateTime.utc(date.year, date.month, date.day)`；
  - `diff = d.difference(base).inDays`；
  - `diff < 0` 返回 `0`；
  - 否则返回 `(diff + base.weekday - 1) ~/ 7 + 1`。
- `Repository.currentWeek`：
  - 无活动学期返回 `1`；
  - `manualWeek != null && manualWeek > 0` 时返回 `manualWeek.clamp(1, totalWeeks)`；
  - 否则 `weekOf(now)` 小于 1 返回 1，大于 `totalWeeks` 返回 `totalWeeks`。
- `weekOn(sem, now)` 不做 clamp：`weekOf` 在 `1..totalWeeks` 内返回该值，否则返回 `null`。
- `semesterOf(now)` 遍历所有学期，取 `weekOf` 在 `1..totalWeeks` 内的学期；重叠时选 `startDate` 最晚的一个；均不匹配返回 `null`。
- 考试卡片“第 N 周”：
  - 最近考试卡片使用 `semester.weekOf(exam.examDate!)`（`exams_page.dart:405-408`）；
  - 普通考试卡片使用 `semester.weekOf(exam.startsAt ?? exam.examDate)`（`exams_page.dart:599-600`、`654-658`）。
  - 源码未对显示周次做 `1..totalWeeks` clamp；早于开学日会显示第 0 周。

### 6.2 测试向量

状态向量（基准日期 `2026-12-12`，时间 `10:00-11:30`，除特殊说明外均有 `examDate`）：

| 编号 | 输入考试 | `now` | 期望 |
| --- | --- | --- | --- |
| 6-1 | 2026-12-12 10:00-11:30 | 2026-12-12 09:59 | `upcoming` |
| 6-2 | 2026-12-12 10:00-11:30 | 2026-12-12 10:00 | `ongoing` |
| 6-3 | 2026-12-12 10:00-11:30 | 2026-12-12 10:45 | `ongoing` |
| 6-4 | 2026-12-12 10:00-11:30 | 2026-12-12 11:30 | `finished` |
| 6-5 | 2026-12-12，无开始/结束时间 | 2026-12-12 14:00 | `startsAt=null`，`pending` |
| 6-6 | 2026-12-12 09:00 开始，无结束时间 | 2026-12-12 10:00 | `pending` |
| 6-7 | 2026-12-12，startTime=`25:70` | 2026-12-12 10:00 | `startsAt=null`，`pending` |
| 6-8 | 2026-12-11，无开始/结束时间 | 2026-12-12 00:00 | 日期已早于今天，`finished` |
| 6-9 | 2026-12-12 11:00-10:00（结束早于开始） | 2026-12-12 10:30 | `pending` |

最近考试与 21 天窗口向量：

| 编号 | 输入 | 期望 |
| --- | --- | --- |
| 6-10 | `now=2026-12-13 10:00`；later=12-15 09:00；pending=12-14 无时间；ongoing=12-13 09:00-11:00；nearest=12-14 08:00 | `nearestUpcomingExam` 返回 `nearest`；`ongoing` 与 `pending` 被排除 |
| 6-11 | 空列表 | `nearestUpcomingExam` 返回 `null` |
| 6-12 | 仅 `pending` 与 `finished` 记录 | `nearestUpcomingExam` 返回 `null` |
| 6-13 | `now=2026-12-13 10:00`；两场未来考试 12-14 09:00 与 12-14 08:00 | 返回 12-14 08:00 的考试 |
| 6-14 | `now=2026-12-13 10:00`；考试 start=`2027-01-03 10:00`（恰为 `now+21d`） | `upcomingExamsAt` 不包含（`isBefore(limit)` 为 false） |
| 6-15 | `now=2026-12-13 10:00`；考试 start=`2027-01-03 09:59` | `upcomingExamsAt` 包含 |
| 6-16 | `now=2026-12-13 10:00`；进行中考试 12-13 09:00-11:00；待确认考试 12-14 无时间 | 进行中考试包含；待确认考试不包含 |

倒计时与自然日角标向量：

| 编号 | 输入 | 期望 |
| --- | --- | --- |
| 6-17 | `now=2026-12-13 10:00:00`；start=`2026-12-13 10:59:30` | `还有 59 分钟` |
| 6-18 | `now=2026-12-13 10:00:00`；start=`2026-12-13 11:00:00` | `还有 1 小时` |
| 6-19 | `now=2026-12-13 10:00:00`；start=`2026-12-14 09:59:59` | `还有 23 小时` |
| 6-20 | `now=2026-12-13 10:00:00`；start=`2026-12-14 10:00:00` | `还有 1 天` |
| 6-21 | `now=2026-12-13 10:00:00`；start=`2026-12-15 09:00:00` | 零点日期差 2，`还有 2 天` |
| 6-22 | `now=2026-12-13 10:00:00`；start=null | `时间待确认` |
| 6-23 | `now=2026-12-13 13:35`；start=`2026-12-14 10:00` | `_daysUntil=1`，角标 `1 天后`，`isSoon=true` |
| 6-24 | `now=2026-12-13 23:59`；start=`2026-12-14 00:01` | `_daysUntil=1`，角标 `1 天后` |
| 6-25 | `now=2026-12-13 10:00`；start=`2026-12-13 14:00`，非进行中 | `_daysUntil=0`，角标 `今天` |
| 6-26 | `now=2026-12-13 10:00`；start=`2026-12-18 09:00` | `_daysUntil=5`，角标 `5 天后`，`isSoon=false` |
| 6-27 | `now=2026-12-13 10:30`；考试 12-13 09:00-11:00 | 状态 `ongoing`，角标 `进行中` |

周次向量（`startDate=2026-09-07`，周一，`totalWeeks=20`）：

| 编号 | 输入 | 期望 |
| --- | --- | --- |
| 6-28 | `weekOf` 日期依次为 2026-09-06、09-07、09-13、09-14、09-20、09-21 | 结果依次为 `0, 1, 1, 2, 2, 3` |
| 6-29 | `weekOf(2026-12-12)` | `14`（与 9 月 7 日相差 96 天，`96 ~/ 7 + 1 = 14`） |
| 6-30 | `currentWeek`：`now=2026-09-06`；`now=2027-01-25` | 分别返回 `1`（小于 1 压到 1）、`20`（原始周 21 压到 20） |
| 6-31 | `manualWeek=0` 与 `manualWeek=25`，`now=2026-09-14` | 0 被忽略，按日期返回 2；25 被 clamp 到 20 |
| 6-32 | `weekOn`：2026-09-06、2026-09-07、2027-01-25 | 分别返回 `null, 1, null` |
| 6-33 | 两个重叠学期：`startDate=2026-09-07` 与 `startDate=2026-09-14`；查询 2026-10-01；另查询 2027-08-01 | 10-01 选 `startDate=2026-09-14` 的学期；2027-08-01 返回 `null` |

### 6.3 与当前主干 v2 的差异提示

- 当前 `lib/data/models_academic.dart:192-221` 的时间解析与 `phaseAt` 与 v5.1.1 一致。
- 当前 `lib/data/models.dart:258-275` 的 `Semester.weekOf` 与 v5.1.1 公式一致；`lib/data/repository.dart:388-425` 的 `currentWeek`、`weekOn`、`semesterOf` 也一致。
- 当前 `lib/ui/state/grade_exam_queries.dart:113-125` 仍保留“未来 21 天及进行中”筛选。
- 当前声明式运行时没有考试状态分组、最近考试、倒计时或 21 天窗口的通用动作；`swust_records_page.dart:10-23` 只按 `examDate`、`startTime` 排序全部考试，不分组、不计算倒计时。
- 当前 `lib/ui/widgets/exam_detail_sheet.dart:34-37` 仅在 `exam.startsAt != null` 时计算周次；v5.1.1 普通考试卡片在缺少开始时间时会回退到 `examDate` 显示周次（`exams_page.dart:599-600`、`654-658`）。插件复现时需按 v5.1.1 回退。

## 7. 同步范围与合并规则

### 7.1 范围与合并逻辑

源码位置：

- `SyncScope`：`lib/fetch/adapter.dart:13-25`（v5.1.1）。
- `FetchBundle` 字段与合并：`lib/fetch/adapter.dart:112-195`（v5.1.1）。
- `SyncEngine.syncAll` 目标筛选：`lib/sync/sync_engine.dart:426-469`（v5.1.1）。
- `SyncEngine.syncSource` 空结果、学期保护、合并与回滚：`lib/sync/sync_engine.dart:304-386`（v5.1.1）。
- jwglxt 抓取范围：`lib/fetch/jwglxt.dart:121-232`、`lib/fetch/jwglxt.dart:1092-1246`、`lib/fetch/jwglxt.dart:1299-1319`、`lib/fetch/jwglxt.dart:1558-1633`（v5.1.1）。
- aexp 抓取学期：`lib/fetch/aexp.dart:109-126`（v5.1.1）。
- 合并实现 `Repository.merge`：`lib/data/repository.dart:224-455`（v5.1.1）。
- 自动同步范围策略：`lib/ui/state/app_state.dart:2269-2272`、`lib/ui/state/app_state.dart:2315-2347`（v5.1.1）。

同步范围：

1. `SyncScope.includes`：
   - `full`：所有来源类型；
   - `weekly`：仅 `jwglxt` 与 `aexp`；
   - `grades`、`exams`：仅 `jwglxt`。
2. `SyncEngine.syncAll` 只对 `source.enabled && scope.includes(source.kind)` 的来源执行。
3. `AppState.syncAfterLogin` 在 `recommendedFull` 为 true 时选 `full`，否则选 `weekly`。

jwglxt `fetchAll` 的实际数据集（按源码分支）：

| scope | 抓取内容 | 备注 |
| --- | --- | --- |
| `full` | 校历、学籍、培养方案（要求节点 + 计划课程）、枚举学期课表、全部历史成绩、按候选顺序取首个成功响应的考试 | 课表枚举 `_enumerateTerms`；成绩请求 `xnm=''、xqm=''、showCount=300、currentPage=1`，源码未实现后续分页；考试实际尝试当前 `(xnm,xqm)` 与同 `xnm` 下第二次尝试（`xqm=='3'` 时用 `'12'`，其他值用 `'3'`） |
| `weekly` | 当前学期课表、当前学期考试 | 跳过校历、学籍、培养方案和成绩；考试 `currentOnly=true` |
| `grades` | 全部历史成绩 | 直接返回 `_fetchGrades`，无课表/考试/培养方案 |
| `exams` | 当前学期考试 | `currentOnly=true` |

需要特别记录的两处源码注释与实现差异：

- `lib/fetch/jwglxt.dart:1295-1298` 的注释称考试查询 `xnm/xqm` 留空、一次取回所有学期；实际代码 `1309-1319` 使用当前学期，并在 `!currentOnly` 时追加同 `xnm` 下的第二次候选（`xqm=='3'` 用 `'12'`，其他值用 `'3'`），未传空值。
- `lib/fetch/jwglxt.dart:1313` 的注释称回退“上学期”；实际代码在同一个 `xnm` 内追加第二次尝试：`xqm=='3'` 时用 `'12'`，其他值用 `'3'`。服务端如何解释这组参数待核实；测试向量按代码请求组合记录。
- 考试请求按模块候选与学期候选顺序遍历，命中首个 HTTP 2xx 响应后停止，不合并多组响应；若首个成功响应是合法空列表，也不会继续尝试后续候选（`lib/fetch/jwglxt.dart:1324-1354`）。

其他来源：

- `aexp`：`full` 枚举全部学期；非 `full` 只抓 `semester?.id ?? _guessSemesterId()` 对应学期（`aexp.dart:122-126`）。
- `matrix`：`SyncScope.includes` 仅允许 `full`。

同步引擎的合并前处理：

1. `FetchBundle.isEmpty` 检查课程、时段、成绩、考试、培养方案、学籍等，未检查 `semesters`（`lib/fetch/adapter.dart:157-165`）；仅含学期元数据的 bundle 仍被视为空。
2. `bundle.isEmpty && !bundle.confirmedEmpty`：不上报成功，保留上次数据，状态标为 `partial` 并返回失败结果“本次未取到新数据，已保留上次结果”（`sync_engine.dart:304-328`）。
3. `bundle.isEmpty && bundle.confirmedEmpty`：跳过空结果拦截；但 `sync_engine.dart:338-340` 仍以 `bundle.isEmpty ? null : merge(...)` 跳过实际合并，旧数据保持原样，状态可标成功，记录数为 0。
4. 当 `scope != full || source.kind == aexp` 时，从 `bundle.semesters` 删除本地已存在的学期 id，防止轻量抓取或实验教务推算日期覆盖本地校历/用户设置（`sync_engine.dart:330-334`）。
5. 合并前捕获文档快照；保存失败或文档引用切换时恢复快照并使索引失效（`sync_engine.dart:335-374`）。

`Repository.merge(bundle, sourceId: sourceId)` 的清理与覆盖规则：

1. 清理只针对传入的 `sourceId`：
   - `sessions`：删除同来源、`adjustedFrom == null`、学期属于本次 `timetableTerms` 的旧时段；
   - `courses`：仅当学期同时属于 `courseTerms` 与 `timetableTerms`、且 id 不在本次 `courseIds` 时删除旧课程；
   - `grades`：删除同来源、学期属于本次 `gradeTerms`、且 id 不在本次 `gradeIds` 的旧成绩；
   - `exams`：删除同来源、非自定义、学期属于本次 `examTerms` 的旧考试；`isCustom=true` 的考试保留；
   - 未出现在本次结果学期集合中的历史数据与其他来源数据保持不动。
2. `planCourses`、`planRequirements`：本次列表非空时整体 `clear + addAll`；本次为空时保持原列表。
3. `semesters`：按 id 合并；id 不存在则新增；开学日期或 `totalWeeks` 不同则更新，并同步传入 `name`。
4. `courses`：按 id 合并；已存在时逐个字段用非空新值覆盖，`provenance` 取较新时间。
5. `sessions`：按签名 `courseId|weekday|startSlot|endSlot|排序后的weeks` 去重；已存在时覆盖非空 `location`/`teacher` 和较新 `provenance`；调整生成的时段（`adjustedFrom != null`）不参与索引，也不会被本次清理删除。
6. `grades`：按 id 合并；id 相同且新记录 `fetchedAt` 不早于旧记录时覆盖；新记录 `fetchedAt` 为空时按当前时间处理。
7. `exams`：按 id 合并；id 相同直接覆盖，不比较时间。
8. `profile`：字段级合并非空值；学号、专业、年级变化时清空 `pdfPlan` 与 `pdfPlanIssue`。
9. 合并后清理没有任何课程/时段/成绩/考试的“三无”学期；首次同步且 `activeSemesterId` 为空时，选 `startDate` 最晚的学期。

### 7.2 测试向量

| 编号 | 输入 | 期望 |
| --- | --- | --- |
| 7-1 | 启用来源为 `jwglxt`、`aexp`、`matrix`，分别执行 `full`、`weekly`、`grades`、`exams` | 目标来源数量分别为 `3`、`2`、`1`、`1`；`grades`/`exams` 只选 `jwglxt` |
| 7-2 | `jwglxt`，`scope=full` | 返回校历、学籍、培养方案、全部枚举学期课表、全部历史成绩、按考试候选顺序取首个成功响应；若校历解析失败，开学日回退到内置校历或推算值 |
| 7-3 | `jwglxt`，`scope=weekly` | 只含当前学期课表与当前学期考试；成绩、培养方案、学籍、校历为空 |
| 7-4 | `jwglxt`，`scope=grades` | 只含全部历史成绩（以及成绩推导的学期元数据），无课表、考试、培养方案 |
| 7-5 | `jwglxt`，`scope=exams` | 只含当前学期考试，`currentOnly=true`，不执行同 `xnm` 的第二次尝试组合 |
| 7-6 | 本地已有学期 `2026-2027-1`（开学 2026-09-07，20 周）；输入 bundle 含同 id 但开学 2026-09-01 的学期，以及新 id `2025-2026-2`。分别执行 weekly 与 full（jwglxt） | weekly：引擎先移除已知 id，本地 `2026-2027-1` 保持 09-07，新增 `2025-2026-2`；full（jwglxt）：不触发该保护，按合并规则用 09-01 覆盖同 id 学期；aexp 的 full 同样触发保护 |
| 7-7 | 本地当前学期有：同来源普通时段 `old`、同来源本地调整时段 `adjusted`（`adjustedFrom=...`）、历史学期时段、其他来源时段；输入 bundle 仅含当前学期新普通时段 `new` | 合并后 `old` 被删除；`new`、`adjusted`、历史时段、其他来源时段均保留 |
| 7-8 | 本地有：同来源当前学期成绩 `old-current`（78 分）、同来源历史成绩 `prev`（78 分）、其他来源当前成绩 `other`（80 分）；输入 bundle 当前学期新成绩 `new-current`（90 分） | 合并后同来源当前学期只剩 `new-current=90`；`prev=78` 与 `other=80` 保留；`addedGrades` 增加 1 |
| 7-9 | 本地有：同来源当前学期考试 `e-old`、同来源自定义当前考试 `custom`（`isCustom=true`）、同来源历史考试 `e-prev`；输入 bundle 当前学期 `e-new` | 合并后 `e-old` 被删除；`custom`、`e-prev`、`e-new` 保留；若输入当前学期考试为空，`examTerms` 为空，旧考试不会被清理 |
| 7-10 | 本地 `planCourses=[A,B]`、`planRequirements=[R1]`；输入 `planCourses=[C]`、`planRequirements=[]` | `planCourses` 变为 `[C]`；`planRequirements` 保持 `[R1]`。若输入两列表均为空，两者均保持原值 |
| 7-11 | 输入空 bundle，`confirmedEmpty=false`；另测空 bundle、`confirmedEmpty=true` | 前者返回失败结果“本次未取到新数据，已保留上次结果”，旧数据不变；后者不触发合并，旧数据不变，可记录成功且 `recordCount=0` |
| 7-12 | 合并成功后 `vault.save()` 抛出异常 | `Repository.merge` 的修改被快照回滚，索引失效；返回 `ok=false`、`message='保存同步结果失败，请重试'`，来源状态标为 `failed` |

### 7.3 与当前主干 v2 的差异提示

- 当前主干 `lib/data/repository_merge_part.dart:7-235` 的 `Repository.merge` 与 v5.1.1 的合并规则逐行一致，包含按 sourceId 清理、保留本地调整、保留自定义考试、培养方案整体替换和三无学期清理。
- 当前主干已移除 `lib/sync/sync_engine.dart` 与 `SyncScope`，没有与 v5.1.1 等价的 `full/weekly/grades/exams` 同步编排器；`lib/fetch/adapter.dart` 当前只剩中性的 `FetchBundle`。
- 当前声明式写回路径为 `DeclarativeImportMapper.fromOutputs`（`lib/plugins/runtime/declarative_import.dart:51-218`）与 `AppState` 写回（`lib/ui/state/app_state_import_part.dart:9-72`）：
  - 仅映射 `semesters/courses/sessions/grades/exams`，未接收 `planCourses`、`planRequirements`、`profile`；
  - 空输出直接抛 `IMPORT_EMPTY`，不保留 `confirmedEmpty` 语义；
  - 写回要求在 `semester != null` 时才可执行，否则抛 `IMPORT_NOT_READY`；
  - 单次最多 5000 行；写回支持 `dryRun=true` 与保存失败事务回滚。
- 后续插件实现全量/轻量同步时，需要由宿主补齐“范围路由、空结果/confirmedEmpty 状态、学期保护、培养方案/学籍写回、同步状态与进度”等能力；仅靠当前 `gpa_projection` 与 `applyDeclarativeImport` 无法覆盖 v5.1.1 第 7 节全部规则。
