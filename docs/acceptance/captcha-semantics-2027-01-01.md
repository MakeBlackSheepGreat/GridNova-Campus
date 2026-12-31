# 验证码语义与风控修复验收（2027-01-01）

## 结论：此前判断有误，两类验证码被混为一谈

| 链路 | 是否出现图形验证码 | 依据 |
| --- | --- | --- |
| CAS 短信登录 | **从未出现** | 用真实动态码提交后 `diag.loginCaptcha` 为空，`state_jwglxt=success` |
| jwxt 抓取 | **确实出现过** | `captcha_jwglxt` 的置位条件是 jwxt 响应 HTML 里真实存在 `<img ... captcha>` 元素 |

因此此前每次登录失败的真实原因是**动态码超过 5 分钟有效期**（长脚本把发码与输码隔开十几分钟），不是图形验证码拦截。

## 改动

| 项 | 内容 | 位置 |
| --- | --- | --- |
| ① | `rejectCaptcha` 提示改为「动态码错误或已过期，请重新点击「获取动态码」后重试」 | 插件 0.3.9 |
| ② | jwxt 图形验证码：按标志位条件取图（`responseType: base64`）+ `captcha` 弹窗 | 插件 0.4.0 |
| ②底座 | `request` 支持 `responseType: base64` | 宿主 `5c39ec9` |
| ②底座 | `request` 支持 `whenVar`（为假则整步跳过、不发请求） | 宿主 `026ea0b` |
| ③ | 整组同步失败后 30 秒冷却，期间再次触发直接返回 | 宿主 `86e32e3` |
| ④ | 删除 0.3.8 的临时诊断步骤 | 插件 0.3.9 |

## 设备验收

- 插件装机版本：`0.4.0`（`activeVersion=0.4.0`）
- 正常同步：`state_jwglxt=success`、`captcha_jwglxt=false`，且 `w78CaptchaAnswer` 未生成 → 取图与弹窗在无验证码时**完全跳过**，同步零额外请求
- 宿主：`026ea0b`（含 `request.whenVar`）、`86e32e3`（含同步冷却）

## 未完成

图形验证码的**回带重试**尚未接线：需要知道 jwxt 用哪个请求消费验证码（菜单页 / 独立校验端点）以及参数名（`captcha` / `validateCode`）。当前 `captcha_jwglxt=false` 无法观察，等它再次出现时抓真实响应后补齐。
