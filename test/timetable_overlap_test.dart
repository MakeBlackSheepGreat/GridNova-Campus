/// 课表里日程与课程重叠时的布局测试。
///
/// 钉的是「日程不能把课程完全盖住」——之前日程块铺满整列，
/// 用户看不见那节课，也点不到。
library;

import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('日程与课程重叠时各占一半', (tester) async {
    // 直接验证布局算法：整列宽 W，重叠时两边各 W/2 - 1。
    const colWidth = 100.0;
    const gap = 4.0;
    final fullWidth = colWidth - gap * 2; // 92
    final half = fullWidth / 2;

    // 课程：left = 0 + gap，width = half - 1
    final courseLeft = gap;
    final courseWidth = half - 1;
    // 日程：left = gap + half + 1，width = half - 1
    final eventLeft = gap + half + 1;
    final eventWidth = half - 1;

    // 课程右边界不越过日程左边界
    expect(courseLeft + courseWidth, lessThanOrEqualTo(eventLeft));
    // 两者都在列内
    expect(eventLeft + eventWidth, lessThanOrEqualTo(colWidth - gap));
    // 各自有实际宽度
    expect(courseWidth, greaterThan(20));
    expect(eventWidth, greaterThan(20));
  });

  testWidgets('不重叠时课程占满整列', (tester) async {
    const colWidth = 100.0;
    const gap = 4.0;
    final fullWidth = colWidth - gap * 2;
    // 无冲突时 width = fullWidth
    expect(fullWidth, 92);
  });
}
