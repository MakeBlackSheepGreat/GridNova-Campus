param(
  [Parameter(Mandatory=$true)][string]$Version,
  [string]$KeyPath = '',
  [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$repo = Join-Path $root 'third_party/swust_plugins_repo'
$pluginDir = Join-Path $repo "plugins-v2/cn.swust.campus-v2/$Version"
if (-not (Test-Path $pluginDir)) { throw "插件目录不存在：$pluginDir" }
Push-Location $root
try {
  Write-Output "[1/5] validate $Version"
  $env:PUB_CACHE = if ($env:PUB_CACHE) { $env:PUB_CACHE } else { 'C:\repo_cache\pub' }
  $v = dart run tool/plugin_sdk.dart validate $pluginDir 2>&1 | Out-String
  Write-Output ($v.Trim())
  if ($v -notmatch 'VALID') { throw 'validate 未通过' }
  $digest = [regex]::Match($v, 'digest=([0-9a-f]{64})').Groups[1].Value
  Write-Output "      digest=$digest"

  if (-not $DryRun) {
    if (-not $KeyPath) { throw '未提供 -KeyPath，正式签名必须使用发布者私钥' }
    if (-not (Test-Path $KeyPath)) { throw "私钥不存在：$KeyPath" }
    Write-Output '[2/5] pack + verify'
    $artifact = Join-Path $pluginDir 'plugin.gnplugin'
    $sig = Join-Path $pluginDir 'plugin.sig.json'
    $pub = Join-Path $pluginDir 'publisher.json'
    dart run tool/plugin_sdk.dart pack $pluginDir --key $KeyPath --out $artifact --signature $sig 2>&1 | ForEach-Object { Write-Output ('      ' + $_) }
    $verify = dart run tool/plugin_sdk.dart verify $artifact --signature $sig --publisher $pub 2>&1 | Out-String
    Write-Output ($verify.Trim())
    if ($verify -notmatch 'VERIFIED') { throw 'verify 未通过' }
  } else {
    Write-Output '[2/5] 跳过签名（DryRun）'
  }

  Write-Output '[3/5] 计算 catalog 条目'
  $catalogPath = Join-Path $repo 'catalog.json'
  $catalog = Get-Content $catalogPath -Raw | ConvertFrom-Json
  $plugin = $catalog.plugins | Where-Object { $_.id -eq 'cn.swust.campus-v2' } | Select-Object -First 1
  if (-not $plugin) { throw 'catalog 中没有 cn.swust.campus-v2 条目' }
  $manifest = Get-Content (Join-Path $pluginDir 'manifest.json') -Raw | ConvertFrom-Json
  $plugin.version = $Version
  $plugin.paths.artifact = "plugins-v2/cn.swust.campus-v2/$Version/plugin.gnplugin"
  $plugin.paths.signature = "plugins-v2/cn.swust.campus-v2/$Version/plugin.sig.json"
  $plugin.paths.publisher = "plugins-v2/cn.swust.campus-v2/$Version/publisher.json"
  $plugin.paths.readme = "plugins-v2/cn.swust.campus-v2/$Version/README.md"
  $plugin.features = @($manifest.features)
  if (-not $DryRun) {
    $artifactFile = Get-Item (Join-Path $pluginDir 'plugin.gnplugin')
    $sigJson = Get-Content (Join-Path $pluginDir 'plugin.sig.json') -Raw | ConvertFrom-Json
    $plugin.sizeBytes = $artifactFile.Length
    $plugin.sha256 = $sigJson.artifactDigest
  } else {
    $plugin.sizeBytes = 0
    $plugin.sha256 = $digest
  }
  $catalog.updatedAt = (Get-Date).ToString('yyyy-MM-dd')
  $outPath = if ($DryRun) { Join-Path $root 'build/catalog.dryrun.json' } else { $catalogPath }
  New-Item -ItemType Directory -Force -Path (Split-Path $outPath) | Out-Null
  $catalog | ConvertTo-Json -Depth 30 | Set-Content $outPath -Encoding utf8
  Write-Output "      写入 $outPath（version=$($plugin.version) size=$($plugin.sizeBytes) sha256=$($plugin.sha256.Substring(0,12))…）"

  Write-Output '[4/5] 仓库校验'
  Push-Location $repo
  try {
    python tools/validate_repo.py 2>&1 | ForEach-Object { Write-Output ('      ' + $_) }
    if (-not $DryRun) { python tools/validate_v2_chain.py --allow-regression 2>&1 | ForEach-Object { Write-Output ('      ' + $_) } }
  } finally { Pop-Location }

  Write-Output '[5/5] 后续（脚本不自动执行）'
  Write-Output '      - git add 插件目录 + catalog.json，提交并 push 双平台'
  Write-Output '      - 真机：卸载（保留数据）→ 从商店安装 → 断言 activeVersion 与来源'
} finally { Pop-Location }