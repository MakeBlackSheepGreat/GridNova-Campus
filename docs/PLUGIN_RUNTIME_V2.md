# 声明式 flow v2：认证会话与通用 HTTP（进行中）

> 状态：2026-12-22 第1切片。v1 保持兼容；v2 当前只开放 `prompt`、增强版 `request` 与 `parse_table`，验证码/RSA/AES/变量提取/数据写回将在后续切片加入。任何未实现的能力不得在插件清单或商店功能里标为已完成。

## 已实现（schemaVersion: 2）

### 通用 request

- `method`: GET/POST。
- `url`: 支持 `{{变量名}}` 占位符，变量按 URI 组件编码后替换；要求 HTTPS，运行经宿主 `originOf` 校验。
- `headers`: 可选对象，值支持 `{{var}}` 替换；代理拒绝 CR/LF、Host、Cookie、Set-Cookie、Content-Length、Connection 等保留头。
- `json`: 结构化 JSON 体；字符串内 `{{var}}` 保留数字/布尔类型（整串占位时）或做文本插值。
- `form`: application/x-www-form-urlencoded 字段模板，与 `json` 互斥；POST 必须提供其一。v2 的 JSON 响应不强制 `ok:true`（兼容学校 API 常见结构），由后续提取/断言步骤校验业务结果。
- `responseType`: json/html/text。
- `saveAs`: 响应正文变量（text/html 为字符串，json 为解析后的 JSON 值）。
- `saveStatusAs` / `saveHeadersAs` / `saveUrlAs`: 可选，把最终 HTTP 状态、清洗后的响应头和最终地址写入解释器私有变量；重定向后的 finalUri 只保存在变量中，不写入轨迹。

### 宿主会话与 Cookie

- `IoSessionNetworkTransport` 实现 `NetworkTransport`，Cookie Jar 存在宿主内存，按 `sessionKey`（插件 id#session）隔离。
- Cookie 只在宿主发请求时添加，不进入插件变量、响应头、工具结果或 broker trace。
- 手动跟随重定向最多 `maxRedirects`（默认 5）；跨源重定向会移除 Authorization/Referer/Origin/X-CSRF 类请求头；303 或 302/301 POST 按浏览器语义改 GET。
- 响应体上限默认 2 MiB；超时、TLS、网络、重定向缺失/超限使用稳定 `SESSION_TRANSPORT_*` 错误码。

## 尚未实现

- `captcha` 挑战回调、`prompt` 图片/验证码渲染与宿主 UI；
- `rsa_encrypt` / `aes_encrypt` 等密码预处理操作码；
- HTML/JSON 路径提取、正则/断言与业务失败判断；
- 通用数据映射（课表/成绩/考试）与 AppState 写回；
- 在应用内实际打开已安装第三方声明式插件并运行认证流程的正式入口；
- 西南科技大学 CAS/教务流程的纯 JSON 重写与签名发布。

## 证据

- `test/declarative_flow_v2_test.dart`：表单模板、请求头、URL 变量、JSON 响应、非法模板/头/体内存拒绝；
- `test/io_session_network_transport_test.dart`：真实本地 HTTP 回环，验证 Set-Cookie 留宿主、302 跟随、finalUri、跨会话隔离、不安全/超限重定向拒绝；
- `test/external_runtime_probe_test.dart`：v1 原探针全部保持通过。
