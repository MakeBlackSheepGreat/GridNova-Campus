param(
    [Parameter(Mandatory)][string]$Device,
    [ValidateSet('app_runtime','android_provider_acceptance')][string]$Suite = 'app_runtime'
)
$ErrorActionPreference = 'Stop'
$previous = $env:GRIDNOVA_DEVICE_ACCEPTANCE
Push-Location (Join-Path $PSScriptRoot '..')
try {
    # Flutter records the existing APK ID before building, then uninstalls that ID.
    # Refuse to run on a device with a personal copy, even if preflight succeeds.
    function Assert-CampusTestDevice {
        $packages = adb -s $Device shell pm list packages cn.gridnova.campus
        if ($LASTEXITCODE -ne 0 -or ($packages -match '^package:cn\.gridnova\.campus(\.debug)?\s*$')) {
            throw '无法确认设备隔离，或已安装个人包。请使用专用测试设备。'
        }
    }
    Assert-CampusTestDevice
    $env:GRIDNOVA_DEVICE_ACCEPTANCE = 'true'
    $sdk = $env:ANDROID_HOME
    if (!$sdk) { $sdk = $env:ANDROID_SDK_ROOT }
    if (!$sdk) { $sdk = Join-Path $env:LOCALAPPDATA 'Android/Sdk' }
    $aapt = Get-ChildItem -Path "$sdk/build-tools/*/aapt.exe" | Sort-Object FullName -Descending | Select-Object -First 1
    if (!$aapt) { throw '找不到 Android Build Tools 中的 aapt.exe' }
    flutter build apk --debug --dart-define=GRIDNOVA_DEVICE_ACCEPTANCE=true
    if ($LASTEXITCODE -ne 0) { throw '验收包预构建失败' }
    $manifest = & $aapt.FullName dump badging build/app/outputs/flutter-apk/app-debug.apk
    if ($LASTEXITCODE -ne 0 -or !($manifest -match "^package: name='cn\.gridnova\.campus\.deviceAcceptance'")) {
        throw '预构建 APK 包名不正确，停止测试'
    }
    Assert-CampusTestDevice
    flutter test --no-pub "integration_test/${Suite}_test.dart" -d $Device --dart-define=GRIDNOVA_DEVICE_ACCEPTANCE=true -r expanded
    if ($LASTEXITCODE -ne 0) { throw '设备验收失败' }
} finally {
    $env:GRIDNOVA_DEVICE_ACCEPTANCE = $previous
    Pop-Location
}
