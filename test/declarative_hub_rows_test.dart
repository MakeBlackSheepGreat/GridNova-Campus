// ignore_for_file: depend_on_referenced_packages

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/browser/in_app_browser_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _FakeUrlLauncher extends UrlLauncherPlatform
    with MockPlatformInterfaceMixin {
  final List<(String, PreferredLaunchMode)> launches = [];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launches.add((url, options.mode));
    return false;
  }
}

_FakeUrlLauncher _installFakeUrlLauncher() {
  final original = UrlLauncherPlatform.instance;
  final fake = _FakeUrlLauncher();
  UrlLauncherPlatform.instance = fake;
  addTearDown(() => UrlLauncherPlatform.instance = original);
  return fake;
}

Map<String, Object?> _doc(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'home': {'title': '综合', 'root': root},
  },
};

void main() {
  testWidgets('v2 actionRow 渲染图标、徽标、副标题并触发动作', (tester) async {
    final doc = _doc({
      'type': 'actionRow',
      'label': '新教务系统',
      'subtitle': '正方 jwglxt · 课表 / 成绩 / 考试',
      'icon': 'school',
      'badge': '需校园网 / aTrust',
      'badgeTone': 'warning',
      'trailingIcon': 'openInNew',
      'action': 'openCalendar',
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    final actions = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {},
          onAction: actions.add,
        ),
      ),
    );
    expect(find.text('新教务系统'), findsOneWidget);
    expect(find.text('需校园网 / aTrust'), findsOneWidget);
    expect(find.text('正方 jwglxt · 课表 / 成绩 / 考试'), findsOneWidget);
    expect(find.byIcon(Icons.school_outlined), findsOneWidget);
    expect(find.byIcon(Icons.open_in_new_rounded), findsOneWidget);
    await tester.tap(find.text('新教务系统'));
    expect(actions, ['openCalendar']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 sheet row 打开底部 sheet 并显示 chips', (tester) async {
    final doc = _doc({
      'type': 'column',
      'gap': 0,
      'children': [
        {
          'type': 'panel',
          'tone': 'card',
          'padding': 0,
          'gap': 0,
          'radius': 14,
          'children': [
            {
              'type': 'sheet',
              'variant': 'row',
              'label': '青义校区（油库） → 西山校区（行政楼）',
              'subtitle': '首班 7:20 · 末班 16:00 · 共 7 班',
              'icon': 'directionsBus',
              'trailingIcon': 'expandMore',
              'maxLines': 2,
              'title': '青义校区（油库） → 西山校区（行政楼）',
              'children': [
                {
                  'type': 'chips',
                  'items': ['7:20', '8:00', '9:20'],
                  'tone': 'accent',
                },
                {
                  'type': 'styledText',
                  'value': '法定节假日停运；如遇校内交通管制按保卫处路线运行',
                  'style': 'small',
                  'color': 'muted',
                },
              ],
            },
          ],
        },
      ],
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: page, data: const {}),
      ),
    );
    expect(find.text('首班 7:20 · 末班 16:00 · 共 7 班'), findsOneWidget);
    await tester.tap(find.text('青义校区（油库） → 西山校区（行政楼）'));
    await tester.pumpAndSettle();
    expect(find.text('7:20'), findsOneWidget);
    expect(find.text('8:00'), findsOneWidget);
    expect(find.text('9:20'), findsOneWidget);
    expect(find.text('法定节假日停运；如遇校内交通管制按保卫处路线运行'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 divider 支持缩进与粗细参数', (tester) async {
    final doc = _doc({
      'type': 'divider',
      'indent': 16,
      'endIndent': 16,
      'thickness': 0.5,
    });
    final page = DeclarativeViews.parse(doc).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: page, data: const {}),
      ),
    );
    final divider = tester.widget<Divider>(find.byType(Divider));
    expect(divider.indent, 16);
    expect(divider.endIndent, 16);
    expect(divider.thickness, 0.5);
  });

  test('v2 actionRow 拒绝非法 URL 协议', () {
    final doc = _doc({
      'type': 'actionRow',
      'label': '坏链接',
      'icon': 'link',
      'url': 'ftp://example.com',
    });
    expect(() => DeclarativeViews.parse(doc), throwsA(isA<PluginFailure>()));
  });

  test('v2 actionRow/link 校验并解析 target', () {
    final actionRow =
        DeclarativeViews.parse(
              _doc({
                'type': 'actionRow',
                'label': '登录',
                'url': 'https://example.com/login',
                'target': 'builtIn',
              }),
            ).page('home')!.root
            as V2ActionRowSpec;
    expect(actionRow.target, 'builtIn');

    final link =
        DeclarativeViews.parse(
              _doc({
                'type': 'link',
                'label': '登录',
                'url': 'https://example.com/login',
                'target': 'builtIn',
              }),
            ).page('home')!.root
            as V2LinkSpec;
    expect(link.target, 'builtIn');

    for (final type in ['actionRow', 'link']) {
      final badTarget = _doc({
        'type': type,
        'label': '坏目标',
        'url': 'https://example.com',
        'target': 'chrome',
      });
      expect(
        () => DeclarativeViews.parse(badTarget),
        throwsA(isA<PluginFailure>()),
      );
    }
  });

  testWidgets('v2 actionRow 默认仍走外部浏览器', (tester) async {
    final launcher = _installFakeUrlLauncher();
    final page = DeclarativeViews.parse(
      _doc({
        'type': 'actionRow',
        'label': '默认外链',
        'url': 'https://example.com/notice',
      }),
    ).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: page, data: const {}),
      ),
    );
    await tester.tap(find.text('默认外链'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(InAppBrowserPage), findsNothing);
    expect(launcher.launches, [
      ('https://example.com/notice', PreferredLaunchMode.externalApplication),
    ]);
    expect(
      find.textContaining('打不开浏览器，链接：https://example.com/notice'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 actionRow target=builtIn 在内置浏览器打开', (tester) async {
    final launcher = _installFakeUrlLauncher();
    final page = DeclarativeViews.parse(
      _doc({
        'type': 'actionRow',
        'label': '内置登录',
        'url': 'https://example.com/login',
        'target': 'builtIn',
      }),
    ).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: page, data: const {}),
      ),
    );
    await tester.tap(find.text('内置登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(InAppBrowserPage), findsOneWidget);
    expect(launcher.launches, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 actionRow 电话仍交给系统拨号盘', (tester) async {
    final launcher = _installFakeUrlLauncher();
    final page = DeclarativeViews.parse(
      _doc({
        'type': 'actionRow',
        'label': '校园急诊',
        'url': 'tel:08162419120',
        'target': 'builtIn',
      }),
    ).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: page, data: const {}),
      ),
    );
    await tester.tap(find.text('校园急诊'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(InAppBrowserPage), findsNothing);
    expect(launcher.launches, [
      ('tel:08162419120', PreferredLaunchMode.platformDefault),
    ]);
    expect(find.text('拨号失败，号码：08162419120'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 link 默认外部、target=builtIn 走内置', (tester) async {
    final launcher = _installFakeUrlLauncher();
    final externalPage = DeclarativeViews.parse(
      _doc({
        'type': 'column',
        'children': [
          {
            'type': 'link',
            'label': '默认链接',
            'url': 'https://example.com/default',
          },
        ],
      }),
    ).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: externalPage, data: const {}),
      ),
    );
    await tester.tap(find.text('默认链接'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(InAppBrowserPage), findsNothing);
    expect(launcher.launches, [
      ('https://example.com/default', PreferredLaunchMode.externalApplication),
    ]);
    expect(find.text('无法打开链接'), findsOneWidget);

    final builtInPage = DeclarativeViews.parse(
      _doc({
        'type': 'link',
        'label': '内置链接',
        'url': 'https://example.com/built-in',
        'target': 'builtIn',
      }),
    ).page('home')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(definition: builtInPage, data: const {}),
      ),
    );
    await tester.tap(find.text('内置链接'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(InAppBrowserPage), findsOneWidget);
    expect(launcher.launches, hasLength(1));
    expect(tester.takeException(), isNull);
  });
}
