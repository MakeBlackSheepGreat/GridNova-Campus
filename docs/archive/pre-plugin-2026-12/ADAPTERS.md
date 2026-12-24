# 教务系统接入实测记录（已归档）

> 归档说明（2026-12-24）：本文是外置前的教务系统接入调研记录，已不对应当前 `lib/` 实现，仅作协议历史资料。现行边界见 [PRODUCT_EDITION.md](../../PRODUCT_EDITION.md) 与 [ARCHITECTURE_REVIEW.md](../../plans/ARCHITECTURE_REVIEW.md)。
>
> ⚠️ **重要更新**：学校四套教务系统**都没有独立账号密码**，任何入口都会 302 到统一身份认证
> `cas.swust.edu.cn/authserver/login?service=...`。因此本文各节里「登录协议」的描述仅作为
> 早期调研记录保留；**实际的认证流程请以 [AUTH.md](AUTH.md) 为准**。
>
> 适配器现在只负责"在已建立的会话上抓数据"，不再各自处理登录。

> 采集时间：2026-12-03，采集环境：示例学校校园网。
> 所有结论均来自对线上系统的真实请求，未登录部分可复现，登录后部分标注为「未验证」。

四个入口的发现路径：教务处首页 `https://jwc.swust.edu.cn/` 的「快速导航」区块直接列出了全部系统链接。

---

## 1. 新教务系统（正方 jwglxt / 本研一体化管理平台）

### 入口

| 用途 | 地址 |
| --- | --- |
| 密码直连 | `http://jwxt.swust.edu.cn/xtgl/login_slogin.html` |
| 统一身份认证 | `https://jwxt.swust.edu.cn/sso/zfiotlogin` → 302 → CAS |

### 指纹（实测）

```
HTTP 200
Server: Tengine/3.0.0 | Servlet/3.0 JSP/2.2 (ZFSOFT-SERVER Java/Oracle Corporation/1.8.0_201-b09)
Set-Cookie: JSESSIONID=...; Path=/; HttpOnly, route=...
Title: 本科教学教务管理系统
Assets: /zftal-ui-v5-1.0.2/...（zftal = 正方）
```

识别特征词：`jwglxt`、`zftal-ui`、`login_slogin`、`ZFSOFT`。

### 登录协议

1. `GET /xtgl/login_slogin.html` → 下发 `route` cookie，页面含 `csrftoken`
2. `GET /xtgl/login_getPublicKey.html?time=<毫秒>` → 实测返回：

   ```json
   {"modulus":"AJ8k8WoPCw+SRSX/ndogDmlf35DOzrdUsnGMEJhCMv6hLRN8Yv9I2Acjc3l9DCnGqXDiG95HVPPqeoUrAzzAO+25hZ2MJp9JFswFABh1uWi9IO8zLCFD/XNSns1WzwkrJfHcNLPmNfCDqTa4AY3CZL2uzDpcl+5zvE10f73gNJkX","exponent":"AQAB"}
   ```

3. 密码用 **RSA PKCS#1 v1.5** 加密（`modulus` base64、`exponent` base64），输出 **base64** 填入 `mm`
4. `POST /xtgl/login_slogin.html`

   | 字段 | 值 |
   | --- | --- |
   | `csrftoken` | 页面中的值 |
   | `yhm` | 学号 |
   | `mm` | RSA 加密后的密码（base64） |
   | `yzm` | 验证码（需要时） |
   | `language` | `zh_CN` |

5. 成功表现为 302 跳到 `/xtgl/index_initMenu.html`

验证码控制位 `#yzcskz`：`-1` 或 `0` 时通常不需要验证码；页面同时存在 `#yzm` 输入框。

### 数据接口

| 数据 | 请求 | 功能码 |
| --- | --- | --- |
| 课表 | `POST /kbcx/xskbcx_cxXsKb.html` | `N2151` |
| 成绩 | `POST /cjcx/cjcx_cxXsgrcj.html` | `N305005` |
| 考试 | `POST /kwgl/kscx_cxXsksxxIndex.html` | `N358105` |
| 学籍 | `GET /xsxxxggl/xsgrxxwh_cxXsgrxx.html` | `N100801` |

学期参数：`xnm` = 学年起始年（如 `2026`），`xqm` = `3`（秋）/ `12`（春）/ `16`（夏）。

课表响应有两种形态，代码都做了兼容：

