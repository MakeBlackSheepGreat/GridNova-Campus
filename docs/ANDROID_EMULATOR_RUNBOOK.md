# Android 模拟器开发与验收 Runbook

> 2026-12-23 实测：AVD `gridnova_api36`（Android 16 / API 36，1080×2400，420 dpi）已在 `emulator-5554` 启动；`flutter build apk --debug` 产出的当前 main 调试包成功安装、冷启动并打开插件商店。

## 1. 环境与固定路径

| 用途 | 路径 / 值 |
|---|---|
| Android SDK | `C:\Users\876762330\AppData\Local\Android\Sdk`（`ANDROID_HOME` / `ANDROID_SDK_ROOT`） |
| ADB | `%ANDROID_HOME%\platform-tools\adb.exe` |
| Android CLI | `android`（`android --version` = `1.1.17205650`） |
| AVD | `gridnova_api36`，设备序列号通常为 `emulator-5554` |

Windows 当前会话里 `Get-Command adb` 可能先命中 scrcpy 自带的 adb；脚本里优先使用 `%ANDROID_HOME%\platform-tools\adb.exe`，不要假设 PATH 顺序。每次 pwsh 调用都是新进程，如果代理不可用可先清空 `HTTP_PROXY/HTTPS_PROXY/ALL_PROXY`（含小写变量）。

```powershell
$androidHome = [Environment]::GetEnvironmentVariable('ANDROID_HOME','User')
$adb = Join-Path $androidHome 'platform-tools\adb.exe'
```

## 2. 启动 / 检查设备

```powershell
android emulator list
android emulator start gridnova_api36   # 返回时已等待到设备可用
& $adb devices -l
& $adb -s emulator-5554 shell getprop sys.boot_completed   # 1
& $adb -s emulator-5554 shell wm size                      # Physical size: 1080x2400
```

- 停止：`android emulator stop gridnova_api36`（不要用会清 AVD 数据的 `-wipe-data`）。
- 无设备时 `android layout` / `android screen capture` 会自动选择唯一在线设备；多设备时加 `--device emulator-5554`。

## 3. 构建 → 安装 → 启动（真实飞轮）

```powershell
# 项目根目录
flutter build apk --debug
# 产物：build\app\outputs\flutter-apk\app-debug.apk（不是旧的 build/app/outputs/apk/debug 路径）
& $adb -s emulator-5554 install -r 'build\app\outputs\flutter-apk\app-debug.apk'

# 调试包 applicationId 带 .debug 后缀，MainActivity 类仍在基础包名下：
& $adb -s emulator-5554 shell am force-stop cn.gridnova.campus.debug
& $adb -s emulator-5554 shell am start -W -n cn.gridnova.campus.debug/cn.gridnova.campus.MainActivity
```

首次冷启动实测约 4.7 秒（Gradle 首次构建含依赖/原生库约 8 分钟，增量会快很多）。启动后用 `dumpsys activity activities` 确认 `topResumedActivity`。

## 4. 看界面：截图、UI 树与输入

```powershell
# 截图（PNG 写到工作区 build/emulator-smoke 下，build 不纳入版本控制）
android screen capture -o build\emulator-smoke\current.png
# 带编号标注的截图（定位没有语义文本的元素）
android screen capture --annotate -o build\emulator-smoke\annotated.png
android screen resolve --screenshot build\emulator-smoke\annotated.png --string '#3'

# 实时 UI 树（JSON），可直接找 bounds / center / content-desc
android layout > build\emulator-smoke\layout.json
```

### Flutter 元素选择要点（实测）

- `android layout` 中 Flutter 的文字通常出现在 `content-desc`，不是 `text`；因此按文字点击时用 **`desc=`**：

```powershell
android input tap 'desc=开始使用'
android input tap 'desc=设置'
android input tap 'desc=插件商店'
```

- `android input tap 'text=开始使用'` 在 Flutter 页面会返回 `no_matches`；若 `desc=` 也找不到，读取 `android layout` 的 `center` 坐标后用 `adb shell input tap x y`。
- 输入文本前先确认目标元素 `state` 含 `FOCUSED`；可用 `adb shell input text`、`adb shell input keyevent 66`（回车）。滚动用 `adb shell input swipe x1 y1 x2 y2 500`，尽量给 500ms 左右时长。
- 页面异步加载/网络刷新后先 `Start-Sleep -Seconds 1~3` 再截图或重新 `android layout`。

## 5. 日志与崩溃检查

```powershell
& $adb -s emulator-5554 logcat -d -t 200 '*:E' | Select-String -Pattern 'FATAL EXCEPTION|AndroidRuntime|flutter'
& $adb -s emulator-5554 shell dumpsys activity activities | Select-String -Pattern 'topResumedActivity' | Select-Object -First 1
```

## 6. 本项目在模拟器上的已走通验收路径

1. 首启欢迎页显示「开始使用」「从备份恢复」；点按 `desc=开始使用` 后进入空课表页，底部有「课表 / AI / 设置」导航。
2. 设置页显示新晨雾玻璃风格卡片、彩色圆形图标座与分组标题；排程「最近操作」已移到「课表 → 课表外观」二级页，设置首页不再显示该区域。
3. 进入「插件商店」后展示当前在线目录中的插件列表（条目随目录版本更新，不再固定为 `0.3.0 · beta` 示例），并出现「导入压缩包」按钮与签名校验提示；本地已装 `cn.swust.campus-v2` 时可在列表中查看实际安装版本号。
4. 以上过程前台 Activity 始终为 `cn.gridnova.campus.debug/cn.gridnova.campus.MainActivity`，未出现 Flutter/Android 致命日志。

## 7. 插件离线包在模拟器上的加载方式

```powershell
& $adb -s emulator-5554 push 
  'third_party\swust_plugins_repo\plugins-v2\cn.swust.campus-v2\0.1.95\plugin.gnplugin.zip'
  '/sdcard/Download/plugin.gnplugin.zip'
```

随后在应用：设置 → 插件商店 → 导入压缩包 → 选择该 zip → 核对发布者/权限/摘要 → 信任并安装。应用只读取用户通过系统文件选择器选中的 `.zip`，不会扫描整个 Download 目录。

## 8. 每轮自驱开发推荐顺序

1. 先看 `git status --short` 与当前任务，避免覆盖其他修改。
2. 静态/单测先在本地跑 `flutter analyze --no-pub`、`flutter test --no-pub`；UI/交互/持久化改动再走模拟器。
3. 模拟器：`flutter build apk --debug` → `adb install -r` → `am force-stop/start` → 截图/`layout` 看真实效果 → 点按验证关键路径 → `logcat` 查异常。
4. 不要只凭测试断言宣称视觉验收；至少看一张目标页面的真实 PNG。模拟器无法覆盖的 iOS/HarmonyOS 原生能力仍按平台能力矩阵标记缺口。
5. 每轮完成一个可验证切片后 `dart format`、全量质量门、提交并 `git push origin main`；需要用户试用时再按发布流程打预发布 tag。
