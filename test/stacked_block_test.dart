/// 课表卡片在矮格子下的布局上限测试。
///
/// 真机上报过 `A RenderFlex overflowed by 2 pixels`——
/// 周五 3-4 节叠了三门课，`StackedBlock` 把「重课」条写死 15px，
/// 每个 MiniBlock 只剩 34px，而「课名 + 地点」两行文字就要 30.6px。
///
/// 这类问题肉眼只在特定数据下出现，容易漏；用固定尺寸直接压测。
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/ui/timetable_cards.dart';

Course _course(String name) =>
    Course(id: 'c-$name', semesterId: '2026-2027-1', name: name);

CourseSession _session(String id, String loc) => CourseSession(
  id: 's-$id',
  courseId: 'c-$id',
  semesterId: '2026-2027-1',
  weekday: 5,
  startSlot: 3,
  endSlot: 4,
  weeks: const {15},
  location: loc,
);

Widget _app(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
  group('StackedBlock 在矮格子里不溢出', () {
    // 2 节课的格子：12 节全显示时约 120px。
    // 减去课程块内层 Padding(1.5) × 2 = 117px 可用。
    for (final n in [2, 3]) {
      for (final height in [117.0, 90.0, 76.0]) {
        testWidgets('$n 门课 / ${height.toInt()}px 不溢出', (tester) async {
          final items = [
            for (var i = 0; i < n; i++)
              (_course('课程$i'), _session('课程$i', '东9 3-25')),
          ];

          await tester.pumpWidget(
            _app(
              SizedBox(
                width: 100,
                height: height,
                child: StackedBlock(
                  items: items,
                  onTap: (_) {},
                  nameFontSize: 11,
                  locationFontSize: 9.5,
                ),
              ),
            ),
          );

          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('极小格子（60px）3 门课也不溢出', (tester) async {
      final items = [
        for (var i = 0; i < 3; i++)
          (_course('课$i'), _session('课$i', '东9 3-25')),
      ];

      await tester.pumpWidget(
        _app(
          SizedBox(
            width: 100,
            height: 60,
            child: StackedBlock(
              items: items,
              onTap: (_) {},
              nameFontSize: 11,
              locationFontSize: 9.5,
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });
}
