import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/ui/ai_chat_page.dart';
import 'package:gridnova_campus/ui/agent_workbench_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:gridnova_campus/ui/timetable_cards.dart';
import 'package:gridnova_campus/ui/timetable_page.dart';
import 'package:provider/provider.dart';

/// 只覆写渲染课表需要的查询入口，其余沿用 AppState 默认实现。
class _Fixture extends AppState {
  _Fixture(this.repo);
  final Repository repo;
  @override
  Repository get repository => repo;
  @override
  List<CalendarEvent> get calendarEvents => repo.document.calendarEvents;
  @override
  Semester get semester => repo.document.semesters.first;
  @override
  int get selectedWeek => 6;
  @override
  int get currentWeek => 6;
  @override
  int get totalWeeks => 20;
  @override
  List<Semester> get semesters => [semester];
  @override
  bool get hasTimetable => true;
  @override
  List<CourseSession> sessionsAtWeek(int w, int d) =>
      repo.sessionsAt('a', w, d);
  @override
  Course? courseOf(CourseSession session) => repo.courseById(session.courseId);
  @override
  List<PlanCourse> get planCourses => repo.document.planCourses;
}

void main() {
  final semester = Semester(
    id: 'a',
    name: '2026-2027学年第一学期',
    startDate: DateTime(2026, 9, 1),
    totalWeeks: 20,
  );

  testWidgets('课表详情「问 AI 助手」进入有输入框的对话页：问题预填、不自动发送', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = Repository(
      VaultDocument(
        semesters: [semester],
        courses: [Course(id: 'c1', semesterId: 'a', name: '高等数学')],
        sessions: [
          CourseSession(
            id: 's1',
            semesterId: 'a',
            courseId: 'c1',
            weekday: 3,
            startSlot: 3,
            endSlot: 4,
            weeks: {6},
            location: 'A101',
            provenance: Provenance(sourceId: 's1', fetchedAt: DateTime(2026)),
          ),
        ],
      ),
    );
    final state = _Fixture(repo);
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: Scaffold(body: TimetablePage())),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(CourseBlock).first);
    await tester.pumpAndSettle();
    final askAi = find.text('问 AI 助手');
    expect(askAi, findsOneWidget);
    await tester.ensureVisible(askAi);
    await tester.pumpAndSettle();
    await tester.tap(askAi);
    await tester.pumpAndSettle();

    // 落点是带输入框的对话页，不是只有配置的工作台。
    expect(find.byType(AiChatPage), findsOneWidget);
    expect(find.byType(AgentWorkbenchPage), findsNothing);
    final fields = tester.widgetList<TextField>(find.byType(TextField));
    expect(fields, isNotEmpty);
    // 问题已经预填进输入框，且带上了选中课程的名字。
    expect(fields.first.controller?.text, contains('高等数学'));
    expect(fields.first.controller?.text, contains('请结合我的课表'));
    // 没有自动发送：没有气泡、没有生成中占位。
    expect(find.text('正在生成…'), findsNothing);
    // 未配置密钥时页面照常渲染并给出配置入口（真机走安全存储，测试环境读不到
    // 密钥即视为未配置）；点发送弹配置面板的路径见 deepseek_chat_test.dart。
    expect(find.text('尚未配置 DeepSeek API Key 或登录官方账号 · 点此配置'), findsOneWidget);
  });
}
