/// 沉浸模式的系统 UI 控制。
///
/// 沉浸时隐藏状态栏和导航栏，让课表占满整屏；退出时恢复。
///
/// ## 为什么单独一个文件
///
/// 这个调用要同时被课表页（进入点）和首页（切 tab 时恢复）用到。
/// 放在任一方都会造成单向依赖，所以提出来。
library;

import 'package:flutter/services.dart';

/// 应用沉浸/恢复系统 UI。
///
/// [immersive] 为 true 时用 `immersiveSticky`——它在用户从边缘滑动时
/// 会临时显示状态栏但不会退出沉浸，比 `immersive` 更稳定。
///
/// 恢复用 `edgeToEdge`：Android 15 起系统强制边到边绘制，
/// 用 `manual` 反而会让内容被裁到安全区外。
Future<void> applyImmersiveSystemUi(bool immersive) {
  return SystemChrome.setEnabledSystemUIMode(
    immersive ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
  );
}
