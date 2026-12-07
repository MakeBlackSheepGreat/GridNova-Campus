# 西南科技大学培养方案数据

目标是拿到**官方学位课名单**，替换应用里现在那条「必修即学位」的瞎猜。

## 为什么需要这份数据

成绩页会给课程打「学位」标签。教务系统的培养方案接口
（`xsxyqk_cxJxzxjhxfyqKcxx.html`）只返回这些字段：

```
KCMC 课程名  KCH 代码  XF 学分  JHXF 计划学分
KCXZMC 课程性质（必修/限选/任选）  KCLBMC 课程类别
XDZT 修读状态  CJ 成绩  SFJHKC 是否计划课程
```

**没有「学位课」字段。**

原来的实现是：

```dart
return t.contains('必修') && !(remark ?? '').contains('公共');
```

`remark` 是备注，实际几乎总是空，所以整个条件退化成「是必修就算学位课」——
用户看到的「学位」标签比真实学位课多得多。

官方名单只存在于各学院发布的**培养方案文档**里。

## 数据长什么样

`colleges.json` 是学院索引：

```json
{
  "id": "cs",
  "name": "计算机科学与技术学院",
  "host": "cs.swust.edu.cn",
  "majors": ["计算机科学与技术", "软件工程", "信息安全"],
  "planPage": null
}
```

- `host` 为 null 表示域名尚未确认
- `planPage` 为 null 表示方案页还没定位到

## 培养方案在哪

**不是集中发布的。** 教务处只发《2024 版本科人才培养方案指导意见》
（`jwc.swust.edu.cn/12250/list.htm`），规定学分框架：

| 学制 | 总学分 | 必修 | 选修 | 集中实践 |
|---|---|---|---|---|
| 四年制 经管文法教艺 | 165 | ≤80% | ≥20% | ≥25% |
| 四年制 理工农 | 170 | ≤80% | ≥20% | ≥30% |
| 五年制 工学 | 210 | ≤80% | ≥20% | ≥30% |

各专业的培养方案由**学院自己发布在学院官网**，位置五花八门：

| 学院 | 位置 |
|---|---|
| 计算机 | `cs.swust.edu.cn/_upload/article/files/...` 下的 PDF |
| 信息与控制 | `info.swust.edu.cn/uploads/` 与 `_upload/` 下的 PDF |
| 应用技术 | `yyjs.swust.edu.cn/_t1292/1807/list2.htm` 列表页 |
| 制造 | `smse.swust.edu.cn/jyjx/list.htm` 教育教学栏 |
| 数理 | `smp.swust.edu.cn/9897/list.htm` 文件与资料下载 |

方案文档里有一张课程表，列头形如：

```
课程类别 | 课程性质 | 课程代码 | 课程名称 | 学分 | 总学时 | 理论学时 | 实践学时 | 学期 | 学位课 | ...
```

**「学位课」那一列就是我们要的。**

## 抓取

```powershell
# 只下载 colleges.json 里标了 planPage 的
python tools/swust_plans/fetch.py --index tools/swust_plans/colleges.json --out tools/swust_plans/raw
```

**当前状态：抓不到。** 本机到 `*.swust.edu.cn` 的 SSL 连接全部失败
（`jwc` / `cs` / `info` / `clxy` / `www` 逐个试过），
`web_fetch` 与 `read_page` 也不通。需要在校园网或能访问学校站点的环境下跑。

## 解析

```powershell
python tools/swust_plans/parse.py --raw tools/swust_plans/raw --out assets/plans/swust
```

产出按专业拆分的 JSON：

```json
{
  "major": "软件工程",
  "college": "计算机科学与技术学院",
  "version": "2024",
  "degreeCourses": [
    { "code": "CS1101", "name": "高等数学A[1]", "credit": 5.0 }
  ]
}
```

## 内置

产物放 `assets/plans/swust/`，`pubspec.yaml` 里声明 assets。
应用侧读 `DegreeCourseCatalog`（`lib/school/degree_courses.dart`），
按课程名匹配 —— 教务系统有时不给课程代码，只给名字。

**没匹配上就不标「学位」。** 宁可少标，也不要把普通必修当学位课糊弄人。

## 注意

- 培养方案**按年级分版本**（2024 版、2022 版…）。同一个专业不同年级的学位课不同，
  内置时要带上版本，并按学生入学年份选。
- 专升本、转专业的方案另发，别混用。
- 数据会更新。每次改版，`updatedAt` 要跟着改，方便判断是否过期。
