# v4.7.0

成绩页的「学位」标签是猜的，比真实名单多得多——已经停掉。同时把
各学院培养方案的数据管道建好了，等名单到手就能接上。

## 一、假的「学位」标签

原来的实现：

```dart
bool get isDegreeCourse {
  final t = courseType ?? '';
  return t.contains('必修') && !(remark ?? '').contains('公共');
}
```

`remark` 是备注，实际几乎总是空，所以 `!(...)` 恒为真，整个条件退化成
**「是必修就算学位课」**。你看到的「学位」标签就是这么来的。

教务系统根本给不出这个信息。它的培养方案接口只返回：

```
KCMC 课程名 · KCH 代码 · XF 学分 · JHXF 计划学分
KCXZMC 课程性质（必修/限选/任选）· KCLBMC 课程类别
XDZT 修读状态 · CJ 成绩 · SFJHKC 是否计划课程
```

**没有学位课字段。**

### 现在怎么做

标签改由 `DegreeCourseCatalog` 查内置名单驱动：命中才标「学位课」，
没内置名单就一个都不标。

宁可少标，也不要把普通必修当学位课糊弄人——学生会按错的名单去算学位绩点。

真机确认：成绩页现在只显示教务系统给的「必修」，没有假「学位」了。

## 二、保存下来的东西

```
tools/swust_plans/
├── colleges.json   16 个学院 + 专业 + 域名 + 方案页线索
├── README.md       数据从哪来、怎么抓、怎么解析、怎么内置
├── fetch.py        按索引下载各学院方案页
└── parse.py        从 PDF 表格里抽「学位课」列
```

### 学院索引

20 个教学学院里确认了 16 个。每个记了专业列表、官网域名、方案页位置：

| 学院 | 域名 | 方案页 |
|---|---|---|
| 计算机科学与技术 | cs.swust.edu.cn | _upload 下 PDF |
| 信息与控制工程 | info.swust.edu.cn | _upload 下 PDF |
| 制造科学与工程 | smse.swust.edu.cn | /jyjx/list.htm |
| 数理 | smp.swust.edu.cn | /9897/list.htm |
| 应用技术 | yyjs.swust.edu.cn | /_t1292/1807/list2.htm |
| 材料与化学 | clxy.swust.edu.cn | — |
| 土木工程与建筑 | civil.swust.edu.cn | — |
| 外国语 | flc.swust.edu.cn | — |
| 体育与健康 | tiyu.swust.edu.cn | — |
| 生命科学与工程 | life.swust.edu.cn | — |

域名还没确认的 4 个标了 `host: null`，没编。

### 培养方案在哪

**不集中发布。** 教务处（`jwc.swust.edu.cn/12250`）只发《2024 版本科人才
培养方案指导意见》，规定学分框架：四年制理工农 170 学分、经管文法教艺 165、
五年制工学 210。各专业方案由**学院自己发布在学院官网**，位置五花八门。

方案文档里的课程表长这样，**「学位课」那一列就是我们要的**：

```
课程类别 | 课程性质 | 课程代码 | 课程名称 | 学分 | 总学时 | 学期 | 学位课
```

### 解析脚本

`parse.py` 不写死列位置——不同学院表头顺序不一样，它按关键词找列：

```python
COL_HINTS = {
    "code":   ("课程代码", "课程编号", "代码"),
    "name":   ("课程名称", "课程名"),
    "credit": ("学分",),
    "degree": ("学位课",),
}
```

「学位课」列的取值各学院写法不同，`是/√/✓/Y/1/●/★` 都认。

## 三、卡在哪

**PDF 抓不下来。** 本机到 `*.swust.edu.cn` 的 SSL 连接全部失败：

```
jwc.swust.edu.cn   FAIL SSL connection could not be established
cs.swust.edu.cn    FAIL
info.swust.edu.cn  FAIL
clxy.swust.edu.cn  FAIL
www.swust.edu.cn   FAIL
```

`Invoke-WebRequest`（含 `-SkipCertificateCheck`）、`curl -k`、`web_fetch`、
`read_page` 四条通道都试过。需要在校园网或能访问学校站点的环境里跑
`fetch.py`，我这边抓不到。

所以 `DegreeCourseCatalog._assetFiles` 现在是空列表——不是忘了填，
是还没有数据可填。

## 四、名单到手后要做什么

```powershell
python tools/swust_plans/fetch.py --index tools/swust_plans/colleges.json --out tools/swust_plans/raw
python tools/swust_plans/parse.py --raw tools/swust_plans/raw --out assets/plans/swust
```

然后把产出的 JSON 路径填进 `degree_courses.dart` 的 `_assetFiles`。

匹配逻辑已经写好并测过：先比课程代码，再比课程名；名字比对前去掉空白和
全角空格——方案 PDF 里常写「高等数学 A[1]」，教务系统里是「高等数学A[1]」。

## 五、测试（273 → 281）

`test/degree_courses_test.dart`，8 个：

- **空目录 → 必修课也不算学位课**（这条是核心，防止回退到瞎猜）
- 按课程名命中 / 按课程代码命中
- 半角空格、全角空格都不影响匹配
- 不在名单里的必修课不标
- 名单里的课即使教务标成选修也认
- JSON 解析产物能读回
