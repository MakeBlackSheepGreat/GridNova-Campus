# 布局规则

这份文档记的是「踩过的坑总结出的硬规则」，不是风格偏好。违反其中任何
一条，在特定屏幕或特定设置下一定会出错。

---

## 一、尺寸由布局决定的区域，必须关闭全局字号缩放

### 规则

一块区域的尺寸如果是**布局算出来的**，而不是**内容撑开的**，就用
`MediaQuery.withNoTextScaling` 包住：

```dart
return MediaQuery.withNoTextScaling(
  child: Container(...),
);
```

### 哪些算「尺寸由布局决定」

| 区域 | 硬约束是什么 |
|---|---|
| 课表网格 / 左侧时间轴 | 屏幕可用高度 ÷ 节数 |
| 重课格子（StackedBlock） | 同上，还要平摊 2~4 门课 |
| 成绩统计卡的绩点行 | 按 360dp 算好的三段式排版 |
| 学分进度条 | 图标 + 文字 + 数字 + 箭头挤一行 |
| 主题色卡网格 | `childAspectRatio` 固定 |
| 周次条的数字 chip | 宽度写死 34px |

### 为什么

这些区域的宽高是**先算好**的，文字得塞进去。用户把「全局字号」调到
130%，文字就撑破了算好的框子——真机上全是红色的 `OVERFLOWED BY`，
整屏没法看。

### 那用户想看清字怎么办

给他**该区域内**的字号设置，而不是全局缩放。比如课表有独立的
「课程名字号 / 地点字号」，是按格子宽高反推的，不会撑破。

全局字号只管「内容自然撑开」的地方：列表、详情弹窗、设置项。

---

## 二、跨同步的本地改动，不要改原记录

### 规则

任何「用户手动改教务数据」的功能（调课、改地点、标注重叠），都**不要**
直接改抓取来的记录，而是另存一条本地记录，渲染时再覆盖。

### 为什么

`Repository.applyBundle` 同步时会把该数据源的 sessions 整体 `removeWhere`
掉再重建。本地对原记录的任何改动，下次同步就被覆盖回去了。

### 怎么做

参考调课（`AppState.adjustSession`）：

1. 另存一条记录，打上本地 sourceId（`local-adjust`），同步按 sourceId
   清理时碰不到它
2. 用 `adjustedFrom` 记下「顶替了哪一段原课」，键用不含 weeks 的
   `slotKey`——同步重建后 weeks 可能变，`signature` 签不上
3. 渲染时由 `sessionsAtWeek` 现算遮盖。**必须从整个学期的记录算**，
   不能只看当天：调课常把课挪到别的星期，查原星期时调课记录不在结果集里

---

## 三、保险库写入必须保证主文件全程存在

### 规则

`Vault._persist()` 里备份旧文件只能用 `copy`，**不能用 `rename`**。

```dart
// 对
await _file.copy(_backup.path);

// 错：rename 之后到新文件就位之间，主文件不存在
await _file.rename(_backup.path);
```

### 为什么

`rename` 是原子的，但「先搬走旧的、再搬入新的」这个两段式操作整体不是
原子的。进程在窗口期被杀（force-stop、低内存回收、系统重启），主文件
就凭空消失了。

2026-12-12 真机上真的丢过一次数据。

### 配套：启动时要能从备份恢复

`Vault.init()` 判空前必须先试备份：

```dart
if (!await exists() && await _backup.exists()) {
  await _backup.copy(_file.path);
}
if (!await exists()) {
  _state = VaultState.empty;   // 这才是真的没有数据
  return _state;
}
```

否则备份恢复的代码写在 `open()` 里，而 `init()` 判空后直接返回，
那条路径根本走不到。

---

## 四、弹窗的键盘避让加在外层，不要塞进内部 padding

### 规则

```dart
// 对：外层限高 + 内部滚动
return GlassSheet(
  maxHeight: mq.size.height - mq.padding.top - 24,
  padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
  child: SingleChildScrollView(...),
);

// 错：把键盘高度加进内部 padding
padding: EdgeInsets.fromLTRB(20, 10, 20, 24 + insets),
```

### 为什么

塞进去会让 sheet 高度 = 内容 + 键盘，比可用空间还高，整个弹窗顶到
屏幕上沿：标题和状态栏叠在一起，底部按钮又被键盘盖住，两头都看不见。

`GlassSheet` 的 `maxHeight` 会在内部包 `ConstrainedBox` 并统一处理键盘
避让，调用方只管给上限。

---

## 五、下拉刷新必须让滚动视图始终可拖动

### 规则

启用下拉刷新的页面，根滚动视图必须显式给「始终可拖动」的 physics：

```dart
RefreshIndicator(
  onRefresh: handleRefresh,
  child: SingleChildScrollView(
    physics: const AlwaysScrollableScrollPhysics(),
    child: content,
  ),
)
```

### 为什么

`RefreshIndicator` 只对「真的能滚动」的子树产生虚线拖拽。默认 physics 在
内容不足一屏时直接判定为不可滚，空成绩、空考试、空列表这些**恰好最想下拉
刷新的页面**反而完全拖不动，用户只能以为功能坏了。

声明式插件页同理：`pullRefreshAction` 生效时宿主自带
`AlwaysScrollableScrollPhysics`，插件不需要再加占位撑高元素。

## 六、紧凑控件行按自然宽度排版，颜色只取主题语义色

### 规则

- 一行里同时放下拉选择、状态标签和开关/图标动作时，主字段用 `row.flex` 的
  `1` 以上权重，标签与开关写 `0`（自然宽度）；开关只需图标时用
  `toggle.iconOnly`。不要靠调小字号或放大字体来凑宽度。
- 插件面板、页面底色、强调卡一律从 `Theme.colorScheme`
  （`primaryContainer`/`onPrimaryContainer`/`surface`/`outline`）取值，不写
  固定校色或固定暖米色。`warm` 已改为跟随种子色，语义警示用 `warning`。

### 为什么

按比例平均分宽会把「隐藏成绩」「只看不及格」这类中文标签压到几十 dp，
在 360dp 屏上直接折成两行，破坏与 5.1.1 的一行对照。固定暖米色则会让
用户切到雾蓝主题后仍看到琥珀底，看起来像主题失效。