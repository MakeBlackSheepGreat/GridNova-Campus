# 教务功能菜单全量清单（2027-01-03）

> 主线②的基础台账。来源：`GET /xtgl/index_cxMenuList.html`（同源请求，返回当前账号可见的整份功能菜单 JSON）。
> 该接口一次返回**全部可访问功能的名称 + gnmkdm + URL**，比逐个页面翻菜单可靠。

## 一、接口说明

| 项 | 值 |
| --- | --- |
| URL | `/xtgl/index_cxMenuList.html` |
| 方法 | GET（同源、带会话 Cookie） |
| 返回 | JSON 树，节点含 `role` / `name` / `gnmkdm` / `url` / `children` |
| 实测体积 | 2490 字节（19 个可点条目、5 个一级分组） |

原始响应留档：`build/menu-raw.txt`。

## 二、全部条目（19 项）

| # | 一级分组 | 功能 | gnmkdm | URL | 覆盖状态 |
| --- | --- | --- | --- | --- | --- |
| 1 | 报名申请 | 学籍异动申请 | N102020 | `/xjyd/xjydsq_cxXjydsq.html?doType=details` | 未覆盖 |
| 2 | 报名申请 | 转专业申请 | N106263 | `/xszzy/xszzysqgl_cxXszzysqIndex2.html` | 未覆盖 |
| 3 | 报名申请 | 大类分流申请 | N109311 | `/dlflgl/flzyqr_cxFlzyqrIndex2.html` | 未覆盖 |
| 4 | 报名申请 | 推免申请 | N104642 | `/tjmsgl/tjmssq_sqTjmsView.html` | 未覆盖 |
| 5 | 报名申请 | 双学位报名 | N106725 | `/fxgl/fxbm_cxXsfxbmIndex.html?fxlbdm=14` | 未覆盖 |
| 6 | 信息维护 | 学生电子签名维护 | N100828 | `/xsxxxggl/xsbjxxwh_cxXsdzqmwhIndex.html` | 无需抓取（交互项） |
| 7 | 信息维护 | 学生缴费 | N0185 | `/paycenter/paycenter_cxGrjfIndex.html` | 未覆盖 |
| 8 | 选课 | 学生选课 | N253512 | `/xsxk/zzxkyzb_cxZzxkYzbIndex.html` | **已覆盖**（0.5.71 应用内抓取 231 门） |
| 9 | 信息查询 | 学生信息查询 | N100801 | `/xsxxxggl/xsgrxxwh_cxXsgrxx.html` | **已覆盖**（学籍 sync + 奖惩接口） |
| 10 | 信息查询 | 个人课表查询 | N2151 | `/kbcx/xskbcx_cxXskbcxIndex.html` | **已覆盖**（课表 sync） |
| 11 | 信息查询 | 学生成绩查询 | N305005 | `/cjcx/cjcx_cxDgXscj.html` | **已覆盖**（成绩 sync，65 门） |
| 12 | 信息查询 | 考试信息查询 | N358105 | `/kwgl/kscx_cxXsksxxIndex.html` | **已覆盖**（考试 sync） |
| 13 | 信息查询 | 学业情况查询 | N105515 | `/xsxy/xsxyqk_cxXsxyqkIndex.html?echarts=1` | **已覆盖**（培养方案 / 学分） |
| 14 | 信息查询 | 学生课表查询 | N2154 | `/kbcx/xskbcxZccx_cxXskbcxIndex.html` | 与 #10 同源（周次视图） |
| 15 | 信息查询 | **学生学分绩点信息查询** | **N3050199** | `/design/viewFunc_cxDesignFuncPageIndex.html` | **已覆盖（本轮新增）** |
| 16 | 教学评价 | 学生评价 | N401605 | `/xspjgl/xspj_cxXspjIndex.html?doType=details` | **已覆盖**（loadEvaluations） |
| 17 | 毕业设计(论文) | 学生选题 | N532530 | `/xsbysjgl/xsxt_cxXsxtIndex.html` | 未覆盖 |
| 18 | 毕业设计(论文) | 学生过程资料 | N532540 | `/xsbysjgl/xsgczl_cxXsgczlIndex.html` | 未覆盖 |
| 19 | 毕业设计(论文) | 成绩查看 | N532560 | `/xsbysjgl/cjck_cxCjckIndex.html` | 未覆盖 |

