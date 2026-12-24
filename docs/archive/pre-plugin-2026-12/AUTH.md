# 统一身份认证接入说明（已归档）

> 归档说明（2026-12-24）：本文记录外置前的统一认证实测协议，属于历史原生实现资料，已不对应当前 `lib/` 实现，仅作协议历史资料。
> 迁移记录见 [P10 外置清单](../../plans/P10-inventory.md)；校内认证实现已迁出主干并归档在统一插件仓库 `sources/swust-auth/`；现行边界见 [PRODUCT_EDITION.md](../../PRODUCT_EDITION.md) 与 [ARCHITECTURE_REVIEW.md](../../plans/ARCHITECTURE_REVIEW.md)。
> 学校四套教务系统都没有独立账号密码，全部走这里。

---

## 一、为什么必须走统一认证

访问任意一个教务入口，都会被 302 到同一个地方：

```
GET  https://jwxt.swust.edu.cn/xtgl/login_slogin.html
  302 → https://jwxt.swust.edu.cn/sso/zfiotlogin
  302 → http://cas.swust.edu.cn/authserver/login?service=https%3A%2F%2Fjwxt.swust.edu.cn%2Fsso%2Fzfiotlogin
```

同理：

| 业务系统 | service 参数 |
| --- | --- |
| 新教务（正方 jwglxt） | `https://jwxt.swust.edu.cn/sso/zfiotlogin` |
| 老教务（矩阵 ColdFusion） | `https://matrix.dean.swust.edu.cn/acadmicManager/index.cfm?event=studentPortal:DEFAULT_EVENT` |
| 实验教务（正方 AEXP） | `https://sjjx.dean.swust.edu.cn/swust/` |
| 一站式大厅 | `https://soa.swust.edu.cn/` |

**结论**：不需要为每个系统保存账号密码，只需要**一份 CAS 会话**。

---

## 二、登录方式由 User-Agent 决定

这是最容易踩坑的地方。同一个 URL，不同 UA 返回完全不同的页面：

| UA | 页面大小 | 可用登录方式 |
| --- | --- | --- |
| PC（Windows Chrome 126） | 31 KB | 微信扫码、钉钉扫码、账号密码、手机动态码 |
| 移动（Android Chrome 126） | **7 KB** | **仅手机号 + 短信动态码** |

### PC 页面的扫码实现

```js
appid: '<WECHAT_APPID>',   // 微信开放平台网站应用，实际值在页面 JS 里
scope: 'snsapi_login'
```

> 注：这里刻意不写真实的 AppID。它是学校微信开放平台应用的公开标识，
> 本身不能用来伪造登录，但会被 GitHub Secret Scanning 判为敏感信息并告警。
> 需要时从 CAS 登录页的源码里自行查看。

流程是 `POST /authserver/saveState` 登记 state → 用 `WxLogin` 内嵌 iframe 生成二维码 →
用户用微信扫 → 微信回调 → CAS 校验 state 后建立会话。

**这条路本地软件走不通**：二维码必须在微信客户端里扫，回调也要落到微信的服务器。

### 移动页面的短信登录（本项目采用）

```html
<form method="post" id="fm2">
  <input type="hidden" name="execution" value="e1s1">
  <input type="hidden" name="_eventId" value="submit">
  <input type="hidden" name="lm" value="dynamicLogin">
  <input type="tel"  name="username"    id="phone"       maxlength="11">
  <input type="text" name="dynamicCode" id="dynamicCode" maxlength="8">
</form>
```

注意 `execution` 是**静态的 `e1s1`**——这个部署的 Webflow 键没有随机化。

**所以本项目统一使用移动 UA**：四端（Windows / Android / iOS / 鸿蒙）都伪装成移动端，
只为拿到那个短信登录表单。认证结束后，访问业务系统时再切回 PC UA，以拿到结构规整的桌面页面。
Session 层因此支持**按请求覆盖 UA**。

---

## 三、实测接口

### 1. 查询短信登录是否可用

```
GET /authserver/getMobileSmsLoginSetting
```

