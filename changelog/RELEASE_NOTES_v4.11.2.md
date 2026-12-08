# v4.11.2

修三页顶部的一大片空白。

## 谁把空白算了两遍

上一版为了做顶栏的渐变模糊，把顶栏改成了悬浮的（`extendBodyBehindAppBar`），
然后给三个页面的列表加了顶部内边距，让首项避开顶栏。

问题在于——**Scaffold 已经把这件事做了一半**。框架源码 `_BodyBuilder` 里，
body 拿到的 `MediaQuery.padding.top` 已经是 `max(状态栏, 顶栏高度)`。

我在 `topBarInset` 里又加了一遍 `kToolbarHeight + 渐隐区 + 状态栏`，
于是首屏内容被推到两倍顶栏之下。手机上看着就是「标题下面空了一大块」，
实际是 100 逻辑像素变成了 200 多。

## 改法

```dart
double topBarInset(BuildContext context) {
  // 只取 MediaQuery 的 padding.top，不要再自己加顶栏高度。
  return MediaQuery.maybePaddingOf(context)?.top ?? 0;
}
```

补了两个测试钉住这个行为：返回值必须等于输入的 padding，且不能再叠加
`kToolbarHeight + kTopBarExtraFade`——哪天有人手滑加回来，CI 会红。

## 验证

真机（nubia NX302J）截图确认：

- 综合页：标题下方直接是 aTrust 提示卡，间距正常
- 设置页：「账号」紧跟标题，不再有空白
- 滚动时内容仍在顶栏下方渐隐，模糊效果没退化

300 个测试全过，`flutter analyze` 无问题。

## 仍未解决

上一版提到的签名凭据问题还在：`gridnova-release.keystore` 仍在仓库里，
口令也在 git 历史里。源码层的明文已经清掉了，但要彻底解决得换证书。
