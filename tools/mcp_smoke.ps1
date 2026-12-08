$ErrorActionPreference = 'Stop'
$base = 'http://127.0.0.1:8765/mcp'

function Call($sid, $payload) {
  $args_ = @('-s', '-X', 'POST', $base,
    '-H', 'Content-Type: application/json',
    '-H', 'Accept: application/json, text/event-stream')
  if ($sid) { $args_ += @('-H', "mcp-session-id: $sid") }
  $args_ += @('-d', $payload)
  $out = & curl.exe @args_ 2>&1
  # 去掉 SSE 的 event/data 前缀，取最后一行 JSON
  $line = $out | Where-Object { $_ -match '^data: ' } | Select-Object -Last 1
  if (-not $line) { $line = $out | Select-Object -Last 1 }
  return ($line -replace '^data: ', '')
}

# 1) initialize
$initPayload = '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"curl","version":"1"}}}'
$hdr = & curl.exe -s -D - -o NUL -X POST $base -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' -d $initPayload 2>&1
$sid = (($hdr | Where-Object { $_ -match 'mcp-session-id' }) -split ':')[1].Trim()
Write-Output "session = $sid"

# 2) initialized
Call $sid '{"jsonrpc":"2.0","method":"notifications/initialized"}' | Out-Null

# 3) tools/list
$listJson = Call $sid '{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
$tools = ($listJson | ConvertFrom-Json).result.tools
Write-Output "工具数: $($tools.Count)"
foreach ($t in $tools) { Write-Output "  - $($t.name)" }

# 4) calendar_create
$createArg = '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"calendar_create","arguments":{"title":"MCP 测试日程","start":"2026-12-09T11:00","end":"2026-12-09T12:00","location":"东八","remindBeforeMinutes":30}}}'
Write-Output ''
Write-Output '=== calendar_create ==='
Call $sid $createArg

# 5) calendar_list
Write-Output ''
Write-Output '=== calendar_list ==='
Call $sid '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"calendar_list","arguments":{}}}'

# 6) calendar_free_slots
Write-Output ''
Write-Output '=== calendar_free_slots (2026-12-09) ==='
Call $sid '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"calendar_free_slots","arguments":{"date":"2026-12-09"}}}'
