# 新版教务 jw-base 接口盘点与 v2 插件 0.1.31 验收

## 验证范围

- 浏览器：`browser-agent-control` 扩展在线，使用已登录的 Edge 页面读取 DOM、公开脚本和接口响应结构；没有导出 Cookie、账号、手机号、个人课表或成绩明细到仓库。
- 站点：`https://jwxt.swust.edu.cn/jw-base/#/jw/homepage`，页面标题「教学管理信息服务平台」，前端版本 `9.2.081-1797926922690`。
- 插件：`cn.swust.campus-v2` 0.1.31；主机：debug 包 `cn.gridnova.campus.debug`；模拟器：`emulator-5554` / AVD `gridnova_api36`。
- 范围：菜单发现、教学评价、学生选课状态、学业情况/培养方案、直接账号密码登录；未执行真实评价提交、选课、退课或缴费。

## 新版门户结构

- 新版是 Vue 单页壳 `jw-base`，登录后的业务页仍以旧教务 HTML 页面嵌入 iframe。
- 路由格式为 `/#/<分组码>/<gnmkdm>`，例如 `/#/05/N401605`；iframe 地址由菜单的 `dyym` 追加 `gnmkdm` 和 `layout=default` 得到。
- 菜单接口：`GET /xbsy/xbsy_cxJsxsMenuList.html`，响应的 `data` 为两棵树，叶子包含 `gnmkmc`、`gnmkdm`、`dyym`、`sfwl`。
- 当前学生菜单共 6 个一级分组、19 个功能：
  - 报名申请（5）：学籍异动申请、转专业申请、大类分流申请、推免申请、双学位报名。
  - 信息维护（2）：学生电子签名维护、学生缴费。
  - 选课（1）：学生选课。
  - 信息查询（7）：学生信息查询、个人课表查询、学生成绩查询、考试信息查询、学业情况查询、学生课表查询、历年成绩排名统计。
  - 教学评价（1）：学生评价。
  - 毕业设计（论文）（3）：学生选题、学生过程资料、成绩查看。
- 当前菜单没有独立的「培养方案」项；新版将培养方案课程、学分要求和修读情况放在「学业情况查询」(`N105515`)。

## 教学评价接口

- 页面：`/xspjgl/xspj_cxXspjIndex.html?doType=details&gnmkdm=N401605&layout=default`。
- 计数：`GET /xspjgl/xspj_cxXspjqk.html?gnmkdm=N401605`，JSON 字段 `wpgs`（未评）、`bcgs`（保存）、`tjgs`（提交）。
- 列表：`GET /xspjgl/xspj_cxXspjIndex.html?doType=query&gnmkdm=N401605`，返回 `items`、`totalCount`、`pageNo`、`pageSize` 等分页字段；条目包含 `jxb_id`、`kch_id`、`kcmc`、`jsxm`、`jxbmc`、`tjztmc`、`xnm`、`xqm` 等。
- 官方脚本还暴露详情、保存、提交、检查评分接口：
  - `xspj_cxXspjDisplay.html`、`xspj_cxXspjbcqk.html`、`xspj_cxXspjqk.html`
  - `xspj_bcXspj.html`（保存）、`xspj_tjXspj.html`（提交）、`xspj_cxCheckPf.html`（评分校验）
  - `xspj_cxBcFqpj.html`、`xspj_cxBcCjpj.html`（放弃/参加评价）
- 0.1.31 只读取计数和列表并提供官方评价页入口；没有自动提交评价。

## 学生选课接口

- 页面：`/xsxk/zzxkyzb_cxZzxkYzbIndex.html?gnmkdm=N253512&layout=default`。
- 开放状态由隐藏字段 `#iskxk` 决定；浏览器验证时该字段为 `0`（当前不在选课时间）。
- 页面脚本的主要接口：
  - `zzxkyzb_cxZzxkYzbDisplay.html`、`zzxkyzb_cxZzxkYzbChoosed.html`、`zzxkyzb_cxZzxkYzbPartDisplay.html`
  - `zzxkyzbjk_cxJxbWithKchZzxkYzb.html`、`zzxkyzb_xkZzxkyzbQuickly.html`
  - `zzxkyzb_cxYinxyixxfByKklxdm.html`、`zzxkyzb_cxXspkqkqr.html`
  - `zzxkyzb_cxXkhbxkmdList.html`、`zzxkyzb_cxCheckZzxkyzbXfmcBynjzy.html`
