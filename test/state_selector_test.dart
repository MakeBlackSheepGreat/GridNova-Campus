import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:gridnova_campus/school/school.dart';
import 'package:gridnova_campus/school/swust_school.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

void main() {
  testWidgets('只选择学校档案的页面不因无关全局状态通知重建', (tester) async {
    registerBuiltinSchools();
    final state = AppState();
    var builds = 0;
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              final school = context.select<AppState, SchoolProfile>(
                (appState) => appState.school,
              );
              builds++;
              return Text(school.name);
            },
          ),
        ),
      ),
    );
    expect(builds, 1);

    state.refreshUi();
    await tester.pump();

    expect(builds, 1);
  });
}
