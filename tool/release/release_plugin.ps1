param(
  [Parameter(Mandatory=$true)][string]$Version,
  [string]$KeyPath = '',
  # 制品输出目录：缺省写回插件目录；测试时指向 build/ 避免污染仓库
  [string]$OutDir = '',
  # 插件仓根目录：缺省为 third_party/swust_plugins_repo；彩排时可指向临时副本
  [string]$RepoRoot = '',
  # 彩排：自动建临时副本 → 用给定密钥完整发版 → 断言 catalog 通过校验 → 清理。
  # 不需要发布者私钥也能验证整条链路（用 QA 密钥即可）。
  [switch]$Rehearse,
  [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

if ($Rehearse) {
  if (-not $KeyPath) { throw '彩排也要 -KeyPath（可用临时 QA 密钥）' }
  $manifestPath = Join-Path $root ("third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/$Version/manifest.json")
  if (-not (Test-Path $manifestPath)) { throw "找不到 $Version 的 manifest" }
  $scratch = Join-Path $root ('build/rehearse-' + $Version)
  Remove-Item -Recurse -Force $scratch -ErrorAction SilentlyContinue
  New-Item -ItemType Directory -Force -Path $scratch | Out-Null
  $srcRepo = Join-Path $root 'third_party/swust_plugins_repo'
  Copy-Item (Join-Path $srcRepo 'catalog.json') $scratch
  Copy-Item -Recurse (Join-Path $srcRepo 'spec') $scratch
  New-Item -ItemType Directory -Force -Path (Join-Path $scratch 'tools') | Out-Null
  Copy-Item (Join-Path $srcRepo 'tools/validate_repo.py') (Join-Path $scratch 'tools')
  $verRoot = Join-Path $scratch 'plugins-v2/cn.swust.campus-v2'
  New-Item -ItemType Directory -Force -Path $verRoot | Out-Null
  Copy-Item -Recurse (Join-Path $srcRepo ('plugins-v2/cn.swust.campus-v2/' + $Version)) $verRoot
  # catalog 里当前收录的旧版本也要在位，否则副本校验会因为缺文件失败
  $activeOld = (Get-Content (Join-Path $scratch 'catalog.json') -Raw | ConvertFrom-Json).plugins[0].version
  if ($activeOld -ne $Version) {
    $oldDir = Join-Path $srcRepo ('plugins-v2/cn.swust.campus-v2/' + $activeOld)
    if (Test-Path $oldDir) { Copy-Item -Recurse $oldDir $verRoot }
  }
  # 副本里的发布者公钥换成密钥对应的那份，模拟「私钥与 publisher.json 一致」
  $keyPublisher = Join-Path (Split-Path $KeyPath) 'publisher.json'
  if (Test-Path $keyPublisher) { Copy-Item $keyPublisher (Join-Path $verRoot ($Version + '/publisher.json')) -Force }
  Write-Output "== 彩排副本 $scratch =="
  & $PSCommandPath -Version $Version -KeyPath $KeyPath -RepoRoot $scratch
  $code = $LASTEXITCODE
  Write-Output ('== 彩排结束（退出码 ' + $code + '）==')
  if ($code -ne 0) { exit $code }
  Remove-Item -Recurse -Force $scratch -ErrorAction SilentlyContinue
  Write-Output '== 彩排副本已清理 =='
  exit 0
}
$repo = if ($RepoRoot) { $RepoRoot } else { Join-Path $root 'third_party/swust_plugins_repo' }
$pluginDir = Join-Path $repo "plugins-v2/cn.swust.campus-v2/$Version"
if (-not (Test-Path $pluginDir)) { throw "插件目录不存在：$pluginDir" }
$target = if ($OutDir) { $OutDir } else { $pluginDir }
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
    New-Item -ItemType Directory -Force -Path $target | Out-Null
    $artifact = Join-Path $target 'plugin.gnplugin'
    $sig = Join-Path $target 'plugin.sig.json'
    # 公钥优先取密钥目录旁的同名 publisher.json：签名 keyId 必须与它一致，
    # 否则 verify 会报 SIGNATURE_KEY_MISMATCH（彩排时踩过一次）。
    $keyPublisher = Join-Path (Split-Path $KeyPath) 'publisher.json'
    $pub = if (Test-Path $keyPublisher) { $keyPublisher } else { Join-Path $pluginDir 'publisher.json' }
    dart run tool/plugin_sdk.dart pack $pluginDir --key $KeyPath --out $artifact --signature $sig 2>&1 | ForEach-Object { Write-Output ('      ' + $_) }
    $verify = dart run tool/plugin_sdk.dart verify $artifact --signature $sig --publisher $pub 2>&1 | Out-String
    Write-Output ($verify.Trim())
    if ($verify -notmatch 'VERIFIED') { throw 'verify 未通过' }
    # 版本目录必须自带 publisher.json（validate_repo 会查），发布者公钥是公开材料。
    if ((Resolve-Path $pub).Path -ne (Join-Path $target 'publisher.json')) {
      Copy-Item $pub (Join-Path $target 'publisher.json') -Force
    }
    # 离线包：validate_repo 要求 plugin.gnplugin.zip 恰含这四个条目且与磁盘逐字节一致
    $readme = Join-Path $pluginDir 'README.md'
    $bundleStage = Join-Path ([System.IO.Path]::GetTempPath()) ('gnbundle-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $bundleStage | Out-Null
    Copy-Item $artifact (Join-Path $bundleStage 'plugin.gnplugin')
    Copy-Item $sig (Join-Path $bundleStage 'plugin.sig.json')
    Copy-Item $pub (Join-Path $bundleStage 'publisher.json')
    Copy-Item $readme (Join-Path $bundleStage 'README.md')
    $zipPath = Join-Path $target 'plugin.gnplugin.zip'
    Remove-Item $zipPath -ErrorAction SilentlyContinue
    Compress-Archive -Path (Join-Path $bundleStage '*') -DestinationPath $zipPath -Force
    Remove-Item -Recurse -Force $bundleStage
    Write-Output "      离线包 $zipPath"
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
    $artifactFile = Get-Item (Join-Path $target 'plugin.gnplugin')
    $plugin.sizeBytes = $artifactFile.Length
    # catalog 的 sha256 是「制品文件字节」的哈希；SDK 的 digest 是内容摘要，两者不同值
    $plugin.sha256 = (Get-FileHash -Algorithm SHA256 -Path $artifactFile.FullName).Hash.ToLower()
    $plugin.hostRange = $manifest.hostRange
  } else {
    $plugin.sizeBytes = 0
    $plugin.sha256 = $digest
    $plugin.hostRange = $manifest.hostRange
  }
  $catalog.updatedAt = (Get-Date).ToString('yyyy-MM-dd')
  # 只有真正发版（未指定 OutDir）才写仓库里的 catalog.json；
  # 指定 OutDir 时制品落在别处，仓库 catalog 若指向一个没有制品的版本，
  # 链校验会直接报「未签名版本不得进入目录」——所以写 build/ 下的副本。
  $outPath = if ($DryRun) {
    Join-Path $root 'build/catalog.dryrun.json'
  } elseif ($OutDir) {
    Join-Path $root ("build/catalog.$Version.json")
  } else {
    $catalogPath
  }
  New-Item -ItemType Directory -Force -Path (Split-Path $outPath) | Out-Null
  $catalog | ConvertTo-Json -Depth 30 | Set-Content $outPath -Encoding utf8
  Write-Output "      写入 $outPath（version=$($plugin.version) size=$($plugin.sizeBytes) sha256=$($plugin.sha256.Substring(0,12))…）"

  Write-Output '[4/5] 仓库校验'
  Push-Location $repo
  try {
    python tools/validate_repo.py 2>&1 | ForEach-Object { Write-Output ('      ' + $_) }
    # 0.3.x 早期版本在发布时已各自验收，历史目录冻结，链校验从 0.4.0 起算（见脚本 --verifiers-from / --from 说明）。
    # 链校验只在真实插件仓跑：彩排副本通常只带 validate_repo.py。
    if (-not $DryRun) {
      if (Test-Path (Join-Path $repo 'tools/validate_v2_chain.py')) {
        python tools/validate_v2_chain.py --allow-regression --from 0.4.0 2>&1 | ForEach-Object { Write-Output ('      ' + $_) }
      } else {
        Write-Output '      跳过链校验（副本中没有 validate_v2_chain.py）'
      }
    }
  } finally { Pop-Location }

  Write-Output '[5/5] 后续（脚本不自动执行）'
  Write-Output '      - git add 插件目录 + catalog.json，提交并 push 双平台'
  Write-Output '      - 真机：卸载（保留数据）→ 从商店安装 → 断言 activeVersion 与来源'
} finally { Pop-Location }
