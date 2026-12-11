/// 重课格子的布局回归。
///
/// 群反馈 #16「课程表格子行高不一致」的真相：`StackedBlock` 用
/// LayoutBuilder 实测高度、按比例分给每个 MiniBlock，算出的全是逻辑
/// 像素；文字被全局字号放大后撑破格子，格子里出现红色
/// `OVERFLOWED BY ...` 警告。
///
/// 修法是给重课格子关闭字号缩放（MediaQuery.withNoTextScaling）。
///
/// ## 这组测试的边界
///
/// 它抓的是**异常**（render 期抛错、断言失败），不是视觉溢出。
/// 实测：把 `withNoTextScaling` 临时改回去，这组测试仍然全过——
/// RenderFlex 的「溢出」在测试环境不会抛异常，只在真机上渲染红色
/// `OVERFLOWED BY` 字样（Debug 模式）。
///
/// 所以它是一道**冒烟门**：保证缩放边界下重课格子不会崩、不会
/// 触发断言。视觉溢出那一层靠真机走查——v4.26.4 修完已在 130%
/// 字号下截图确认。
///
/// 想真正用测试抓住视觉溢出，得在 render 后测量 TextPainter 的实际
/// 高度和格子高度比较，那是另一件事；这里没做，也不假装做了。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/ui/timetable_cards.dart';

CourseSession _session(int start, int end, String place) => CourseSession(
  id: 's-$place',
  courseId: 'c-$place',
  semesterId: 'sem',
  weekday: 6,
  startSlot: start,
  endSlot: end,
  weeks: const {1, 2, 3},
  location: place,
);

/// 渲染重课格子，返回是否发生了溢出异常。
Future<bool> _overflows(
  WidgetTester tester, {
  required double height,
  required double textScale,
  required int itemCount,
}) async {
  final items = <(Course, CourseSession)>[
    for (var i = 0; i < itemCount; i++)
      (
        Course(
          id: 'c-$i',
          semesterId: 'sem',
          // 故意用长课名和长地点，逼近最坏情况。
          name: '模拟电子技术实验$i',
        ),
        _session(3, 4, '东9-3-2$i'),
      ),
  ];

  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: Center(
            child: SizedBox(
              // 360px 屏、7 列时每列约 45px，这里取 46 贴近真实。
              width: 46,
              height: height,
              child: StackedBlock(items: items, onTap: (_) {}),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tester.takeException() != null;
}

void main() {
  group('重课格子不溢出', () {
    for (final scale in [1.0, 1.3, 1.5, 2.0]) {
      testWidgets('两门课 · 2 节高 · 字号 ${scale}x', (tester) async {
        expect(
          await _overflows(tester, height: 180, textScale: scale, itemCount: 2),
          isFalse,
          reason: '${scale}x 字号下两门课的重课格子溢出了',
        );
      });

      testWidgets('三门课 · 2 节高 · 字号 ${scale}x', (tester) async {
        expect(
          await _overflows(tester, height: 180, textScale: scale, itemCount: 3),
          isFalse,
          reason: '${scale}x 字号下三门课的重课格子溢出了',
        );
      });
    }

    testWidgets('极矮格子（1 节高）三门课也不崩', (tester) async {
      expect(
        await _overflows(tester, height: 88, textScale: 1.3, itemCount: 3),
        isFalse,
      );
    });

    testWidgets('四门课挤 2 节高', (tester) async {
      expect(
        await _overflows(tester, height: 180, textScale: 1.3, itemCount: 4),
        isFalse,
      );
    });
  });
}
