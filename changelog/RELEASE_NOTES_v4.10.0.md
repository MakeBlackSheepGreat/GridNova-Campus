# v4.10.0

日程管理可以外接给应用外的 AI 了。走 MCP 协议，Claude Desktop、Cursor
这类客户端填个地址就能读写这里的日程。

## 一、五个工具

| 工具 | 作用 |
|---|---|
| `calendar_list` | 按时间范围查，不传就是最近 30 天 |
| `calendar_create` | 标题 + 开始时间，可带地点和提醒 |
| `calendar_update` | 按 id 改，只动传进来的字段 |
| `calendar_delete` | 按 id 删 |
| `calendar_free_slots` | 查某天哪些时段空着，**已扣掉课程** |

最后一个是我觉得最有意思的：外部 AI 问「周三下午能不能安排个会」，
它会自己调 `calendar_free_slots` 拿到 08:00–11:00、12:00–22:00 两段空闲，
再决定放哪儿。不用你手动报课程表。

## 二、为什么是 HTTP 不是 stdio

标准 MCP 的桌面场景用 stdio：客户端启动子进程，走标准输入输出。
手机上做不到——没有「父进程给我一对管道」这种东西。

所以用 Streamable HTTP：应用内起一个 HTTP 服务，客户端 POST 到 `/mcp`。
桌面端同样适用（连 `127.0.0.1`）。

## 三、安全

```
默认：只听 127.0.0.1，只有本机应用能连
可选：允许局域网 → 自动生成 28 位令牌
```

开局域网却没令牌 = 把日程挂到整个网段上，所以这种情况直接拒绝启动。
令牌每次开启重新生成，关掉服务就失效，不复用。

## 四、真机实测

`adb forward` 之后用 curl 走了一遍完整协议：

```
session = xltt3qtc6f3tdgh0vbaq3wdl1rdk
工具数: 5

=== calendar_create ===
{"created": {"title": "MCP 测试日程", "start": "2026-12-09T11:00",
  "location": "东八", "remindBeforeMinutes": 30}}

=== calendar_update（改标题+地点）===
{"updated": {"title": "被外部改了", "location": "图书馆"}}

=== calendar_delete ===
{"deleted": "ce-1796689510780773"}
```

然后从外部建了一条「外部AI排的会」，回到应用里，日历页的「我的日程」
里原样出现：

```
外部AI排的会          12/10 15:00–16:00
🔔 @东八 · 提前 15 分钟
```

**双向打通**：外部写入 → 落盘 → 界面刷新 → 提醒重排。

## 五、踩的三个坑（都写进注释了）

**「Transport already started」** — `server.connect()` 内部会 start，
再手动 start 一次就抛。

**「Server already initialized」** — 所有请求共用一个 transport 时，
第二个客户端连上来必然失败。改成每个会话一组 server + transport
（上限 8 个，超了踢最早的）。

**「unknown session」** — `transport.sessionId` 是在处理 initialize
**之后**才生成的。我在 `handleRequest` 之前读，拿到 null，会话就没登记。

## 六、客户端配置

设置页直接给了一段可复制的 JSON：

```json
{
  "mcpServers": {
    "gridnova": {
      "url": "http://127.0.0.1:8765/mcp"
    }
  }
}
```

开了局域网时自动带上 `Authorization: Bearer <token>`。

## 七、验证

- 协议层：`tools/mcp_smoke.ps1` + `mcp_smoke2.ps1`（真机 curl）
- 单测：298 个（新增 3 个 MCP 工具层测试）
- `flutter analyze` 无问题

## 八、还没做

- 只有日程，没有成绩、课表、考试这些工具
- 没有 OAuth，局域网模式只有静态令牌
- 服务只在前台稳定运行，切后台可能被系统限流
