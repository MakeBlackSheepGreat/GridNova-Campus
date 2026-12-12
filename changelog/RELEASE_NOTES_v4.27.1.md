# v4.27.1

玻璃弹窗的可读性、弹窗底部避让、SnackBar 被底栏盖住。

## 一、玻璃弹窗里的字看不清

反馈里那张图：调课表单是毛玻璃，背后是彩色课表，
「影响范围」「改到哪一天」「节次」「地点」这些标签**几乎看不见**。

### 根因

玻璃的色调层 alpha 只有 0.16~0.52（`glassAlphaFor` 把用户的 0.78
线性映射到这个区间）。这个厚度对底栏够用——那里是「图标 + 短标签」，
背后是纯背景色。但弹窗里是大段正文和表单标签，背后是课表的彩色块，
透上来的颜色直接把浅灰文字吃掉。

### 改法

`GlassSheet` 在玻璃之上、内容之下补一层实色底衬（alpha 0.72）：

```dart
child: ColoredBox(
  color: state.glassEffect
      ? Theme.of(context).colorScheme.surface.withValues(alpha: 0.72)
      : Colors.transparent,
  child: Padding(...),
)
```

既保住玻璃的边缘质感和模糊，又把文字所在区域压稳。0.72 是试出来的：
再低标签仍然发虚，再高整块弹窗退化成实色板，玻璃白开。

## 二、弹窗底部贴着手势条

`showModalBottomSheet` 会把弹窗贴到屏幕最底，而系统手势条就压在那儿——
调课表单的「保存」按钮紧贴手势条，看起来像被底栏盖住。

`GlassSheet` 的底部 padding 现在加上 `MediaQuery.viewPadding.bottom`。

## 三、SnackBar 沉到屏幕底，被浮动底栏盖住

HomePage 的胶囊底栏是 `Stack` 浮上去的，**不占** Scaffold 的
`bottomNavigationBar` 槽位（那个槽位会把 body 压短，玻璃层下面就没东西
可透了）。代价是 SnackBar 不知道它存在：floating 默认只离屏幕底 16，
正好被胶囊盖住。

同步完成、复制地点这类提示全都长这样。在主题里统一让位：

```dart
insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, kBottomNavHeight + 12),
```

深色和浅色两套主题都加。浅色原来压根没设 `snackBarTheme`，走的是 Material
默认（贴底、直角）。

## 四、验证

真机对比：

| 场景 | 改前 | 改后 |
|---|---|---|
| 玻璃弹窗标签 | 几乎看不见 | 清楚 |
| 弹窗保存按钮 | 贴着手势条 | 留出安全距离 |
| 玻璃设置开关 | 默认开 | 默认关（v4.27.0 已改） |

