param(
  [string]$Phone = '',
  [string]$Code = '',
  [string]$Serial = '320244685900',
  [string]$Package = 'cn.gridnova.campus.debug',
  # 只走界面到「填号」为止，用非法号码触发校验提示，不真的发短信
  [switch]$DryNavigate,
  [switch]$RunFullSync
)
$ErrorActionPreference = 'Stop'
$adb = 'C:\Users\876762330\AppData\Local\Android\Sdk\platform-tools\adb.exe'
function Shot($name) {
  $path = "build/b3-login/$name.png"
  New-Item -ItemType Directory -Force -Path 'build/b3-login' | Out-Null
  & $adb -s $Serial exec-out screencap -p > $path
  return $path
}
function Tap($x, $y) { & $adb -s $Serial shell input tap $x $y | Out-Null; Start-Sleep -Milliseconds 700 }
function TypeText($text) { & $adb -s $Serial shell input text $text | Out-Null; Start-Sleep -Milliseconds 500 }

Write-Output '== 打开 设置 → 登录与同步 =='
& $adb -s $Serial shell am force-stop $Package | Out-Null
& $adb -s $Serial shell am start -n "$Package/cn.gridnova.campus.MainActivity" | Out-Null
Start-Sleep -Seconds 13
Tap 622 1522        # 设置 tab
Start-Sleep -Seconds 4
Tap 360 878         # 登录与同步
Start-Sleep -Seconds 6
Shot '01-sources' | Out-Null
Tap 360 683         # 手机号登录
Start-Sleep -Seconds 4
Shot '02-login-sheet' | Out-Null

# 手机号输入框（720x1612 版式：y≈1067）
Tap 360 1067
if ($DryNavigate) {
  TypeText '123'
  Start-Sleep -Milliseconds 800
  & $adb -s $Serial shell input keyevent KEYCODE_BACK | Out-Null   # 收起键盘，否则按钮被挡
  Start-Sleep -Milliseconds 800
  Tap 589 1277      # 获取动态码
  Start-Sleep -Seconds 4
  Shot '03-dry-validation' | Out-Null
  Write-Output '已用非法号码触发校验（不会发短信）；截图 build/b3-login/03-dry-validation.png'
  exit 0
}
if (-not $Phone) { throw '需要 -Phone（或用 -DryNavigate 只验界面）' }
TypeText $Phone
Start-Sleep -Milliseconds 800
& $adb -s $Serial shell input keyevent KEYCODE_BACK | Out-Null
Start-Sleep -Milliseconds 800
Write-Output '== 请求动态码 =='
Tap 589 1277
Start-Sleep -Seconds 6
Shot '04-code-sent' | Out-Null
if (-not $Code) { Write-Output '已请求动态码；把收到的 6 位码用 -Code 再跑一次（或告诉我）'; exit 0 }

Write-Output '== 填码并登录 =='
Tap 237 1277       # 动态码输入框
TypeText $Code
Start-Sleep -Milliseconds 800
Tap 360 1414       # 登录
Start-Sleep -Seconds 12
Shot '05-after-login' | Out-Null

if ($RunFullSync) {
  Write-Output '== 触发全量同步 =='
  Shot '06-before-sync' | Out-Null
  # 登录与同步页的「全量同步」按钮在登录卡下方；点两次失败则用滚动兜底
  Tap 360 1200
  Start-Sleep -Seconds 20
  Shot '07-syncing' | Out-Null
  Start-Sleep -Seconds 25
  Shot '08-after-sync' | Out-Null
}
Write-Output ('证据目录 build/b3-login/')