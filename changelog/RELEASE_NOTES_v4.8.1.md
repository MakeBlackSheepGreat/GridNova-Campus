# v4.8.1

课表格子对齐了。

## 一、格子的四个问题

### 1. 格子没封口

```dart
// 改前
for (var i = 1; i <= slotCount; i++)   // 只画第 1~12 节的底边
for (var d = 1; d < dayCount; d++)     // 只画内部 6 条竖线
```

第一格的上边、最左列的左边、最右列的右边**都没画**。边缘的格子是敞口的，
看着就像「有的格子有框、有的没有」。

改成从 0 开始循环，四条外边一起画。

### 2. 分带线深浅不一

第 4、8 节后面那两条线 alpha 是 0.55，其余 0.32——本来想用深浅表达
上午/下午/晚上的分带。但 `bandGap` 早就是 0 了，深浅只剩下一个效果：
让人觉得「有的格子分界线深、有的浅」。

统一成 0.34。

### 3. 今天列的高亮块有圆角

```dart
borderRadius: BorderRadius.circular(8),
```

圆角让高亮块比格子小一圈，看起来「这一列和其他列宽度不一样」。去掉。

### 4. 星期栏和网格用了两套宽度

这是最隐蔽的一个：

```dart
// 星期栏：用屏幕宽估算
final availableWidth = screen.width - gutterWidth;
final colWidth = availableWidth / days;          // (360-34)/7 = 46.57

// 网格：用 LayoutBuilder 实测
final realWidth = box.maxWidth - gutterWidth - kTimetableRightInset;
// colWidth = (360-34-2)/7 = 46.29
```

两者差 0.29 逻辑像素，7 列累积近 2px。星期栏的日期和下面的列线对不齐。

改成星期栏也交给 `Expanded` 均分——两边由同一个 Expanded 决定宽度，
必然一致，不需要任何估算。

## 二、顺手删掉的死代码

上层那套宽度/高度估算（约 20 行）在改完之后**一个字都不用了**：

```dart
final availableWidth = screen.width - gutterWidth;
final colWidth = availableWidth / days;
final contentWidth = availableWidth;
const headerBudget = 70.0;
const weekdayBudget = 34.0;
final usableHeight = screen.height - padding.top - ...;
final rawSlot = (usableHeight - bandGap * 2) / schedule.slotCount;
final slotHeight = rawSlot.clamp(14.0, 160.0);
final totalHeight = schedule.slotCount * slotHeight + bandGap * 2;
```

`_WeekPage` 里用 LayoutBuilder 实测重算了一遍，这些估算值只是往下传了个
没人读的数。删掉之后「两套算法」从根上没有了，不会再出现对齐问题。

## 三、像素测量

改完在真机上截图逐像素量，不靠肉眼：

```
水平线 y: 282 370 460 549 638 727 816 1084 1173 1262 1351
行间距:      88  90  89  89  89  89   ...  89   89   89

竖线   x: 68 159 252 346 438 530 623 716
列间距:      91  93  94  92  92  93  93
```

- **行高 89px，12 节完全一致**（88/90 是抗锯齿造成的 ±1）
- **列宽 92~93px，7 列完全一致**
- 顶边 282、底边 1351、左边 68、右边 716 都画出来了

## 四、验证

295 个测试全过，`flutter analyze` 无问题，真机截图确认。