- **JSON**：`{"kbList":[{"kcmc":"课程","xm":"教师","xqjmc":"地点","jc":"1-2","zcd":"1-16周","xqj":"1"}]}`
- **HTML 网格**：`<table id="kbtable">`，行为节次块（首列写「1-2节」），列为周一至周日，
  格子内是 `<div class="kbcontent1">`，字段用 `<font title="教师">` / `<font title="周次(节次)">` / `<font title="上课地点">` 标注

---

## 2. 老教务系统（矩阵教务 / ColdFusion）

### 入口

```
https://matrix.dean.swust.edu.cn/acadmicManager/
学生门户：index.cfm?event=studentPortal:DEFAULT_EVENT
教师门户：index.cfm?event=teacherPortal:DEFAULT_EVENT
```

### 指纹（实测）

```
Title: 示例学校教务管理系统 - 欢迎您
资源目录：/acadmicRes/assets/...（注意 acadmic 是原站的拼写）
元数据注释：Page Metadata Generated On: ...（ColdFusion 特征）
```

URL 形如 `index.cfm?event=<模块>:<动作>`，是 ColdFusion 的 `event` 分发。

### 登录

学生门户未登录时会 **302 到 CAS 统一身份认证**（实测返回的正是 CAS 登录页，32 KB）。
因此本系统的登录走 [统一身份认证](#4-统一身份认证金智-cas)。

### 数据抓取策略（未用真实账号验证）

`event=` 后面的模块/动作名是学校内部枚举，不同版本不一样，硬编码必然失效。
因此适配器不猜路径，而是：

1. 登录后打开学生门户
2. 解析页面上所有 `<a>`，按文本包含「课表 / 成绩 / 考试 / 安排 / 查询」筛选出功能入口
3. 逐个访问，把页面里所有 `<table>` 拿出来
4. 用 `GenericTableParser` 按表头特征词判定表格类型并抽取

这套「运行时发现 + 通用表格解析」对页面改版有天然适应性。

---

## 3. 实验教务系统（正方 AEXP / 中新天达）

### 入口

```
https://sjjx.dean.swust.edu.cn/swust/          → 302 → CAS
https://sjjx.dean.swust.edu.cn/aexp/login.jsp
毕业设计：https://sjjx.dean.swust.edu.cn/aexp/productcenter.jsp
```

### 指纹（实测）

```
Title: 示例学校实践教学综合管理系统
Footer: 中新天达提供技术支持（zxtdsjjx.cn）
```

### 登录协议（实测）

页面 `basic/md5.js` 会先对用户名密码做 **MD5**，再提交：

```js
var username = hex_md5(document.loginForm.username.value);
var password = hex_md5(document.loginForm.password.value);
```

`POST /aexp/whichLogin.jsp`

| 字段 | 值 |
| --- | --- |
| `username` | `md5(学号)` 小写十六进制 |
| `password` | `md5(密码)` 小写十六进制 |
| `validateCode` | 4 位图片验证码 |
| `code` | `dologin` |
| `productCode` | `aexp` |
| `juese` | `2`（学生）/ `1`（教师）/ `4`（专家） |

验证码：`GET /aexp/ValidateImage?t=<随机>`，实测返回 `image/jpeg`（约 3 KB），
会话 cookie 为 `JSESSIONID=<...>.node1`。

---

### 课表分页：第 1 页也必须带 currYearterm

这是本项目踩过最久的一个坑。

AEXP 的课表接口分页参数很反直觉：

| 页码 | 参数 |
| --- | --- |
| 第 1 页 | 裸请求（HAR 里确实没有参数） |
| 第 2 页 | `page.pageNum=2` |
| 第 3 页 | `page.pageNum=3` |

`pageNum=1` 是无效值（会返回第 1 页内容），所以页码从 2 开始。

**但如果照抄 HAR 发裸请求，第 1 页拿到的是「当前学期」的数据，
不带 currYearterm。** 后果是遍历历史学期时，每个学期的第 1 页
都是同一份数据——当前学期的实验课被复制进了每一个历史学期。

证据：修复前各学期第 1 页的响应长度完全一致：

```
2026-2027-1: 15155
2025-2026-1: 15155
2025-2026-2: 15155
2024-2025-1: 15155
2024-2025-2: 15155
```

修复后各学期长度各不相同，是各自的真实数据：

```
2026-2027-1: 15361
2025-2026-1: 15507
2025-2026-2: 16831
2024-2025-1: 7468
2024-2025-2: 7468
```

**正确做法**：第 1 页也要带 `currTeachCourseCode=%&currWeek=%&currYearterm=<学期>`。

**通用教训**：照抄 HAR 时要检查「不带参数的请求是否等价于带参数」。
如果服务端对缺省参数有隐含默认值，裸请求会静默返回错误的数据——
不报错，只是数据不对，最难排查。

### 无数据的学期不要凭空创建

枚举学年时往前推 4 年，会把入学前的学年也列出来。
如果不判断「是否真的抓到数据」就登记学期，学期下拉里会出现
点进去是空白的条目。

现在只登记**实际有 session** 的学期，并在 merge 时清理三无学期
（无课表、无成绩、无考试）。

## 4. 统一身份认证（金智 CAS）

### 入口

```
http://cas.swust.edu.cn/authserver/login?service=<业务系统回调>
http://cas.swust.edu.cn/authserver/logout
```

`Server: rump`（金智 RUMP 网关）。同时集成钉钉与微信登录。

### 登录表单（实测）

```html
<form method="post" id="fm1" autocomplete="off" th:object="${credential}">
```

| 字段 | 说明 |
| --- | --- |
| `username` | 学号 |
| `password` | 密码（**该部署未见 `pwdDefaultEncryptSalt`，走明文 POST**） |
| `captcha` | 图片验证码 |
| `execution` | Webflow 流程键 |
| `_eventId` | `submit` |
| `lm` | `usernameLogin` |
| `geolocation` | 空 |

验证码图片：`<img src="captcha" id="imgCode">`，相对路径解析为 `/authserver/captcha`。

### 已知服务端缺陷

实测该 CAS 返回的登录页是**未渲染的 Thymeleaf 模板**：

```html
<input type="hidden" name="execution" th:value="${flowExecutionKey}" />
```

`th:value` 没有被服务端替换，`execution` 实际为空。同页还有第二个表单（手机验证码登录），
带静态值 `<input type="hidden" name="execution" value="e1s1" />`（第二次请求时为 `e2s1`）。

代码因此对 `execution` 做三级兜底：已渲染值 → 静态表单值 → `e1s1`。
这不保证一定能登录，所以**新教务系统默认走密码直连**，CAS 只作为老教务/实验教务的通道。

---

## 5. 其他已确认的校内入口

| 用途 | 地址 |
| --- | --- |
| 一站式服务大厅 / 调停补课 | `https://mk.swust.edu.cn/` |
| 作息时间表 | `https://jwc.swust.edu.cn/zxsj/` |
| 科大校历 | `https://jwc.swust.edu.cn/kdxl/` |
| 自助打印 | `https://npm.swust.edu.cn/` |
| 超星尔雅 | `http://swust.fy.chaoxing.com/portal` |
| 智慧树 | `https://portals.zhihuishu.com/swust` |
| 教育质量与评估中心 | `http://pgzx.swust.edu.cn/` |

### 作息时间（已固化进 `lib/core/campus_time.dart`）

全天 5 个讲次，每讲次 2 节，每节 45 分钟：

| 讲次 | 节 | 时间 |
| --- | --- | --- |
| 第一讲 | 1 | 08:00–08:45 |
|  | 2 | 08:55–09:40 |
| 第二讲 | 3 | 10:00–10:45 |
|  | 4 | 10:55–11:40 |
| 第三讲 | 5 | 14:00–14:45 |
|  | 6 | 14:55–15:40 |
| 第四讲 | 7 | 16:00–16:45 |
|  | 8 | 16:55–17:40 |
| 第五讲 | 9 | 19:00–19:45 |
|  | 10 | 19:55–20:40 |

考试 5 个场次，每场 100 分钟：08:00–09:40 / 10:00–11:40 / 14:00–15:40 / 16:00–17:40 / 19:00–20:40。
晚自习：20:40–22:00。

---

## 6. 网络注意事项

- 四个系统**全部只提供 HTTP 或校内自签证书**。系统里若开着全局代理，`*.swust.edu.cn` 会变成 502 Bad Gateway。
  应用因此默认设置 `findProxy = DIRECT` 直连，且 `ProxyOverride` 里本来就包含 `*swust.edu.cn`。
- `.NET` 的 `HttpWebRequest` 会读 `HTTP_PROXY` 环境变量，`curl` 也读；排查时记得加 `--noproxy '*'`。
- `dean.swust.edu.cn` 本身无 A 记录，只有子域 `sjjx.dean.swust.edu.cn`、`matrix.dean.swust.edu.cn` 可解析。
