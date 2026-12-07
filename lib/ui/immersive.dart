/// 沉浸模式的系统 UI 控制。
///
/// ## 什么叫「沉浸」
///
/// 不是「铺满整个物理屏幕」——那会把内容顶到前置摄像头、屏幕圆角、
/// 手势条底下。真正要做的是**收起界面元素，但不侵占系统安全区**：
///
///   * 顶栏（学期名、周次行、星期栏）滑出去
///   * 底栏胶囊滑出去
///   * 课表网格本身不动，尺寸不变
///   * 系统状态栏保持可见（时间、电量），安全区照常留白
///
/// 之前用 `SystemUiMode.immersiveSticky` 把系统状态栏也藏了，同时把
/// SafeArea 的 top 置 0，结果课表最上面几行钻到摄像头开孔下面，最下面
/// 压进手势条——「沉浸」反而丢了信息。
library;

import 'package:flutter/services.dart';

/// 应用/退出沉浸。
///
/// **不再动系统 UI 模式**。理由：
///
///   1. 藏掉状态栏并不能多显示内容——SafeArea 的留白还在，只是从
///      「状态栏底下」变成「空着」。
///   2. Android 15 起强制 edge-to-edge，`immersiveSticky` 的行为在
///      各厂商 ROM 上不一致，有的会连导航手势一起吃掉。
///   3. 前置摄像头开孔、屏幕圆角是物理限制，藏状态栏解决不了，
///      只有保留安全区才不会遮挡。
///
/// 保留这个函数是为了不动调用方；实际只做一次「确保是 edgeToEdge」。
Future<void> applyImmersiveSystemUi(bool immersive) {
  return SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
}
