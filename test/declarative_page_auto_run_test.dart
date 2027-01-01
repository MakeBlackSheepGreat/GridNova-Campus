import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

Map<String, Object?> _doc({
  Object? autoRun = const [
    {'action': 'restore', 'whenVar': 'sessionRestorePending'},
  ],
  Map<String, Object?>? actions,
}) => {
  'schemaVersion': 2,
  'pages': {
    'auth': {
      'title': '登录与同步',
      'actions': actions ?? {'restore': 'restoreSession'},
      'autoRun': autoRun,
      'root': {
        'type': 'column',
        'children': [
          {'type': 'text', 'value': {'field': 'hint'}},
        ],
      },
    },
  },
};

PageDefinition _page([Map<String, Object?>? doc]) =>
    DeclarativeViews.parse(doc ?? _doc()).page('auth')!;

Widget _host(
  PageDefinition page,
  Map<String, Object?> data,
  List<({String action, DeclarativeActionSource source})> calls, {
  bool enabled = true,
  bool busy = false,
  DateTime Function()? now,
}) => MaterialApp(
  home: TickerMode(
    enabled: enabled,
    child: DeclarativePage(
      definition: page,
      data: data,
      isBusy: () => busy,
      now: now,
      onActionWithSource: (action, source) =>
          calls.add((action: action, source: source)),
    ),
  ),
);

void main() {
  test('autoRun 解析出动作、条件与默认节流间隔，并拒绝非法声明', () {
    final spec = _page().autoRun.single;
    expect(spec.action, 'restore');
    expect(spec.whenVar, 'sessionRestorePending');
    expect(spec.whenEquals, isNull);
    expect(spec.minIntervalSeconds, 30);

    final custom = _page(
      _doc(
        autoRun: const [
          {
            'action': 'restore',
            'whenVar': 'needsReauth',
            'whenEquals': '1',
            'minIntervalSeconds': 0,
          },
        ],
      ),
    ).autoRun.single;
    expect(custom.whenEquals, '1');
    expect(custom.minIntervalSeconds, 0);
  });

  test('autoRun 目标必须是本页已绑定动作，不能是路由或数据源组', () {
    void expectInvalid(Map<String, Object?> doc) => expect(
      () => DeclarativeViews.parse(doc),
      throwsA(isA<PluginFailure>()),
    );
    // 未绑定的动作 id。
    expectInvalid(
      _doc(autoRun: const [{'action': 'ghost', 'whenVar': 'x'}], actions: {}),
    );
    // 指向路由。
    final routed = _doc();
    final page = (routed['pages'] as Map)['auth'] as Map;
    page['routes'] = {'restore': 'home'};
    expectInvalid(routed);
    // 指向数据源组。
    final grouped = _doc();
    final gpage = (grouped['pages'] as Map)['auth'] as Map;
    gpage['sourceSync'] = {
      'restore': [
        {'action': 'restore', 'sourceId': 's1', 'enabledField': 'on1'},
      ],
    };
    expectInvalid(grouped);
    // 超过 4 条 / 非法节流值 / 非法条件类型。
    expectInvalid(
      _doc(
        autoRun: List.generate(
          5,
          (_) => {'action': 'restore', 'whenVar': 'x'},
        ),
      ),
    );
    expectInvalid(
      _doc(
        autoRun: const [
          {'action': 'restore', 'whenVar': 'x', 'minIntervalSeconds': 9999},
        ],
      ),
    );
    expectInvalid(
      _doc(
        autoRun: const [
          {'action': 'restore', 'whenVar': 'x', 'whenEquals': [1, 2]},
        ],
      ),
    );
  });

  testWidgets('条件成立时自动派发一次，来源标记为 autoRun', (tester) async {
    final calls = <({String action, DeclarativeActionSource source})>[];
    final page = _page();
    await tester.pumpWidget(
      _host(page, const {'sessionRestorePending': true}, calls),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(calls, hasLength(1));
    expect(calls.single.action, 'restore');
    expect(calls.single.source, DeclarativeActionSource.autoRun);
  });

  testWidgets('条件不成立时不派发', (tester) async {
    final calls = <({String action, DeclarativeActionSource source})>[];
    await tester.pumpWidget(
      _host(_page(), const {'sessionRestorePending': false}, calls),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(calls, isEmpty);
  });

  testWidgets('默认节流间隔内条件反复成立也只会派发一次', (tester) async {
    final calls = <({String action, DeclarativeActionSource source})>[];
    final page = _page();
    await tester.pumpWidget(
      _host(page, const {'sessionRestorePending': true}, calls),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    for (var i = 0; i < 4; i++) {
      await tester.pumpWidget(
        _host(page, {'sessionRestorePending': true, 'tick': i}, calls),
      );
      await tester.pumpAndSettle(const Duration(seconds: 2));
    }
    expect(calls, hasLength(1));
  });

  testWidgets('条件真→假→真后允许再次自动派发（不节流时）', (tester) async {
    final calls = <({String action, DeclarativeActionSource source})>[];
    var clock = DateTime.utc(2027, 1, 2, 0, 0, 0);
    final page = _page(
      _doc(
        autoRun: const [
          {
            'action': 'restore',
            'whenVar': 'sessionRestorePending',
            'minIntervalSeconds': 0,
          },
        ],
      ),
    );
    await tester.pumpWidget(
      _host(page, const {'sessionRestorePending': true}, calls, now: () => clock),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(calls, hasLength(1));
    clock = clock.add(const Duration(seconds: 2));
    await tester.pumpWidget(
      _host(page, const {'sessionRestorePending': false}, calls, now: () => clock),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    clock = clock.add(const Duration(seconds: 2));
    await tester.pumpWidget(
      _host(page, const {'sessionRestorePending': true}, calls, now: () => clock),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(calls, hasLength(2));
  });

  testWidgets('页面不可见或宿主正忙时不自动派发', (tester) async {
    final hidden = <({String action, DeclarativeActionSource source})>[];
    await tester.pumpWidget(
      _host(
        _page(),
        const {'sessionRestorePending': true},
        hidden,
        enabled: false,
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(hidden, isEmpty);

    final busy = <({String action, DeclarativeActionSource source})>[];
    await tester.pumpWidget(
      _host(
        _page(),
        const {'sessionRestorePending': true},
        busy,
        busy: true,
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(busy, isEmpty);
  });

  testWidgets('页面 onLoad 刚派发时自愈动作让位，不会抢首屏数据', (tester) async {
    final calls = <({String action, DeclarativeActionSource source})>[];
    final page = _page();
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {'sessionRestorePending': true},
          onActionWithSource: (action, source) =>
              calls.add((action: action, source: source)),
          // 宿主正忙（onLoad 在跑）：自愈动作必须等。
          isBusy: () => true,
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(calls, isEmpty);
  });
}