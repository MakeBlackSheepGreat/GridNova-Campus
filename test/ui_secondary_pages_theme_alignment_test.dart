import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/ui/event_list_page.dart';
import 'package:gridnova_campus/ui/free_time_page.dart';
import 'package:gridnova_campus/ui/glass_page.dart';
import 'package:gridnova_campus/ui/interaction_page.dart';
import 'package:gridnova_campus/ui/mcp_page.dart';
import 'package:gridnova_campus/ui/motion_page.dart';
import 'package:gridnova_campus/ui/notification_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:gridnova_campus/ui/theme.dart';
import 'package:gridnova_campus/ui/update_page.dart';
import 'package:gridnova_campus/ui/widgets/course_list_page.dart';
import 'package:gridnova_campus/ui/widgets/glass.dart';
import 'package:gridnova_campus/ui/widgets/theme_page_kit.dart';
import 'package:gridnova_campus/ui/widgets/timetable_settings_page.dart';
import 'package:provider/provider.dart';

class _PageSpec {
  const _PageSpec(this.name, this.title, this.page);

  final String name;
  final String title;
  final Widget page;
}

class _FixtureAppState extends AppState {
  _FixtureAppState(this.repository);

  @override
  final Repository repository;

  @override
  Semester? get semester => repository.document.semesters.isEmpty
      ? null
      : repository.document.semesters.first;

  @override
  List<CalendarEvent> get calendarEvents => repository.document.calendarEvents;
}

const _pages = <_PageSpec>[
  _PageSpec('玻璃质感', '玻璃质感', GlassPage()),
  _PageSpec('动效', '动效', MotionPage()),
  _PageSpec('手势与触感', '手势与触感', InteractionPage()),
  _PageSpec('通知', '通知', NotificationPage()),
  _PageSpec('MCP 服务', 'MCP 服务', McpPage()),
  _PageSpec('检查更新', '检查更新', UpdatePage()),
  _PageSpec('空闲查询', '空闲查询', FreeTimePage()),
  _PageSpec('日程', '日程', EventListPage()),
  _PageSpec('课表页设置', '课表页设置', TimetableSettingsPage()),
  _PageSpec('课程列表', '课程列表', CourseListPage()),
];

BoxDecoration _backdropDecoration(WidgetTester tester) {
  final decorated = tester
      .widgetList<DecoratedBox>(
        find.descendant(
          of: find.byType(ThemePageBackdrop),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is DecoratedBox &&
                widget.decoration is BoxDecoration &&
                (widget.decoration as BoxDecoration).gradient != null,
          ),
        ),
      )
      .first;
  return decorated.decoration as BoxDecoration;
}

Widget _wrap(AppState state, Widget page, ThemeData theme) {
  return ChangeNotifierProvider<AppState>.value(
    value: state,
    child: MaterialApp(theme: theme, home: page),
  );
}

void main() {
  final originalBrightness = AppTheme.isDark
      ? Brightness.dark
      : Brightness.light;

  setUp(() => AppTheme.apply(Brightness.light));
  tearDown(() => AppTheme.apply(originalBrightness));

  for (final spec in _pages) {
    testWidgets('${spec.name} 页对齐主题页视觉骨架与 24 圆角卡片', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final state = AppState();
      addTearDown(state.dispose);

      await tester.pumpWidget(_wrap(state, spec.page, AppTheme.light()));
      await tester.pumpAndSettle();

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(scaffold.extendBodyBehindAppBar, isTrue);

      final appBar = tester.widget<AppBar>(find.byType(AppBar).first);
      expect(appBar.centerTitle, isTrue);
      expect(appBar.backgroundColor, Colors.transparent);
      expect(appBar.elevation, 0);
      expect(appBar.scrolledUnderElevation, 0);
      expect((appBar.title as Text?)?.data, spec.title);
      expect(appBar.titleTextStyle?.fontSize, 20);
      expect(appBar.titleTextStyle?.fontWeight, FontWeight.w700);

      final gradient = _backdropDecoration(tester).gradient as LinearGradient;
      expect(gradient.colors, kThemePageBackdropLight);

      final cards = tester
          .widgetList<GlassCard>(find.byType(GlassCard))
          .toList();
      expect(cards, isNotEmpty, reason: '${spec.name} 页应展示主题页同款卡片');
      expect(cards.every((card) => card.radius == kCardRadius), isTrue);
      expect(find.byType(ThemePageListView), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('ThemePageBackdrop 随浅色与深色主题切换渐变背景', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState();
    addTearDown(state.dispose);

    await tester.pumpWidget(_wrap(state, const GlassPage(), AppTheme.light()));
    await tester.pumpAndSettle();
    expect(
      (_backdropDecoration(tester).gradient as LinearGradient).colors,
      kThemePageBackdropLight,
    );
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
      kThemePageBackdropLight.first,
    );

    AppTheme.apply(Brightness.dark);
    await tester.pumpWidget(_wrap(state, const GlassPage(), AppTheme.dark()));
    await tester.pumpAndSettle();
    expect(
      (_backdropDecoration(tester).gradient as LinearGradient).colors,
      kThemePageBackdropDark,
    );
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
      kThemePageBackdropDark.first,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('有数据的日程页与课程列表页展示 24 圆角卡片且无布局异常', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final repository = Repository(
      VaultDocument(
        semesters: [
          Semester(
            id: '2026-fall',
            name: '2026 秋季',
            startDate: DateTime(2026, 9, 1),
            totalWeeks: 20,
          ),
        ],
        courses: [
          Course(id: 'course-1', semesterId: '2026-fall', name: '主题对齐测试课程'),
        ],
        calendarEvents: [
          CalendarEvent(
            id: 'event-1',
            title: '主题对齐测试日程',
            startAt: DateTime(2026, 11, 2, 9),
            endAt: DateTime(2026, 11, 2, 10),
          ),
        ],
        settings: const AppSettings(activeSemesterId: '2026-fall'),
      ),
    );
    final state = _FixtureAppState(repository);
    addTearDown(state.dispose);

    await tester.pumpWidget(
      _wrap(state, const EventListPage(), AppTheme.light()),
    );
    await tester.pumpAndSettle();
    expect(find.text('主题对齐测试日程'), findsOneWidget);
    expect(
      tester
          .widgetList<GlassCard>(find.byType(GlassCard))
          .every((card) => card.radius == kCardRadius),
      isTrue,
    );
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      _wrap(state, const CourseListPage(), AppTheme.light()),
    );
    await tester.pumpAndSettle();
    expect(find.text('共 1 门课'), findsOneWidget);
    expect(find.text('主题对齐测试课程'), findsOneWidget);
    expect(
      tester
          .widgetList<GlassCard>(find.byType(GlassCard))
          .every((card) => card.radius == kCardRadius),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });
}
