/// 顶栏避让高度的测试。
///
/// 这里锁的是一个很容易再犯的错：把「顶栏高度」算两遍。
/// 上一版就是这样——Scaffold 在 extendBodyBehindAppBar 下已经把
/// appBar 高度写进 body 的 MediaQuery.padding.top，页面又自己加了一遍
/// kToolbarHeight + 渐隐区 + 状态栏，首屏内容被推到两倍顶栏之下。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/ui/breakpoints.dart';

void main() {
  /// 把 topBarInset 放到指定的 MediaQuery 下取值。
  Future<double> insetWith(WidgetTester tester, double top) async {
    late double value;
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(padding: EdgeInsets.only(top: top)),
        child: Builder(
          builder: (ctx) {
            value = topBarInset(ctx);
            return const SizedBox();
          },
        ),
      ),
    );
    return value;
  }

  testWidgets('直接返回 MediaQuery 的 padding.top', (tester) async {
    // Scaffold 已经把 appBar 高度算进这个值了，我们不该再叠加。
    expect(await insetWith(tester, 0), 0);
    expect(await insetWith(tester, 96), 96);
    expect(await insetWith(tester, 135), 135);
  });

  testWidgets('不再额外加顶栏高度', (tester) async {
    // 96 是 Scaffold 给出的实际值（状态栏 + 工具栏 + 渐隐区）。
    // 如果哪天有人又把 kToolbarHeight 加回来，这里会变成 96 + 76 = 172。
    final v = await insetWith(tester, 96);
    expect(v, isNot(96 + kToolbarHeight + kTopBarExtraFade));
    expect(v, lessThan(100));
  });
}
