# v4.10.1

修玻璃顶栏。开了液态玻璃之后顶栏一片灰黑、什么都看不清，边界还留一条线——
根因是层级，然后是三个连着的实现问题。

## 一、为什么黑

`AmbientBackground`（渐变光斑背景）原来只包住 `body`，而顶栏在 Scaffold 的
`appBar` 槽位，**在它外面**。

`BackdropFilter` 模糊的是「自己背后已绘制的内容」。顶栏背后是透明的
Scaffold，什么都没有可采——模糊一片空，出来就是灰黑。

改成 `extendBodyBehindAppBar: true`：body 从屏幕最顶上开始画，背景铺到顶栏
后面，模糊才有内容可采。

## 二、那条线

`GlassContainer` 是给**浮动层**设计的（圆角、四边描边、均匀着色）。套在顶栏
上时，左右和上边框都在屏幕外，只剩底边那条线露着——就是用户看到的那条。

顶栏换成专门的 `_GlassTopBar`，不画描边。

## 三、渐变模糊

第一版想用 `ShaderMask(dstIn) + BackdropFilter` 把模糊按竖直渐变减弱，这是
标准做法。真机一测：**遮罩完全没生效**，列表滚上来时卡片标题和「设置」叠在
一起。

设备是 Impeller（Vulkan）后端，这个组合在 Impeller 上不可靠。

改成「均匀模糊 + 渐变底色」：模糊负责质感，底色从顶部实色渐变到透明，负责
让内容逐渐消失。这也是 Material 自己 AppBar 的做法。

```
ClipRect(
  child: BackdropFilter(
    filter: blur(sigma),
    child: DecoratedBox(gradient: [tint, tint, transparent]),
  ),
)
```

## 四、两个必须记住的坑

**`ClipRect` 不能省。** `BackdropFilter` 会把模糊应用到「从自己往上直到最近的
裁剪边界」的所有内容。不裁剪就把整屏糊掉了——实测就是这样，打开后整页一片
模糊，内容全看不见。

**顶栏的底色要比普通玻璃实。** 直接用 `glassTint`（0.32~0.46 不透明度）时，
列表滚上来，卡片标题透过顶栏和「设置」两个字叠在一起，看着像渲染错位。浮动
卡片可以透，标题栏不行——它上面永远压着必须看清的文字。现在底噪 0.82 起。

## 五、顺带

`extendBodyBehindAppBar` 让 body 从 y=0 开始，三个页面的列表首项会压到标题
上。加了 `topBarInset(context)`（状态栏 + 工具栏 + 20px 渐隐区），各页自己让开。

## 六、验证

- 浅色：顶栏透出环境光，「设置」清晰，内容滚过时渐隐模糊，无硬边
- 深色：同上，遮罩足够实，文字不叠
- 成绩页、综合页同款顶栏一致
- 298 个测试全过，`flutter analyze` 无问题
