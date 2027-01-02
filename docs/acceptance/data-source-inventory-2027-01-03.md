# 可抓数据源清单（2027-01-03）

> 目标主线②：盘点并落地可抓数据。本文件记录**已抓到**、**已验证不可用**、**待验证**三类，附证据。

## 一、已抓到并有内置/同步证据

| 数据 | 来源 | 证据 |
| --- | --- | --- |
| 课表（课程+时段） | `kbcx/xskbcx_cxXsKb.html` + 学年学期枚举 | 课程列表 32→16 门（去重后）；`b3-device-sync` §10 |
| 成绩明细 | `cjcx/cjcx_cxXsgrcj.html?doType=query` | 学业页「成绩明细 共 65 门」，分布 19+31+6+3+0+6=65 |
| 考试安排 | `kwgl/kscx_cxXsksxxIndex.html` | 学业页「考试」：最近一场 + 时间待确认 3 + 已结束 12 |
| 培养方案（课程+要求） | 学业情况页逐节点 `POST xsxyqk_cxJxzxjhxfyqKcxx.html` | 116 门；`b3-device-sync` §14–§18 |
| 学籍信息 | `xsxxxggl/xsgrxxwh_cxXsgrxx.html` | 数据源页「新教务·学籍 同步成功」 |
| 素质选修课 / 体育项目 | 选课页页签（`zzxkyzb_*`）+ 隐藏字段 `xkmcjzxskcs=500` | 220 + 12 门 / 334 教学班；`electives-2026-2027-2.md` |
| 教学评价（待评/已提交） | `loadEvaluations`（`tjztmc` 状态原文） | 学业页「评价」：未评 0 · 已保存 0 · 已提交 19 |
| 校历 | 内置 + `xtgl/index_cxXqlb.html` | 校历页学期卡（开学日/周数/结束日） |

## 二、已验证不可用（本部署没有入口）

| 猜测入口 | 结果 | 证据 |
| --- | --- | --- |
| `GET /cdjy/cxKxjsIndex.html?gnmkdm=N2154&layout=default`（空闲教室） | **「您访问的页面不存在哦」**（标题「系统维护页面」） | 2027-01-03 01:31 浏览器实测 |
| `GET /xscjcx/xscjcx_cxXsgrcjIndex.html?gnmkdm=N305005`（成绩排名猜测） | 同上，系统维护页面 | 同上 |
| `GET /xyyjgl/cxXyyjIndex.html?gnmkdm=N105515`（学院意见猜测） | 同上，系统维护页面 | 同上 |

**结论**：新教务部署里**没有「空闲教室/自习室」入口**；成绩排名也没有独立页面。
继续靠猜 URL 成本很高——URL 不存在时返回的是统一的「页面不存在」页，无法区分「路径错」与「功能没开」。

## 三、待验证（有入口，未落地）

| 数据 | 入口 | 状态 |
| --- | --- | --- |
| 学生学分绩点信息查询 | 门户「信息查询」下拉的第 7 项 | 下拉能列出来（7 项），但自动点击不稳，尚未进入页面确认数据形态 |
| 个人课表查询 / 学生课表查询 | 同上 2、6 项 | 与已抓课表可能重复，需比对字段 |
| 创新创业 | 综合页「特色培养」入口 | 数据来源未确认 |
| 奖惩信息 | 学生信息页标签页 | 已知在页面标签里，未抓 |
| 毕业审核 | 未知 | 未找到入口 |

## 四、方法学结论

1. **不要猜 URL**：该部署对不存在的路径统一返回「系统维护页面」，猜错和功能缺失无法区分；
2. **正确定位方式**：门户 SPA（`jw-base`）菜单 → 点进页面 → 看 iframe src / 接口调用；
3. 选课清单那次能成功，就是因为拿到了页面**隐藏字段**并复刻 POST，而不是猜路径。
## 五、新增：奖惩信息（接口已验证，当前账号无记录）

从学生信息页的 JS（`/js/comp/jwglxt/xjgl/xsxxgl/ckXsxx.js`）里找到 jqGrid 的两个接口：

| 数据 | 接口 | 必需参数 |
| --- | --- | --- |
| 奖励 | `GET /xsjcgl/jlxxwh_getXsJlxx.html` | `doType=query&gnmkdm=N100801&xh_id=<学号内部ID>` |
| 处分 | `GET /xsjcgl/xscfxxwh_getXsCfxx.html` | 同上 |

**验证（2027-01-03 02:33，浏览器内同源请求）**：

```
jlxxwh_getXsJlxx  → 200, JSON, items = 0
xscfxxwh_getXsCfxx → 200, JSON, items = 0
```

返回结构是 jqGrid 标准包：`{currentPage, currentResult, entityOrField, items, limit, offset}`。
当前账号两项都是空列表（没有奖励/处分记录），接口本身可用。

注意：**必须带 `doType=query&gnmkdm=N100801`**，只带 `xh_id` 会返回「错误提示」页（2902 字节 HTML）。
## 六、新增：学生学分绩点信息查询（N3050199）——已打通并接入应用

功能清单见 [jwxt-function-menu-2027-01-03.md](jwxt-function-menu-2027-01-03.md)（那篇由 `/xtgl/index_cxMenuList.html` 解析而来，共 19 项）。

### 6.1 取数链路

`N3050199` 是**动态表单页**，取数接口不在页面 HTML 里，而在这份按功能号命名的脚本里：

```
/js/dynamic/N3050199-cx-min.js
```

里面有 jqGrid 的 `url`：

```
GET /design/funcData_cxFuncDataList.html?func_widget_guid=638C4D80B77BB390E065000000000001&gnmkdm=N3050199&page=1&rows=100
```

请求头必须带 `X-Requested-With: XMLHttpRequest`。

### 6.2 实测数据（2027-01-03）

| 项 | 值 |
| --- | --- |
| 必修课学分 | 58 |
| **必修课学分绩点** | **3.52** |
| 学位课学分 / 绩点 | 0 / 0 |
| 素质选修课学分 | 2 |
| 体育课学分 | 2 |
| 通识课学分 | 3 |
| 不及格学分 | 0 |
| 总学时 | 63 |

### 6.3 应用内接入（0.5.73）

学业页「选课」页签新增「学分绩点」卡片：

- 按钮 `同步学分绩点` → flow `syncJwglxtGpa`
- 流程：读 UA → GET 取数接口（`responseType: text`）→ 6 个正则抽字段 → 拼摘要 → 写存储 `gpa_summary` → emit
- 真机实测显示：`必修绩点 3.52 · 必修 58 学分 · 素质选修 2 · 体育 2 · 通识 3 · 不及格 0`

证据：`build/ui-audit/G1-gpa-card.png`（卡片）、`build/ui-audit/G2-gpa-result.png`（同步结果）。

### 6.4 又一次踩坑记录

| 现象 | 原因 | 修法 |
| --- | --- | --- |
| 导入报 `FLOW_INVALID: emit 含未…` | `emit` 只接受 `input` + `saveAs`，我写成了 `values` 映射 | 改成 `{'op':'emit','input':...,'saveAs':'gpaSummary'}` |
| 发布脚本报找不到 `README.md` | 新版本目录只复制了 `strings/assets`，漏了 `README.md` | 构建脚本补充 `README.md`/`LICENSE`/`CHANGELOG.md` 复制 |
| 手工 `Compress-Archive` 出的包导入失败 | 目录重打包不等于发布脚本产出的签名包 | **必须用 `<version>/plugin.gnplugin.zip`**，不要自己压 |
