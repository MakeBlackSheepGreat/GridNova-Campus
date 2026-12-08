$ErrorActionPreference = 'Stop'
$base = 'http://127.0.0.1:8765/mcp'

function Call($sid, $payload) {
  $a = @('-s','-X','POST',$base,'-H','Content-Type: application/json','-H','Accept: application/json, text/event-stream')
  if ($sid) { $a += @('-H', "mcp-session-id: $sid") }
  $a += @('-d', $payload)
  $out = & curl.exe @a 2>&1
  $line = $out | Where-Object { $_ -match '^data: ' } | Select-Object -Last 1
  if (-not $line) { $line = $out | Select-Object -Last 1 }
  return ($line -replace '^data: ', '')
}

$initPayload = '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"curl","version":"1"}}}'
$hf = "$env:TEMP\h3.txt"
& curl.exe -s -D $hf -o NUL -X POST $base -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' -d $initPayload
$sid = ((Get-Content $hf | Where-Object { $_ -match 'mcp-session-id' }) -split ':')[1].Trim()
Call $sid '{"jsonrpc":"2.0","method":"notifications/initialized"}' | Out-Null

# 取现有 id
$list = (Call $sid '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"calendar_list","arguments":{}}}' | ConvertFrom-Json)
$inner = $list.result.content[0].text | ConvertFrom-Json
$id = $inner.events[0].id
Write-Output "目标 id = $id"

Write-Output ''
Write-Output '=== calendar_update（改标题+地点）==='
$u = '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"calendar_update","arguments":{"id":"' + $id + '","title":"被外部改了","location":"图书馆"}}}'
(Call $sid $u | ConvertFrom-Json).result.content[0].text

Write-Output ''
Write-Output '=== calendar_delete ==='
$d = '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"calendar_delete","arguments":{"id":"' + $id + '"}}}'
(Call $sid $d | ConvertFrom-Json).result.content[0].text

Write-Output ''
Write-Output '=== 删除后再 list ==='
(Call $sid '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"calendar_list","arguments":{}}}' | ConvertFrom-Json).result.content[0].text