- 0.1.31 的 `loadSelectionStatus` 读取 `#iskxk`，显示「当前在选课时间内/当前不在选课时间内」，并提供官方选课页入口。选课/退课的写请求需要选课窗口开放后再实测，不在本轮自动执行。

## 学业情况/培养方案

- 页面：`/xsxy/xsxyqk_cxXsxyqkIndex.html?echarts=1&gnmkdm=N105515&layout=default`。
- 服务器直接渲染 3 张 `table.table.text-center`：
  1. 必修（默认）课程；
  2. 限选课程；
  3. 其他课程。
- 表头包含：修读状态、成绩学年、学期、课程号、课程名称、学时、课程性质、学分、课程类别、最大成绩、绩点、成绩、补考、重修、建议修读学年、学期、课程重要性系数。
- 0.1.31 新增通用 `parse_table.tableIndex`，从同一选择器命中的三张表分别解析为 `planRequiredCourses`、`planElectiveCourses`、`planOtherCourses`，用于插件页只读展示。

## 新版直接登录与统一认证

- 新版登录页：`/xtgl/login_slogin.html`。
- 表单字段：`csrftoken`、`yhm`、`mm`；页面隐藏配置 `mmsfjm` 当前为 `0`（未启用密码加密）。
- 官方脚本通过 `GET /xtgl/login_getPublicKey.html?time=<毫秒>` 取得 `{modulus, exponent}`；当前公钥接口返回 `modulus` 与 `exponent=AQAB`。
- CAS 入口仍为 `window.open('https://jwxt.swust.edu.cn/sso/zfiotlogin')`，随后跳转统一身份认证；CAS 桌面 UA 页面提供微信登录、钉钉登录、账号密码和短信入口。
- 0.1.31 的新版直接登录仅在 `mmsfjm=0` 时提交；遇到加密或验证码提示改走统一身份认证。

## 0.1.31 交付

- 设置页新增「新版教务」入口，列出 19 个菜单功能，提供统一认证入口、官方首页/评价/选课/学业情况链接、评价读取、选课状态读取、培养方案三表读取、新版直接登录和课表预览。
- 主机新增通用 `parse_table.tableIndex`；`flutter analyze --no-pub` 无问题；`flutter test --no-pub` **704/704** 通过。
- 合成工具 `dart run tool/verify_v2_scrape.dart <plugin-dir>` 通过：
  - `OK synthetic login + timetable scrape (requests=3, courses=1, sessions=1)`
  - `OK synthetic v2 portal (evaluations=1, selection=open, plan=3 tables)`
  - `OK synthetic direct login (requests=3, courses=1)`
- 制品校验：
  - `VALID plugin=cn.swust.campus-v2 version=0.1.31 digest=bdad12b9bd98eef6b64a267aa556924d3d4bea0a2b56b9a9ee2be887bf22d875`
  - Ed25519 验签通过
  - `plugin.gnplugin` SHA-256：`02b6d0b575b10bac903171e98d026fe00012c4fc0cae83667375aa05150d1022`
  - `plugin.gnplugin.zip` SHA-256：`1e171fe99c2fa6e40a315e65467d8b70a3d667656982b6583f2b382f9c5d2053`
- 模拟器已安装 0.1.31，设置页出现「新版教务」，页面显示服务清单、培养方案/评价/选课入口；截图 `build/emulator-smoke/v2-0.1.31-jw-portal.png`（不入库）。

## 边界

- 真实评价提交、选课/退课、缴费、验证码、短信登录与写回没有自动化执行；本轮只做只读接口和官方入口。
- 新版直接登录的加密模式与验证码分支仍需用户真实账号合规冒烟；当前实现要求 `mmsfjm=0`，否则回退统一身份认证。
