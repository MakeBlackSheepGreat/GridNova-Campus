# v4.18.0

日程终于有地点了，课表上的日程块也不再和课程糊在一起；本地模型改成可选两个。

## 日程没有地点：规则一直没抽对

`_extractLocation` 里有 4 条规则，但**匹配前没有先剥掉时间词**，
于是：

```
输入  明天下午三点去二食堂吃饭
匹配  三点去二食堂        ← 时间词被当成地点的一部分
结果  location = 三点去二食堂，title = 三点去二吃饭
```

地点错、标题也错。加了 `_stripTimeWords()` 先把「明天」「下午」
「三点」这些剥成空格，再匹配地点：

| 输入 | 修复前 | 修复后 |
|---|---|---|
| 明天下午三点去二食堂吃饭 | 三点去二食堂 / 三点去二吃饭 | **二食堂 / 吃饭** |
| 明早八点图书馆占座 | 八点图书馆 / 八点占座 | **图书馆 / 占座** |
| 下周一上午十点去行政楼办事 | 一上午十点去行政楼 / … | **行政楼 / 办事** |

顺带把后缀表补全（加了「报告厅」「研习室」「机房」），并让带介词的
匹配优先于裸匹配——「去二食堂」比「二食堂」更可信。

## 课表里的日程块显示 bug

两个原因叠加：

**底色半透明**。日程块原本是 `accent.withValues(alpha: 0.10)`，而它
**叠在课程块上层**（代码注释写着「用户自己加的事情更需要被看见」）。
结果底下的课程名透上来，两行字糊在一起。

改成不透明混合色：

```dart
Color.alphaBlend(accent.withValues(alpha: 0.14), Colors.white)  // 浅色
Color.alphaBlend(accent.withValues(alpha: 0.28), Color(0xFF1C2028))  // 深色
```

**没有冲突提示**。日程撞课的时候用户看不出来。新增 `isOverlapping`：
检测当天课程与日程的时间区间是否相交，重叠时边框从 1.1px 加粗到
1.6px、透明度从 0.6 提到 0.85。

顺带补上了地点显示——之前格子里只有标题和时间，地点只在详情里能看到。

## 本地模型：从 1 个变 2 个

| 模型 | 体积 | 定位 |
|---|---|---|
| **FunctionGemma 270M**（默认） | 241 MB | Google 专为 function calling 微调，抽槽位最准最快 |
| Qwen2.5 0.5B | 468 MB | 通用对话更强，适合理解模糊表达 |

两个都走 GGUF + llama.cpp，五端同一套代码。可以同时装着，随时切换；
`_readyCache` 从单个 `bool?` 改成按模型 id 存的 Map，否则装了两个之后
查过 A 得到 true，再查 B 会直接拿到这个 true。

切换模型时先 `dispose()` 旧的——两个 GGUF 同时驻留要吃掉 700MB+。

## 为什么没做 Needle

你要求 Needle 和 FunctionGemma 一起做。FunctionGemma 做完了，Needle
**接不进来**，原因是硬性的：

```
Cactus-Compute/needle2 的发布文件：
  needle2.cact                    ← 专有格式，不是 GGUF
  android-arm64/libneedle.a       ← 静态库
  ios-arm64/libneedle.a
  linux-arm64/libneedle.a
  macos-arm64/libneedle.a
  ...
  （没有 windows）
```

它不发 GGUF，必须配 Cactus 自家引擎；官方产物里**没有 Windows**。
这个项目要跑五端，接进来等于 Windows 版少一块功能，而且每个平台都要
写一套 FFI 绑定。

如果你只在 Android 上用、愿意放弃 Windows，我可以再做一版带 Needle 的
分支——但那是另一套构建配置，不是加个依赖的事。

