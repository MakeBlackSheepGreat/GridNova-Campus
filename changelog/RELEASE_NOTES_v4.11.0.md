# v4.11.0

把测试从「一条 `flutter test`」改成五条腿并行，全部通过才允许构建。

## 一、五条腿

| Job | 跑什么 | 为什么单独一条腿 |
|---|---|---|
| `analyze` | `flutter analyze` + 凭证扫描 | 最快，先挂先停 |
| `flutter-test` | Dart VM 单测，**4 分片并行** | 298 个用例，串行太慢 |
| `dart-package` | 格式、依赖树、新鲜度 | 包本身的健康，和代码对不对无关 |
| `android-jvm` | `gradlew testDebugUnitTest` | Kotlin 侧纯逻辑，Dart 测不到 |
| `replay` | 真实抓取快照喂解析器 | 教务系统改版时这里最先红 |
| `runtime` | Android 模拟器上真跑界面 | 渲染问题只有真跑才暴露 |

最后 `test` 聚合，六个平台构建照旧 `needs: test`。

## 二、这次真的补了东西

**Android JVM 单测：从 0 到 14 个。**

之前 Kotlin 侧一个测试都没有。补的是 `CalendarExporter` 里两个函数：

```
parseEvents(json)  → Flutter 传过来的课程 JSON 怎么解析
buildRRule(weeks)  → 整学期折叠成一条重复事件，还是逐周写
```

为什么是这两个：`parseEvents` 出错**不抛异常**，而是 catch 住返回空
列表——用户看到「导出成功」，打开系统日历一条都没有。`buildRRule`
判断错了，课表在日历里就会错位。都是「静默出错」的典型。

**运行时测试：4 个用例。**

```
应用能启动并渲染出底部导航
四个 tab 都能切过去且不崩
设置页能打开，玻璃顶栏正常渲染（含滚动）
MCP 页能打开并显示能力清单
```

补的是单元测试永远碰不到的那一段：真实渲染管线。上一版「玻璃顶栏黑乎乎」、
「切深色崩了」这些问题，298 个单测一个都拦不住。

**格式化门。** `dart format` 99 个文件里 93 个不合规，一次全跑了。
从此 diff 里不再混着空白噪声。

## 三、踩的四个坑（都进了 docs/TESTING.md）

**`pumpAndSettle` 在运行时测试里会卡死。** 主页有持续的玻璃光斑和 AI 球
动画，永远等不到「静止」。第一版每个用例卡满 3 分钟然后失败。改成固定
推几帧。

**`init()` 要用 `runAsync` 包。** 它里面有真实的文件 IO 和密钥库调用，
测试的假时钟会把这些 Future 卡住，`pump` 完界面还停在空白。

**首次安装要绕过说明页。** 「创建本地数据」按钮在说明页最底下，一屏放
不下，`dragUntilVisible` 在真机上直接滚到超时。而按钮回调本来就是
`state.createVault()`——直接调它，不跟 UI 较劲。

**Android 单测要 `-x compileFlutterBuildDebug`。** 不跳过的话要白等十几
分钟编 llama.cpp，还会和其它任务抢 `.dart_tool` 里的构建锁，直接卡死。

## 四、验证

- `flutter analyze` 无问题
- 298 个 Dart 单测全过
- 14 个 Android JVM 单测全过
- 4 个运行时用例在 nubia NX302J 上全过
- 格式化门通过（0 changed）

## 五、还没做

- 模型链路（468MB）不进 CI，仍按需手动跑
- 运行时测试只覆盖「能打开、能切页、不抛异常」，没有视觉回归比对
- 没有测试覆盖率统计
