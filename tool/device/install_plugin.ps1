param([string]$ZipName)
$adb='C:\Users\876762330\AppData\Local\Android\Sdk\platform-tools\adb.exe'
$dev='--device=320244685900'
& $adb -s 320244685900 shell am force-stop cn.gridnova.campus.debug
& $adb -s 320244685900 shell am start -n cn.gridnova.campus.debug/cn.gridnova.campus.MainActivity > $null
Start-Sleep -Seconds 13
$tmp = Join-Path $env:TEMP 'gn_tap.json'
function TapByDesc([string]$pat) {
  android layout $dev --output=$tmp | Out-Null
  $j = Get-Content $tmp -Raw
  $pattern = [char]34 + 'content-desc' + [char]34 + ':' + [char]34 + $pat + '[^' + [char]34 + ']*' + [char]34 + '[^}]*?' + [char]34 + 'bounds' + [char]34 + ':' + [char]34 + '\[(\d+),(\d+)\]\[(\d+),(\d+)\]' + [char]34
  $m = [regex]::Match($j, $pattern)
  if (-not $m.Success) { return $false }
  $x=[int](([int]$m.Groups[1].Value+[int]$m.Groups[3].Value)/2)
  $y=[int](([int]$m.Groups[2].Value+[int]$m.Groups[4].Value)/2)
  & $adb -s 320244685900 shell input tap $x $y
  return $true
}
TapByDesc '设置' | Out-Null; Start-Sleep -Seconds 4
TapByDesc '插件商店' | Out-Null; Start-Sleep -Seconds 5
TapByDesc '导入压缩包' | Out-Null; Start-Sleep -Seconds 8
android layout $dev --output=$tmp | Out-Null
$j = Get-Content $tmp -Raw
$idx = $j.IndexOf($ZipName)
if ($idx -lt 0) { 'file-not-listed'; exit 1 }
$seg = $j.Substring($idx, [Math]::Min(400, $j.Length - $idx))
$mb = [regex]::Match($seg, 'bounds' + [char]34 + ':' + [char]34 + '\[(\d+),(\d+)\]\[(\d+),(\d+)\]' + [char]34)
$fx=[int](([int]$mb.Groups[1].Value+[int]$mb.Groups[3].Value)/2)
$fy=[int](([int]$mb.Groups[2].Value+[int]$mb.Groups[4].Value)/2)
& $adb -s 320244685900 shell input tap $fx $fy
Start-Sleep -Seconds 10
$ok = TapByDesc '信任并'
"dialog=$ok"
Start-Sleep -Seconds 16
$reg = & $adb -s 320244685900 shell 'run-as cn.gridnova.campus.debug cat /data/data/cn.gridnova.campus.debug/files/gridnova_campus/plugin_store/marketplace/registry.json'
"activeVersion=" + ([regex]::Match(($reg -join ''),'"activeVersion":"([^"]+)"').Groups[1].Value)