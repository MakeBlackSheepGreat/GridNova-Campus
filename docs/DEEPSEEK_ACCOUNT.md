# DeepSeek 官方账号登录（对齐 DeepSeek Harness）

> 结论来源：本机安装的 DeepSeek Harness `0.4.0-rc.1`（`app.asar` 内 `@deepseek-ai/dsh-deepseek-account` 包的 `src/index.ts`、`src/protocol.ts`、`src/client-metadata.ts`）逐行核对。
> 本文只记录协议事实与本机实现映射，不含任何真实账号、token 或 Cookie。

## 1. 结论

DSH 的「登录 DeepSeek 官方账号」不是密码登录，也不走 DeepSeek 开放平台的 API Key，而是：

**PKCE（S256）+ 本机回环 HTTP 回调 + 平台换取授权 token**，之后所有请求用 `x-dsh-auth-token` 请求头代替 `Authorization`。

| 要素 | 值 |
| --- | --- |
| 平台源 | `https://platform.deepseek.com` |
| 推理源 | `https://api.deepseek.com`（`/anthropic/v1/messages`、`/models`） |
| Harness 源 | `https://harness.deepseek.com`（通知、对话历史导出） |
| 授权 token 头 | `x-dsh-auth-token` |
| 回调地址 | `http://127.0.0.1:<端口>/oauth/callback`（仅 localhost/127.0.0.1/[::1] + 明确端口） |
| token 生命周期 | 无过期时间、无 refresh；401 或业务码 `40003` 即视为失效，本地清除 |

## 2. 三步握手

### 2.1 发起（auth_init）

`POST {platform}/auth-api/v0/dsh/auth_init`

```json
{
  "code_challenge": "<base64url(sha256(verifier))，无填充>",
  "code_challenge_method": "S256",
  "state": "<32 字节随机 base64url>",
  "redirect_uri": "http://127.0.0.1:41555/oauth/callback",
  "locale": "zh_CN",
  "login_source": "web"
}
```

必须的请求头（DSH 的 `platformClientHeaders`）：

| 头 | 值 |
| --- | --- |
| `content-type` | `application/json` |
| `x-client-bundle-id` | 空串（有意保留） |
| `x-client-platform` | `web` 或 `desktop-win` / `desktop-mac` / `desktop-linux` |
| `x-client-version` | account 包版本，当前 `0.4.0-rc.1` |
| `x-client-locale` | `zh_CN` / `en_US` |
| `x-client-timezone-offset` | 时区偏移秒数，如 `28800` |

**不要**自定义 `User-Agent`——DSH 不发。

响应：`{ authorize_url, authorize_id, expires_in }`。`authorize_url` 必须校验：origin 等于平台源、path 等于 `/dsh/authorize`、无 username/password/hash。

### 2.2 浏览器回调

把 `authorize_url` 交给系统浏览器。用户登录后平台回跳 `redirect_uri?code=…&state=…`，本机服务器必须校验：

1. 方法为 `GET`、路径为 `/oauth/callback`；
2. `code` 与 `state` 各只出现一次且非空；
3. `state` 与本地值定长常量时间比较；
4. 只消费一次：重复回调返回 `410`，非法重定向返回 `400`。

### 2.3 兑换（auth_exchange）

`POST {platform}/auth-api/v0/dsh/auth_exchange`

```json
{
  "code": "<回调里的 code>",
  "code_verifier": "<原 verifier>",
  "redirect_uri": "<与 init 完全一致>",
  "device_id": "<本机持久化 UUIDv4>",
  "device_model": "android-arm64",
  "os_version": "<系统版本>"
}
```

响应：`{ token, authorized_url, user? }`。`token` 必须匹配 `^[\x21-\x7e]+$`，以 `dsh_mock_` 开头的假 token 必须拒绝。成功后本机回调可 302 到 `{platform}/dsh/authorized?login_source=<同 init>`。

## 3. 拿到 token 之后

| 用途 | 请求 |
| --- | --- |
| 模型推理 | `POST https://api.deepseek.com/anthropic/v1/messages`，头 `x-dsh-auth-token` + `x-client-platform` + `x-client-version` |
| 账号资料 | `GET {platform}/auth-api/v0/users/current` |
| 余额 | `GET {platform}/api/v0/users/get_user_summary` |
| 退出 | `POST {platform}/auth-api/v0/users/logout` |
| 通知 | `GET {platform}/api/v0/users/notifications/list`（本应用暂未接入） |

所有响应统一信封：`{ code: 0, data: { biz_code: <int>, biz_data: <payload> } }`。`biz_code != 0` 是失败；`code: 40003` 或 HTTP 401 表示 token 失效。

## 4. 与 DSH 的差异说明（本应用实现）

- DSH 的回调由它的 Host WebServer 承担，只允许带端口的本机回环地址；本应用在 `dart:io` 里临时 `HttpServer.bind(loopbackIPv4, 0)`，端口随机，握完即关。
- DSH 没有 `auth_cancel` 这个 HTTP 端点，取消是纯本地行为；本应用同样只做本地取消（关服务器、丢弃 attempt）。
- `x-client-version` 跟随 DSH account 包版本，不冒充其他客户端。
- 凭据存储：Android/iOS/桌面走 `flutter_secure_storage`，OpenHarmony 无该插件时退化为应用私有目录文件（与保险库同级的 `gridnova_campus/` 目录）。

## 5. 真机验证（2026-12-29，AVD `gridnova_api36`）

| 步骤 | 结果 |
| --- | --- |
| AI 助手（工作台）→ 模型提供商切到 `DeepSeek 官方 API` → 「DeepSeek 官方账号」卡片 | 未登录态显示说明、「登录 DeepSeek 官方账号」与「改用 API Key」两个入口 |
| 点「登录 DeepSeek 官方账号」 | 应用在 `127.0.0.1:<随机端口>` 起一次性回调服务，`auth_init` 返回 `authorize_url`，系统浏览器（Chrome）打开 `platform.deepseek.com` 的 Harness 授权页（页面顶部提示「首次登录 DeepSeek Harness」，正文为手机号 + 验证码登录） |
| 回到应用 | 等待态显示「已在浏览器打开授权页 / 完成登录后回到应用」+「剩余 09:25 有效」倒计时 +「重新打开浏览器」「取消」 |
| 点「取消」 | 回到未登录态并就地提示「已取消 DeepSeek 账号登录，可随时重新发起」，回环端口关闭，无 FATAL 日志 |

真实账号的最后一步（收短信验证码）由用户本人在浏览器完成；登录成功后应用会自动切到账号模式并显示昵称、issuer 与余额。

## 6. 已知限制

- `auth_init` 实测可用（最小请求头即返回 `200` 与 `authorize_url`，`expires_in` 为 600 秒）。短时间连续发起会被风控返回 `429 Request Blocked`，客户端单列为「请求过于频繁，请稍后重试」并做一次退避重试，不无限重试。
- 信封是两层：顶层 `code` 之后还有 `data.biz_code` / `data.biz_data`，判定成功要看 `data.biz_code == 0`。
- 该流程需要用户在系统浏览器里完成登录，无法在自动化测试中跑通真实兑换；单测用本地假平台覆盖协议字段与状态机。
