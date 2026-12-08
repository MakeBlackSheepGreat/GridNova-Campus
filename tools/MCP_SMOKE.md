# MCP 冒烟测试

真机上把 MCP 协议完整跑一遍。比单元测试有说服力——走的是和应用外
AI 客户端一模一样的 HTTP + SSE 路径。

## 前置

1. 应用里打开：设置 → MCP 服务 → 开启
2. 转发端口：

```powershell
adb forward tcp:8765 tcp:8765
```

## 跑

```powershell
pwsh -NoProfile -File tools/mcp_smoke.ps1   # initialize → tools/list → create → list → free_slots
pwsh -NoProfile -File tools/mcp_smoke2.ps1  # update → delete → 删后复查
```

## 通过的样子

```
session = xltt3qtc6f3tdgh0vbaq3wdl1rdk
工具数: 5
  - calendar_list
  - calendar_create
  - calendar_update
  - calendar_delete
  - calendar_free_slots
```

## 踩过的坑（脚本里已经处理）

- **每个会话一个 transport**。共用一个会让第二个客户端收到
  `Server already initialized`。
- **sessionId 在 `handleRequest` 之后才有**。在它之前读一定是 null，
  于是会话没登记，下一次请求就 `unknown session`。
- **`connect()` 内部会 start transport**，别再手动 start，否则
  `Transport already started`。
