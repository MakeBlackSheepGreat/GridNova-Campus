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
## 七、新增：毕业设计三项（N532530 / N532540 / N532560）

三项都不是动态表单页（`/js/dynamic/N532560-cx-min.js` 返回 404），接口写在各自的页面脚本里：

| 功能 | 页面脚本 | 接口 | 实测 |
| --- | --- | --- | --- |
| 学生选题 N532530 | `/js/comp/jwglxt/bysjgl/xs/xsxt/cxXsxtIndex.js` | `GET /xsbysjgl/xsxt_cxXsxtIndex.html?doType=query&gnmkdm=N532530` | **200 JSON，totalResult=58** |
| 学生过程资料 N532540 | `/js/comp/jwglxt/bysjgl/xs/xsgczl/cxxsgczl.js` | `GET /xsbysjgl/xsgczl_cxXsgczlIndex.html?doType=query&gnmkdm=N532540` | 200 JSON，items=[]，total=0 |
| 成绩查看 N532560 | `/js/comp/jwglxt/bysjgl/xs/cjck/cxcjck.js` | `GET /xsbysjgl/cjck_cxCjckIndex.html?doType=query&gnmkdm=N532560` | 200 JSON，items=[]，total=0 |

### 7.1 课题库字段（N532530，58 条）

`ktmc` 课题名称、`ktjj` 课题简介、`jg_xm`/`jg_jgmc` 教师与学院、`ktlx_mc` 课题类型、
`ktxz_mc` 课题性质、`ktly_mc` 课题来源、`jwcsh_ztmc` 教务处审核状态、
`bzydshrs`/`bzykdrs`/`bzyyxsrs` 已定/可选/已选人数。

### 7.2 应用内接入（0.5.74）

学业页「选课」页签新增「毕业设计课题」卡片，按钮 `同步毕业设计课题` → flow `syncJwglxtBysj`。

真机实测：`共 58 个课题 · 示例：基于多通道盲辨识的自适应语音去混响算法设计 / 基于 Kernighan–Lin 算法的接入汇聚网络均衡分区优化研究`

证据：`build/ui-audit/B1-bysj-card.png`、`build/ui-audit/B2-bysj-result.png`、`build/ui-audit/B3-bysj-scrolled.png`（滚动后完整可见，不是溢出缺陷）。

### 7.3 `extract` 的 JSON 路径支持数组下标

`_readJsonPath` 对 List 节点用 `int.tryParse(segment)` 取下标，因此 `items.0.ktmc` 合法；
下标越界抛 `FLOW_EXTRACT_NOT_FOUND`，配合 `optional: true` + 标量 `default` 可安全降级。
## 八、新增：缴费与课表接口（2027-01-03 03:24）

两者都不是动态表单页（`/js/dynamic/N0185-cx-min.js`、`N2154-cx-min.js` 均 404），接口在页面脚本里。

| 数据 | 页面脚本 | 接口 | 实测 |
| --- | --- | --- | --- |
| 学生缴费 N0185 | `/js/comp/jwglxt/paycenter/cxGrjfIndex.js` | `GET /paycenter/paycenter_cxGrjfIndex.html?doType=query&gnmkdm=N0185` | 200 JSON，items=[]，total=0 |
| 退费查询 | 同上 | `GET /paycenter/paycenter_cxGrtfIndex.html?doType=query&gnmkdm=N0185` | 200 JSON，0 条 |
| 课表（按学年学期） | `/js/comp/jwglxt/pkgl/cxkbazc/cxXskbcx.js` | `GET /kbcx/xskbcxZccx_cxZcByXnxq.html` | 不带 xnm/xqm 时返回 `[]` |
| 课表（移动端） | 同上 | `GET /kbcx/xskbcxMobile_cxXsKb.html` | 不带参返回 `null` |

结论：**缴费接口可用、当前账号无缴费记录**；课表另有一条「按学年学期」接口，需要 `xnm`/`xqm` 参数，
现有课表同步走 `kbcx_cxXsKb.html` 已够用，暂不切换。

## 九、字段口径修正：GPA 接口里的 `zxs` 是总学分，不是总学时

`funcData_cxFuncDataList.html`（N3050199）返回 `zxs: "63"`，与成绩页「学分进度 63.0 / 236.5」一致，
且 58（必修）+2（素选）+2（体育）+3（通识）-2（不及格折算）= 63，可确认 `zxs` = **累计已修学分**。
原来记作「总学时」是错的，已更正。
## 十、学生信息页的 5 个子表（2027-01-03 03:39）

从 `/js/comp/jwglxt/xjgl/xsxxgl/ckXsxx.js` 里挖出全部子表接口。**所有子表都必须带 `gnmkdm=N100801`**，
只带 `xh_id` 时分两种情况：`"没有访问权限!"`（子表级）或 `null`（`fromXh_id` 必须为空）。

