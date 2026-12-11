# v4.26.1

修两个表单弹窗的键盘错乱。

## 问题

调课表单和自定义课程表单在键盘弹起时，整个弹窗被顶到屏幕上方：
标题和状态栏文字叠在一起，底部保存按钮又被键盘盖住——两头都看不见。

## 根因

两个表单都这么写：

```dart
return GlassSheet(
  padding: EdgeInsets.fromLTRB(20, 10, 20, 24 + MediaQuery.viewInsetsOf(context).bottom),
  ...
);
```

把键盘高度加进了 `GlassSheet` 的**内部 padding**。而 `GlassSheet` 是
`GlassContainer + Padding`，没有任何高度约束——内容多高它就多高。

结果 sheet 高度 = 内容 + 键盘高度，比可用空间还高，整体向上溢出。
「可用高度」和「内容高度」混在一起算，反而更容易顶出屏幕。

## 改法

给 `GlassSheet` 加 `maxHeight` 参数，键盘避让统一在组件内部做：

```dart
class GlassSheet {
  final double? maxHeight;

  Widget build(BuildContext context) {
    Widget content = GlassContainer(...);
    if (maxHeight != null) {
      content = ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight!),
        child: content,
      );
    }
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    if (insets > 0) {
      content = Padding(
        padding: EdgeInsets.only(bottom: insets),
        child: content,
      );
    }
    return content;
  }
}
```

调用方只需传上限：

```dart
final mq = MediaQuery.of(context);
return GlassSheet(
  maxHeight: mq.size.height - mq.padding.top - 24,
  padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
  child: SingleChildScrollView(...),
);
```

sheet 高度变成「屏幕 − 键盘 − 状态栏」，超出部分由 `SingleChildScrollView`
自己滚。限高已经真机验证：表单完整显示在屏幕内，标题不再和状态栏重叠。

## 日常走查结论

| 页面 | 结果 |
|---|---|
| 课表 | 正常，无溢出 |
| 成绩 | 正常 |
| 考试（滚到底） | 最后一条完整可见，底栏不遮挡 |
| 综合 | 正常 |
| 课程详情（长课程名） | 自动换行，字段对齐 |
| 调课表单 | **键盘错乱，本次修复** |
| 自定义课程表单 | **同样问题，本次修复** |

全程 logcat 无 `RenderFlex overflowed` 警告。

## 待改进

调课按钮在详情弹窗里位于「这门课的其他时段」之后，课多的时候要滚到底
才看得到。下次可以把它挪到「本节课日期」下面、其他时段之前。

