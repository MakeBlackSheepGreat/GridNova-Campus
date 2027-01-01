param(
  [Parameter(Mandatory=$true)][string]$Version,
  [string]$Serial = '320244685900',
  [string]$Package = 'cn.gridnova.campus.debug',
  # 期望来源前缀：正式发版应为 'https://'（商店）；本地离线验证可用 'local://'
  [string]$ExpectSourcePrefix = '',
  # 换发布者重装会按 D-32 清掉会话（属预期）；正式发版应保持会话，缺了就是回归
  [switch]$AllowMissingSession
)
$ErrorActionPreference = 'Stop'
$adb = 'C:\Users\876762330\AppData\Local\Android\Sdk\platform-tools\adb.exe'
$base = "/data/data/$Package/files/gridnova_campus"
$fail = 0
function Check($name, $ok, $detail) {
  if ($ok) { Write-Output "PASS  $name  $detail" } else { Write-Output "FAIL  $name  $detail"; $script:fail++ }
}
function ReadFile($path) {
  $out = & $adb -s $Serial shell "run-as $Package cat $path" 2>&1
  return ($out -join "`n")
}

Write-Output "== 插件发版设备断言（$Version）=="

$registry = ReadFile "$base/plugin_store/marketplace/registry.json"
if (-not $registry) { Write-Output 'FAIL  读不到 registry.json（包名或设备不对）'; exit 1 }
$active = [regex]::Match($registry, '"activeVersion":"([^"]+)"').Groups[1].Value
$source = [regex]::Match($registry, '"source":"([^"]+)"').Groups[1].Value
$enabled = [regex]::Match($registry, '"enabled":(true|false)').Groups[1].Value
$previous = [regex]::Match($registry, '"previousVersion":"([^"]+)"').Groups[1].Value

Check 'activeVersion' ($active -eq $Version) "期望 $Version，实际 $active"
Check 'enabled' ($enabled -eq 'true') "期望 true，实际 $enabled"
if ($ExpectSourcePrefix) {
  Check 'source 前缀' ($source.StartsWith($ExpectSourcePrefix)) "期望以 $ExpectSourcePrefix 开头，实际 $source"
} else {
  Write-Output "INFO  source  $source（未指定 -ExpectSourcePrefix，不判定）"
}
Write-Output "INFO  previousVersion  $previous"

$pkgDir = "$base/plugin_store/marketplace/packages/cn.swust.campus-v2"
$listing = (& $adb -s $Serial shell "run-as $Package ls $pkgDir" 2>&1) -join "`n"
Check '已安装制品' ($listing -match [regex]::Escape("$Version.gnplugin")) "packages 目录含 $Version.gnplugin"
Check '签名文件' ($listing -match [regex]::Escape("$Version.gnplugin.sig.json")) 'sig.json 在位'

$state = ReadFile "$base/plugin_state/cn.swust.campus-v2/state.json"
Check '插件状态' ([bool]$state) 'state.json 可读（升级不丢状态）'
$session = (& $adb -s $Serial shell "run-as $Package ls $base" 2>&1) -join "`n"
if ($AllowMissingSession) {
  Write-Output "INFO  会话文件  plugin_sessions.sbk 在位=$([bool]($session -match 'plugin_sessions\.sbk'))（已允许缺失）"
} else {
  Check '会话文件' ($session -match 'plugin_sessions\.sbk') 'plugin_sessions.sbk 在位（登录态可恢复）'
}

$appPid = (& $adb -s $Serial shell pidof $Package 2>&1) -join ''
Check '进程存活' ([bool]($appPid -match '\d+')) "pid=$appPid"
$crashes = (& $adb -s $Serial logcat -d -t 400 2>&1 | Select-String 'FATAL EXCEPTION|AndroidRuntime.*FATAL') -join "`n"
Check '无致命崩溃' ([string]::IsNullOrWhiteSpace($crashes)) '最近 400 行 logcat 无 FATAL EXCEPTION'

if ($fail -eq 0) { Write-Output '== 全部通过 =='; exit 0 } else { Write-Output "== $fail 项失败 =="; exit 1 }