| 子表 | 接口 | 实测 |
| --- | --- | --- |
| 学生选课（本学期已选） | `/xsxxxggl/xsxxwh_cxXsxkxx.html?xh_id=…&fromXh_id=&gnmkdm=N100801&doType=query` | **10 条**，含 `kcmc` 课程、`kch` 课程号、`xf` 学分、`jsxm` 教师、`jxbmc` 教学班、`jxdd` 地点、`kclbmc` 课程类别、`kcgsmc` 课程归属、`kkxy` 开课学院、`sksj` 上课时间 |
| 等级考试（四六级等） | `/xsxxxggl/xsxxwh_cxDjksxx.html` | 200 JSON，0 条 |
| 主修专业 | `/xsxxxggl/xsxxwh_cxZxzyxx.html` | 0 条 |
| 学习经历 | `/xsxxxggl/xsxxwh_cxXsxxjl.html` | 0 条 |
| 家庭成员 | `/xsxxxggl/xsxxwh_cxXsjtcy.html` | 0 条 |
| 学年鉴定 | `/xsxxxggl/xsxxwh_cxXsxnjd.html` | 0 条 |

### 10.1 「课表 16 门 vs 已选 10 门」不是缺陷（已澄清）

| 口径 | 数量 | 说明 |
| --- | --- | --- |
| 已选课程接口 | 10 门 | 按**课程**计数（如「程序设计基础B」1 门） |
| 课表课程列表 | 16 条 | 按**教学班/时间片**计数：「模拟电子技术」与其「实验」分开；「程序设计基础B」两位教师各一条；「软件技术基础A」两条（含一条无排课） |

两者都正确，只是粒度不同。UI 复核时看到 16 条不必当异常。

## 十一、课表的「按学年学期」接口不是课程数据（已排除）

`GET /kbcx/xskbcxZccx_cxZcByXnxq.html?gnmkdm=N2154&xnm=2026&xqm=3` 返回 20 条，
但字段是 `rq` / `zcrq` / `zcrq2` / `zs` / `zsmc`——**周次与日程**，不含 `kcmc`。
`xqm=16` 返回空数组。结论：课表仍应走 `kbcx_cxXsKb.html` 的 HTML 解析，这条接口帮不上。
## 十二、报名申请类：转专业申请有真实数据（2027-01-03 03:57）

四个「报名申请」入口里，只有**转专业申请**返回 JSON，其余三个是普通页面（HTML）。

| 功能 | 接口 | 结果 |
| --- | --- | --- |
| **转专业申请** N106263 | `GET /xszzy/xszzysqgl_cxXszzysqIndex2.html?doType=query&gnmkdm=N106263` | **200 JSON，2 条记录** |
| 学籍异动申请 N102020 | `/xjyd/xjydsq_cxXjydsq.html?doType=details` | HTML 页面（14201 字节），需页面解析 |
| 推免申请 N104642 | `/tjmsgl/tjmssq_sqTjmsView.html` | HTML 页面（25801 字节） |
| 双学位报名 N106725 | `/fxgl/fxbm_cxXsfxbmIndex.html?fxlbdm=14` | HTML 页面（8431 字节） |

### 12.1 转专业申请记录字段（实测 2 条）

| 字段 | 含义 | 实测值示例 |
| --- | --- | --- |
| `zrzymc` | 转入专业 | 电子信息工程 |
| `zrjgmc` | 转入学院 | 信息与控制工程学院 |
| `zy` | 志愿 | 第一志愿 |
| `zypm` / `zypmzb` | 志愿排名 / 排名占比 | 3 / 5% |
| `shzt` / `shztmc` | 审核状态 | 2 / 审核中 |
| `shsj` | 审核时间 | 2026-05-28 |
| `sqsj` | 申请时间 | 2026-05-13 09:13:57 |
| `xsqrztmc` | 申请/放弃 | 确认（第 1 条）/ 放弃（第 2 条） |
| `sqly` | 申请理由 | 自由文本 |
| `zrxnm` / `zrxqmmc` | 申请学年 / 学期 | 2025-2026 / 2 |

两条记录分别是「确认」与「放弃」，均处于审核中——说明学生可以查到自己提交过的申请与当前状态。
## 十三、学籍异动申请：有 1 条真实记录（2027-01-03 04:30）

| 项 | 值 |
| --- | --- |
| 接口 | `GET /xjyd/xjydsq_cxXjydsq.html?doType=query&gnmkdm=N102020` |
| 是否需要 `pkey` | **不需要**（页面 JS 里的 `?doType=query&pkey=` 写法用于编辑态；不带 pkey 也能查） |
| 实测 | 200 JSON，**1 条** |
| 已确认字段 | `xjydmc` 异动名称=转专业、`xjyd_id`=2026003023、`ydlbm`=23、`sqsj`=2026-06-11、`xnmc`=2025-2026、`xqmmc`=2、`shzt`=3 |

## 十四、报名申请类四项的最终状态

| 功能 | 接口 | 数据 |
| --- | --- | --- |
| 转专业申请 N106263 | `xszzysqgl_cxXszzysqIndex2.html?doType=query&gnmkdm=N106263` | **2 条**（电子信息工程 第一志愿 / 通信工程 第二志愿，均审核中） |
| 学籍异动申请 N102020 | `xjydsq_cxXjydsq.html?doType=query&gnmkdm=N102020` | **1 条**（转专业，2026-06-11） |
| 推免申请 N104642 | 页面 HTML | 未取数 |
| 双学位报名 N106725 | 页面 HTML | 未取数 |