**统计**：已覆盖 8 项、无需抓取 1 项、未覆盖 10 项（其中 5 项为报名类、3 项毕业设计、1 项缴费、1 项课表变体）。

## 三、#15 学分绩点的取数链路（本轮打通）

`N3050199` 不是普通页面，而是**动态表单页**：`viewFunc_cxDesignFuncPageIndex.html` 只渲染骨架，
真正的表格配置放在按功能号命名的动态脚本里：

```
/js/dynamic/N3050199-cx-min.js   ← 含 colModel（全部列名）与 jqGrid url
```

从中读出取数接口：

```
GET /design/funcData_cxFuncDataList.html?func_widget_guid=638C4D80B77BB390E065000000000001&gnmkdm=N3050199&page=1&rows=100
```

必须带请求头 `X-Requested-With: XMLHttpRequest`，返回 jqGrid 标准包。

### 3.1 列定义（来自动态脚本）

| 字段 | 名称 |
| --- | --- |
| `xh` / `xh_id` | 学号 |
| `xm` | 姓名 |
| （总学分） | 总学分 |
| `bxk_xf` | 必修课学分 |
| `bxk_jd` | 必修课学分绩点 |
| `xwk_xf` | 学位课学分 |
| `xwk_jd` | 学位课绩点 |
| （限选课学分） | 限选课学分 |
| `xxk_xf` | 素质选修课学分 |
| `tyk_xf` | 体育课学分 |
| `bjg_xf` | 不及格学分 |

另有 `txk_xf`（通识课学分）、`zxs`（总学时）两个未在标签表中列出的字段。

### 3.2 实测数据（2027-01-03）

```json
{"totalCount":1,"items":[{"xh":"5120252791","xm":"...","bxk_xf":"58","bxk_jd":"3.52",
  "xwk_xf":"0","xwk_jd":"0","xxk_xf":"2","tyk_xf":"2","txk_xf":"3","bjg_xf":"0","zxs":"63"}]}
```

即：必修课 58 学分、必修课学分绩点 **3.52**、素质选修 2 学分、体育 2 学分、通识 3 学分、不及格 0 学分。

## 四、本轮排除的两个错误尝试（留档避免重复）

| 尝试 | 结果 |
| --- | --- |
| 猜 `/design/viewFunc_cxFuncWidgetData.html`、`cxDesignFuncWidgetData.html`、`cxWidgetData.html` 等 | 返回「警告提示：请求的方法 X 在对象 DesignFuncAction 中未定义」 |
| 在浏览器里直接打开 `viewFunc_cxDesignFuncPageIndex.html` 看 XHR | 该标签页脚本未执行（`jQuery` 为 undefined、body 为空），抓不到请求 |

**方法学结论（补强上一轮）**：

1. 对**普通页面**猜 URL 不可行（不存在的路径统一回「维护页面」）；
2. 对**动态表单页**猜方法名同样不可行（回「方法未定义」警告）；
3. **正解是读 `/js/dynamic/<gnmkdm>-cx-min.js`**——动态页的取数接口、列定义、默认排序全在这份脚本里，
   而它的文件名直接由功能号拼出，只要知道 `gnmkdm` 就能直接取。

## 五、下一步（按此清单推进）

1. 用同一方法解析其余动态页（若存在 `/js/dynamic/N305005-cx-min.js` 等）复核成绩/学业页字段；
2. 依次验证 #17–#19 毕业设计三项（有数据的年级可直接抓到论文题目与成绩）；
3. #1–#5 报名类是提交型功能，只做「入口存在」确认，不做抓取；
4. #7 缴费涉钱，只读展示余额与欠费，不做任何支付动作。
