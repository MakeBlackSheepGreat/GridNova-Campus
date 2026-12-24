# 架构

> 2026-12-24 现状审计：当前 `main`（HEAD `666f21a`）已形成「Flutter 宿主壳 + 编译期 PluginKernel 内置模块 + 外部声明式插件运行时与市场 + 加密保险库 + BYOK Agent」结构；下文 2026-12-22 说明中的 `lib/school`、`lib/net`、`jwglxt` 单体描述已不再代表当前实现，保留作迁移对照。新版代码实证架构、真实调用路径、普通权限/确认打断点、插件与校本边界、数据会话风险及分阶段改进优先级见[新版架构评审](plans/ARCHITECTURE_REVIEW.md)。工作树另有未提交的授权复用、会话持久化、学籍/培养方案映射在研改动，已在该评审中与 HEAD 已提交状态分开记录。
>
> 2026-12-22 说明：本文描述插件化重构前的 Flutter 单体结构与当时的数据流，保留作迁移对照，不是目标架构或完成声明。新目标、宿主边界与阶段见[插件化架构](PLUGIN_ARCHITECTURE.md)和[重构总计划](plans/README.md)；迁移业务时同步更新本文的现状描述。
>
> 这份文档回答一个问题：**想把格新校园搬到另一所学校，要改哪些地方？**

---

## 分层

```
lib/
  core/        平台无关的纯数据与算法（时间、版本号）
  school/      学校档案 ── 换学校只改这里（新目录）
  fetch/       教务系统适配器 ── 换教务系统只改这里
  net/         网络层（会话、加密、RSA）
  data/        存储层（加密保险库、仓储、模型）
  sync/        同步编排与提醒
  update/      应用更新：版本比较、更新源判定、Release 读取、下载校验与安装状态机
  ui/          界面
```

依赖方向是单向的，上层可以依赖下层，反过来不行：

```
ui  →  sync  →  fetch  →  net
 │      │        │
 └──────┴────────┴────→  data  →  core
                │
                └────→  school  →  core
```

应用更新是独立于校园数据的模块：它只读取公开的发行版元数据，不接触保险库内容；界面通过 `AppState.updates` 持有的可选控制器使用它，测试环境未注入控制器时不会发起任何更新请求。

---

## 两个抽象层，别混

| 层 | 接口 | 回答的问题 | 换它意味着 |
|---|---|---|---|
| **学校** | `SchoolProfile` | 这个学校作息怎么排？校历是什么？学分规则是什么？ | 换一所学校 |
| **教务系统** | `AcademicAdapter` | 课表从哪个接口拿？怎么解析？ | 换一个教务系统 |

**同一所学校可以有多个教务系统**。西科就是三个：正方新教务（`jwglxt`）、矩阵老教务（`aexp`）、实验教务。它们各自实现 `AcademicAdapter`，但作息、校历、学分规则是共用的，放在 `SchoolProfile` 里。

反过来，**换学校不一定换教务系统**——如果另一所也用正方 jwglxt，`JwglxtAdapter` 可以直接复用，只需换 `SchoolProfile`。

---

## 接一所新学校

### 1. 写学校档案

新建 `lib/school/<id>_profile.dart`：

```dart
class XxSchool extends SchoolProfile {
  const XxSchool();

  @override
  String get id => 'xx';                 // 稳定 id，存进数据文件，之后不得改
  @override
  String get name => 'XX大学';
  @override
  String get shortName => 'XX';
  @override
  String get tagline => 'XX大学本地校园管理中心';

  // 认证
  @override
  Uri get casBaseUrl => Uri.parse('https://cas.xx.edu.cn');
  @override
  String? get vpnHint => null;           // 不需要 VPN 就返回 null

  // 教务系统（已有适配器可直接复用）
  @override
  List<SourceKind> get sourceKinds => const [SourceKind.jwglxt];

  // 作息与校历
  @override
  Schedule get defaultSchedule => /* 从几点上课、每节多少分钟 */;
  @override
  Map<String, TermDate> get calendar => /* '2026-2027-1': (year:..., weeks:...) */;
  @override
  List<SwustHoliday> get holidays => /* 法定节假日 */;
  @override
  List<PeriodBand> get bands => /* 上午/下午/晚上怎么切 */;

  // 学分规则
  @override
  List<GeneralRequirement> get generalRequirements => /* 通识选修之类的校级要求 */;

  // 常用入口
  @override
  List<CampusLink> get campusLinks => /* 教务处、图书馆 */;
}
```

### 2. 注册

`lib/school/swust_profile.dart` 底部的 `registerBuiltinSchools()` 里多一行：

```dart
void registerBuiltinSchools() {
  SchoolRegistry.instance
    ..register(const SwustSchool())
    ..register(const XxSchool());   // ← 新增
}
```

### 3. 写教务系统适配器（如果需要）

如果新学校用的教务系统和西科不同，实现 `AcademicAdapter`：