```json
{"success":true,"access_token":null,"openid":null,"nickname":null,"unionid":null,
 "headimgurl":null,"msg":"","mobile":null,"bind":true}
```

`bind: true` 表示该会话可以走短信登录。若为 `false`，服务端会提示"移动端短信登录已关闭，请使用电脑端登录"。

### 2. 下发短信动态码

```
POST /authserver/getDynamicCode
Content-Type: application/x-www-form-urlencoded

mobile=13800138000
```

```json
{"success":true,"msg":"动态码已发送"}
```

前端有 60 秒倒计时，服务端也可能限制频率。**这会真的发一条短信**，界面必须先让用户确认手机号。

### 3. 提交登录

```
POST /authserver/login
Content-Type: application/x-www-form-urlencoded

username=13800138000
dynamicCode=123456
execution=e1s1
_eventId=submit
lm=dynamicLogin
geolocation=
```

成功表现为：

```
HTTP/1.1 302
Location: https://jwxt.swust.edu.cn/sso/zfiotlogin?ticket=ST-xxxxx
```

失败则 200 并停留在登录页，页面里带错误文案。

### 4. 注销

```
GET /authserver/logout
```

### 5. 账号密码通道（备用）

页面里仍保留 `lm=usernameLogin` + `username` + `password` + `captcha`。
有些账号可能仍可用密码登录，历史实现中的 `UnifiedAuthService.loginWithPassword`
保留了这条路径，但**主路径是短信**。

---

## 四、票据 Cookie 与「畅行无阻」

登录成功后，CAS 会下发会话 Cookie（金智标准名为 `CASTGC`，但**本实现不硬编码这个名字**）：

- 会话层捕获**所有** `Set-Cookie`，存进 `CookieJar`
- 之后访问任意 `cas.swust.edu.cn/authserver/login?service=X`，只要 CAS 会话有效，
  就会直接 `302 → X?ticket=ST-...`，业务系统校验票据后下发自己的 `JSESSIONID`
- 因为 `CookieJar` 按域名匹配，同一个 `AcademicSession` 能同时持有 `cas.`、`jwxt.`、
  `matrix.`、`sjjx.` 各自的 Cookie

这就是「登录一次，短时间内畅行无阻」的实现方式。

```dart
final auth = UnifiedAuthService(session: session);

// 一次登录
await auth.loginWithSms(phone: '138xxxxxxxx', code: '123456', service: CasServices.jwglxt);

// 后续任意系统都只是"换票据"，不再要求输入验证码
await auth.ensureService(CasServices.matrix);
await auth.ensureService(CasServices.aexp);
```

会话有效期：实测数小时到数天（取决于服务端 TGT 的 maxAge 与空闲超时）。
过期后 `ensureService` 会返回「会话已失效，需要重新登录」，界面引导用户重新验证手机号。

---

## 五、会话落盘

```dart
class CampusAccount {
  final String phone;                          // 手机号
  final List<Map<String, dynamic>> cookies;    // 全部会话 Cookie
  final DateTime? lastAuthAt;
}
```

它和课表、成绩一起，被 AES-256-GCM 加密进 `vault.sbk`。
**Cookie 等价于登录态**，所以它和密码一样属于必须加密的内容——这也是为什么本项目
不接受"明文存 Cookie 到 SharedPreferences"这种做法。

---

## 六、已知限制

1. **短信登录依赖手机号已在系统绑定**。未绑定的话 `getMobileSmsLoginSetting` 会返回 `bind:false`，
   用户需要先去网页端绑定手机号。
2. **微信扫码未实现**。技术上是"内嵌 WebView 让用户扫"，但那需要引入 webview 插件并处理
   微信回调页，收益不大，暂不做。
3. **CAS 登录页存在服务端缺陷**：`th:value="${flowExecutionKey}"` 未被 Thymeleaf 渲染。
   代码对 `execution` 做了三级兜底（已渲染值 → 正则抓静态值 → `e1s1`）。
   该部署的短信表单正好是静态 `e1s1`，所以目前可用；若学校修了这个模板，兜底逻辑仍能取到真实值。
