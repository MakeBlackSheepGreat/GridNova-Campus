# 测试体系

五条腿并行，全部通过才允许构建。

| Job | 跑什么 | 为什么单独一条腿 |
|---|---|---|
| `analyze` | `flutter analyze` + 凭证扫描 | 最快，先挂先停 |
| `flutter-test` | Dart VM 单测，4 分片 | 298 个用例，串行太慢 |
| `dart-package` | 格式、依赖树、新鲜度 | 包本身的健康，和代码对不对无关 |
| `android-jvm` | `gradlew testDebugUnitTest` | Kotlin 侧纯逻辑，Dart 测不到 |
| `replay` | 拿真实抓取快照喂解析器 | 教务系统改版时这里最先红 |
| `runtime` | Android 模拟器上真跑界面（**按需触发**） | 渲染问题只有真跑才暴露 |

最后 `test` 聚合，下游六个平台构建只要 `needs: test`。

## 运行时那条腿为什么按需跑

```yaml
if: github.event_name == 'workflow_dispatch'
```

试过三轮：api 33 + pixel_6、放开 KVM 权限、预构建 + api 31 + pixel_5 +
4G 内存。结果都一样——模拟器在跑测试中途自己断掉：

```
could not connect to TCP port 5554: Connection refused
```

十次里成两三次。这是 GitHub runner 的嵌套虚拟化问题，配置解决不了；
同样的测试在真机上稳定全过。

所以它不进 `All Tests` 的 `needs`，失败也不拦发版。需要验证渲染时手动跑：

```bash
gh workflow run release.yml --ref main
```

它确实抓到过东西——v4.11.1 那次的屏幕尺寸差异就是它先发现的。

## 分片

```bash
flutter test --total-shards 4 --shard-index 0   # 依次 0..3
```

`fail-fast: false`：某片挂了其它片继续跑完，一次看到全部失败点，
比修一个重跑一次快。

## 本地怎么跑同样的东西

```bash
# 静态分析
flutter analyze

# 分片单测（本地串行跑完即可）
flutter test

# 格式门
dart format --output=none --set-exit-if-changed lib test integration_test

# Android JVM 单测
cd android && ./gradlew :app:testDebugUnitTest \
  -x compileFlutterBuildDebug -x compileFlutterBuildRelease

# 记忆回放
flutter test test/aexp_test.dart test/calendar_test.dart test/parser_test.dart

# 运行时（真机或模拟器）
pwsh -File tool/android_acceptance.ps1 -Device <专用测试设备序列号>
```

**设备数据保护**  Flutter 可能按构建前的旧 APK 包名卸载应用。Android 历史隔离验收说明见[归档的 12 阶段计划](archive/campus-remediation-2026-12/plans/README.md#nx302j-隔离设备验收)，所有集成测试仅在无个人数据的专用设备或隔离模拟器运行。鸿蒙三折叠与平板验收按[当前总计划](plans/README.md)执行。

## 几个必须知道的坑

### `-x compileFlutterBuildDebug`

Android JVM 单测只需要 Kotlin 类，不需要把 Flutter 那一坨（含 llama.cpp
的 native 构建）编一遍。不跳过的话要白等十几分钟，还会和其它任务抢
`.dart_tool/hooks_runner/shared/llamadart/.lock`，直接卡死。

### `pumpAndSettle` 在运行时测试里不得用

主页有持续的玻璃光斑和 AI 球动画，永远等不到「静止」。
`pumpAndSettle` 会一路等到超时——第一版每个用例卡满 3 分钟然后失败。

改用固定推帧：

```dart
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}
```

### `init()` 要用 `runAsync` 包

`AppState.init()` 里有真实的文件 IO 和密钥库调用。测试的假时钟会把这些
Future 卡住，`pump` 完界面还停在空白。

```dart
await tester.runAsync(() => state.init());
```

### 首次安装要绕过说明页

全新安装会先看到说明页。「创建本地数据」按钮在页面最底下，一屏放不下；
`dragUntilVisible` 在真机上滚很久，直接超时。

而那按钮的回调本来就是 `state.createVault()`——直接调它。
测试要的是「进入已解锁状态」，不是「验证按钮能点」。

### 列表项要滚动才找得到

「MCP 服务」入口在设置页「AI 工具」下面，一屏放不下。
断言前先 `drag` 几次，看到再断言。

## 模型为什么不在 CI 里跑

`integration_test/llm_inference_test.dart` 需要本地下载 468MB 的
Qwen2.5 模型，不适合每次 CI 都下。

那条链路按需手动跑：

```bash
flutter test integration_test/llm_inference_test.dart -d <设备>
```

前提是先在应用里下载好模型。
