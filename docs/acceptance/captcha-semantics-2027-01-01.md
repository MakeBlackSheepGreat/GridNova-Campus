# 验证码语义与风控修复验收（2027-01-01）

## 结论：此前的「教务要求图形验证码」是探测器误报

`captcha_jwglxt` 的置位依据是：`xbsy_cxJsxsMenuList.html` 响应里存在 `<img ... captcha>` 元素。
会话失效时该请求会被 302 到统一身份认证登录页，而登录页本身含
`<img src="captcha" id="imgCode" class="imgCode fl">`（密码登录的图片验证码位）。

实测（桌面 UA，未带 Cookie）：

| 探测 | 结果 |
| --- | --- |
| `GET https://jwxt.swust.edu.cn/xbsy/xbsy_cxJsxsMenuList.html` | 302 → `cas.swust.edu.cn/authserver/login`，200，31481 字节 |
| 旧正则 `<img[^>]*(src|id|class)=["'][^"']*captcha` 命中 | **1 次**（登录页的 imgCode） |
| 登录页是否含短信表单标记 `dynamicCode` | **是**（2 处） |

即：该标志真正表达的是**会话失效被重定向到登录页**，不是教务在要图形验证码。
此前界面上「需要验证码：统一身份认证要求图形验证码」的文案因此是错的。

## 已核实的真实验证码链路（CAS）

| 项 | 值 | 证据 |
| --- | --- | --- |
| 图片地址 | `https://cas.swust.edu.cn/authserver/captcha` | 200，`image/jpeg`，1613 字节，JPEG 魔数 `ffd8ffe0` |
| 表单字段名 | `captcha` | 登录页 `<input type="text" name="captcha" placeholder="请输入图片验证码">` |
| 会话依赖 | 需先 GET 登录页拿 `SESSION` Cookie | 登录页返回 `route`、`SESSION` 两个 Cookie |

## 改动

| 项 | 内容 | 位置 |
| --- | --- | --- |
| ① | `rejectCaptcha` 文案改为「动态码错误或已过期，请重新点击「获取动态码」后重试」 | 插件 0.3.9 |
| ④ | 删除 0.3.8 的临时诊断步骤 | 插件 0.3.9 |
| ③ | 整组同步失败后 30 秒冷却，期间再次触发直接返回 | 宿主 `86e32e3` |
| ②底座 | `request` 支持 `responseType: base64` | 宿主 `5c39ec9` |
| ②底座 | `request` 支持 `whenVar`（为假整步跳过、不发请求） | 宿主 `026ea0b` |
| ② | 6 个 jwglxt 流程：删掉误报的验证码取图链路，改为「登录页标记 `dynamicCode` → 会话失效」判定，`captcha_jwglxt` 恒写 false，详情文案统一为「登录状态已失效，请重新验证手机号」 | 插件 0.4.1 |
| ② | 登录流程接入已核实的真验证码链路：错误文案命中「图片验证码 / 验证码错误 / 验证码不能为空 / 验证码不正确」时，取 `authserver/captcha` → `captcha` 弹窗 → 带 `captcha` 字段重放登录 | 插件 0.4.1 |

## 回归证据

`test/captcha_semantics_test.dart`（新增）：用真实登录页结构喂 `syncJwglxtGrades`，断言

- `detail_jwglxt` == 「登录状态已失效，请重新验证手机号」（不再出现「需要验证码」）
- `captcha_jwglxt` == false（误报消除）
- 全程没有任何指向 captcha 的请求（不再白打取图请求）

设备：插件 `activeVersion=0.4.1`，同步后 `state_jwglxt=success`、`captcha_jwglxt=false`。

## 仍然未覆盖

CAS 短信登录目前从未真正要求过图片验证码（多次真实登录 `state=success`），因此 0.4.1 的
真验证码分支只有在风控真的触发时才会被执行；该分支的可执行性已由流程结构与端点实测保证，
但缺一次真实触发留下的证据。
