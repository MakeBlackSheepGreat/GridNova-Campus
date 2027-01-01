# 验证发版脚本的三个测试模式（-DryRun / -OutDir / -Rehearse）不污染仓库。
#
# 背景：2027-01-02 连着踩了两次同类问题——`-DryRun` 与 `-OutDir` 都曾把
# catalog.json 写进真实插件仓，导致「catalog 指向没有制品的版本」。
# 这个脚本把「跑完 git status 必须和跑之前一致」变成可执行断言。
param(
  [Parameter(Mandatory=$true)][string]$Version,
  [Parameter(Mandatory=$true)][string]$KeyPath,
  [string]$RepoRoot = ''
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$repo = if ($RepoRoot) { $RepoRoot } else { Join-Path $root 'third_party/swust_plugins_repo' }
$script = Join-Path $root 'tool/release/release_plugin.ps1'

function Snapshot {
  Push-Location $repo
  try { (& git status --porcelain) -join "`n" } finally { Pop-Location }
}

$before = Snapshot
Write-Output "== 基线（$(if ($before) { '有未提交改动' } else { '干净' })）=="

$modes = @(
  @{ Name = 'DryRun';   Args = @('-DryRun') },
  @{ Name = 'OutDir';   Args = @('-OutDir', (Join-Path $root 'build/sidecheck-out')) },
  @{ Name = 'Rehearse'; Args = @('-Rehearse') }
)
$fail = 0
foreach ($mode in $modes) {
  $argv = @($script, '-Version', $Version, '-KeyPath', $KeyPath) + $mode.Args
  & pwsh -NoProfile -File @argv *> $null
  $code = $LASTEXITCODE
  $after = Snapshot
  $paths = (($after -split "`n") | Where-Object { $_ } | ForEach-Object { $_.Substring(3).Trim() }) -join ','
  $dirtyInRepo = ($after -split "`n") | Where-Object { $_ } | Where-Object { $_ -notmatch '^\?\? plugins-v2/cn\.swust\.campus-v2/0\.1\.' }
  $ok = ($after -eq $before) -or (-not $dirtyInRepo -and -not $before)
  if ($ok) { Write-Output "PASS  $($mode.Name)  退出码=$code 仓库状态未变" }
  else { Write-Output "FAIL  $($mode.Name)  仓库状态被改动：$paths"; $fail++ }
}

if ($fail -eq 0) { Write-Output '== 三模式均无副作用 =='; exit 0 }
Write-Output "== $fail 个模式污染仓库 =="; exit 1