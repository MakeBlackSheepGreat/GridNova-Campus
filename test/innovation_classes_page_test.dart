import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/innovation_classes.dart';
import 'package:gridnova_campus/ui/innovation_classes_page.dart';

void main() {
  testWidgets('创新班详情清理标题冒号和独立句号', (tester) async {
    final item = kInnovationClasses.firstWhere(
      (item) => item.name == '物联网应用技术创新实践班',
    );
    await tester.pumpWidget(
      MaterialApp(home: InnovationClassDetailPage(item: item)),
    );
    await tester.pump();

    expect(find.text('：'), findsNothing);
    expect(find.text('。'), findsNothing);
    expect(find.text('二、班级简介'), findsOneWidget);
    expect(item.summary.startsWith('：'), isFalse);
    expect(find.textContaining('成立于2017年，主要为学有余力的优秀'), findsOneWidget);
  });
}