```dart
class XxJwAdapter implements AcademicAdapter {
  @override
  SourceKind get kind => SourceKind.xxJw;
  @override
  Set<FetchCapability> get capabilities => {FetchCapability.timetable, ...};
  @override
  String get casService => 'https://jw.xx.edu.cn/sso';
  @override
  Future<DetectResult> detect(...) async { ... }
  @override
  Future<bool> isSessionAlive(...) async { ... }
  @override
  Future<FetchBundle> fetchAll(FetchContext ctx, {Semester? semester, bool full = true}) async {
    // 返回标准化的 FetchBundle —— 上层不关心你从哪个接口、用什么格式拿到的
  }
  @override
  Future<String?> currentTermLabel(...) async { ... }
}
```

然后在 `registerBuiltinAdapters()` 里注册。

### 4. 不用改的地方

- `data/` 全部（加密、仓储、模型）
- `sync/` 全部（同步编排、提醒）
- `ui/` 的绝大部分——页面读 `state.school.xxx`，不认具体学校

---

## 数据标准化

抓回来的东西统一走 `FetchBundle`：

```dart
class FetchBundle {
  final List<Semester> semesters;
  final List<Course> courses;
  final List<CourseSession> sessions;    // 星期 + 节次 + 周次
  final List<GradeRecord> grades;
  final List<ExamRecord> exams;
  final List<PlanCourse> planCourses;
  final List<PlanRequirement> planRequirements;
  final List<String> warnings;           // 解析过程中的可疑之处
}
```

**关键约定**：`CourseSession` 只存「星期 + 起止节次 + 周次集合」，**不存具体日期**。日期由 `Semester.dateOf(week, weekday)` 现算。

这条约定让课表模型和学校解耦：不管哪个学校，课表都是这个形状。导出 .ics 时也是在导出阶段才把周次展开成具体日期。

`warnings` 是新加的：解析器碰到看不懂的行不要静默丢弃，塞进这里，UI 可以提示「有 3 条数据没解析出来」。

---

## 性能约定

改代码时守住这几条，不然会不知不觉变卡：

### 启动

- **首帧之后再做非关键工作**。`AppState.init()` 里用 `Future.delayed` 延后提醒重排和自动同步。
- **迁移要带版本号**。`_ensureDefaults` 靠 `settings.migrationVersion` 判断，跑完一次就不再全量扫 `sources` / `sessions` / `courses`。加新迁移时把 `_migrationVersion` +1。

### 动画

- **高频变化的字段用 `context.select` 自订阅，不要在外层 `watch`**。
  典型例子：`_SyncBar` 原来从 `HomePage.build` 接 `syncProgress`，同步时每秒十几次更新把整个 home（含四个页面壳）全重建；改成 `_SyncBar` 内部 `select` 后只重建那一条。

- **每个课程块包 `RepaintBoundary`**。横向翻页时只有新滑入的列重绘。

- **滚动列表里别做重计算**。排序、fold 这类操作提到 `State` 字段里缓存，或在数据变更时算一次。

### 判断标准

改完之后在真机上滚一遍课表、等一次同步。如果同步进度条出现时页面掉帧，多半是某个 `watch` 订阅了 `syncProgress` 这条链路。

---

## 已知的技术债

诚实记录，方便以后拆：

| 项 | 位置 | 说明 |
|---|---|---|
| `AppState` 1414 行 | `ui/state/app_state.dart` | 巨型 ChangeNotifier，什么都管。拆成「认证/同步/设置/界面状态」四个会更好，但改动面太大 |
| `jwglxt.dart` 1358 行 | `fetch/jwglxt.dart` | 正方教务的解析逻辑集中在一个文件，可以按「课表/成绩/考试/培养方案」拆 |
| `theme.dart` 956 行 | `ui/theme.dart` | 用可变静态字段做主题，全项目 200 多处直接读 `AppTheme.xxx`。改用 `ThemeExtension` 更干净，但要动所有调用点 |

这些都是「能跑、逻辑清楚、但文件太大」，不影响正确性。

## 已收尾的历史问题

记录在这里，避免以后重复排查：

| 问题 | 根因 | 修法 |
|---|---|---|
| 其他学期点「回本周」跳到该学期最后一周 | `Repository.currentWeek()` 把超范围的周次 `clamp` 到 `totalWeeks`，历史学期的「今天」算出来是 30 多周，被压成第 20 周 | 新增 `Repository.semesterOf(now)`（不 clamp），`goToCurrentWeek()` 先切回今天所在学期再跳周次 |
| 跨带课程格子比同带高 8px | `bandGap = 8` 是**物理间隙**，第 3-4、4-5、7-8 节的高度 = 2×slotHeight + 8，而同带课程是 2×slotHeight | `bandGap` 改为 0，分带改由虚线加深（0.55 / 0.32）表达；新增 `slotHeightOf()` 统一课程块高度算法 |
| 通识选修 5 学分界面从来没显示过 | `GeneralRequirement` 有**两份互不兼容的定义**：`school/school.dart`（name/credit）和 `ui/credit_model.dart`（required/earned，且 `earned` 全写死 0）。学分页零引用 | 合并为 `school/school.dart` 一份 + `GeneralRequirementStatus` 从真实成绩现算，学分页新增「通识选修」卡片 |
| 抓取层直接引用 `swustCalendar` | 换学校要同时改 `jwglxt.dart` 和 `aexp.dart` | 新增 `builtinTermOf()` 统一入口，两个抓取器都改走它 |
