import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

const String _pluginId = 'org.demo.needslogin';
const String _viewId = 'auth';

/// 固定返回指定页面的传输层：真实教务失效是 200 + 登录页，不是 401/403。
class _PageTransport implements NetworkTransport {
  _PageTransport(this.body);

  final String body;
  final List<TransportRequest> requests = [];

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request);
    return TransportResponse(status: 200, body: body);
  }
}

Map<String, Object?> _manifest() => {
  'schemaVersion': 2,
  'id': _pluginId,
  'name': '登录失效判定',
  'description': '断言失败映射 needsLogin 的回归测试',
  'functionType': 'page',
  'category': 'tools',
  'version': '0.1.0',
  'hostRange': '>=1.0.0 <2.0.0',
  'license': 'MIT',
  'permissions': [
    {
      'capability': 'network.request',
      'origins': ['https://school.example'],
    },
    {'capability': 'data.write', 'origins': <Object?>[]},
  ],
  'dependencies': <Object?>[],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'refresh', 'view': _viewId},
  ],
};

Map<String, Object?> _step(Object? value, String saveAs) => {
  'id': saveAs,
  'op': 'set',
  'value': value,
  'saveAs': saveAs,
};

Map<String, Object?> _emit(String input, [String? saveAs]) => {
  'id': 'emit${input[0].toUpperCase()}${input.substring(1)}',
  'op': 'emit',
  'input': input,
  'saveAs': saveAs ?? input,
};

Map<String, Object?> _requestAndAssert({
  required String id,
  String? errorKind,
  String message = '登录状态已失效，请重新验证手机号',
}) => {
  'id': id,
  'steps': [
    {
      'id': 'menu',
      'op': 'request',
      'method': 'GET',
      'url': 'https://school.example/menu',
      'responseType': 'html',
      'saveAs': 'menuPage',
    },
    {
      'id': 'session',
      'op': 'assert',
      'input': 'menuPage',
      'notContains': 'login_slogin',
      'message': message,
      'errorKind': ?errorKind,
    },
    _step(true, 'writeback'),
    _step('菜单已同步', 'syncSummary'),
    _emit('writeback'),
    _emit('syncSummary'),
  ],
};

Map<String, Object?> _courseFlow({
  required String id,
  required String teacher,
}) => {
  'id': id,
  'steps': [
    _step([
      {
        'id': '2026-2027-1',
        'name': '2026-2027 第一学期',
        'startDate': '2026-08-31',
        'totalWeeks': 20,
      },
    ], 'semesters'),
    _step([
      {
        'id': 'C1',
        'semesterId': '2026-2027-1',
        'name': '高等数学',
        'teacher': teacher,
        'credit': 4,
      },
    ], 'courses'),
    _step(true, 'writeback'),
    _step('课表已同步', 'syncSummary'),
    _step('jwglxt', 'sourceId'),
    _emit('semesters'),
    _emit('courses'),
    _emit('writeback'),
    _emit('syncSummary'),
    _emit('sourceId'),
  ],
};

Map<String, Object?> _flows({bool includeLoginAssert = false}) => {
  'schemaVersion': 2,
  'flows': {
    'refresh': {
      'id': 'refresh',
      'steps': [
        // 参考实现的做法：onLoad 把数据源置为启用（tap 后还会再跑一次 onLoad）。
        _step(true, 'jwglxtEnabled'),
        _step('未同步', 'jwglxtStatusLabel'),
        _emit('jwglxtEnabled'),
        _emit('jwglxtStatusLabel'),
      ],
    },
    'enable': {
      'id': 'enable',
      'steps': [_step(true, 'jwglxtEnabled'), _emit('jwglxtEnabled')],
    },
    if (includeLoginAssert) ...{
      'syncLoginLost': _requestAndAssert(
        id: 'syncLoginLost',
        errorKind: 'needsLogin',
      ),
      'syncPlainFail': _requestAndAssert(
        id: 'syncPlainFail',
        message: '课表页面结构可能已变化',
      ),
    },
    'syncCourseA': _courseFlow(id: 'syncCourseA', teacher: '张老师'),
    'syncCourseB': _courseFlow(id: 'syncCourseB', teacher: '李老师'),
  },
};

Map<String, Object?> _views({
  required Map<String, Object?> sourceSync,
  required List<Map<String, Object?>> buttons,
}) => {
  'schemaVersion': 2,
  'pages': {
    _viewId: {
      'title': '同步',
      'actions': {'refresh': 'refresh', 'enable': 'enable'},
      'onLoad': 'refresh',
      'sourceSync': sourceSync,
      'root': {
        'type': 'column',
        'children': [
          for (final button in buttons)
            {
              'type': 'button',
              'label': button['label'],
              'action': button['action'],
            },
        ],
      },
    },
  },
};

ExternalPlugin _plugin({
  required Map<String, Object?> sourceSync,
  required List<Map<String, Object?>> buttons,
  bool includeLoginAssert = false,
}) => ExternalPlugin.fromJson(
  manifestSource: jsonEncode(_manifest()),
  flowsSource: jsonEncode(_flows(includeLoginAssert: includeLoginAssert)),
  viewsSource: jsonEncode(_views(sourceSync: sourceSync, buttons: buttons)),
);

Map<String, Object?> _entry(
  String action,
  String sourceId,
  String enabledField, {
  String? label,
}) => {
  'action': action,
  'sourceId': sourceId,
  'enabledField': enabledField,
  'label': ?label,
};

class _NoSaveVault extends Vault {
  _NoSaveVault({
    required super.directory,
    required super.keyStore,
    required super.crypto,
  });

  @override
  Future<void> save() async {}
}

Future<void> _pumpFrames(WidgetTester tester, [int frames = 8]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _waitUntil(
  WidgetTester tester,
  bool Function() predicate, {
  int frames = 120,
}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (predicate()) {
      await tester.pump();
      return;
    }
  }
  fail(
    '条件在限定帧内未满足；当前页面数据：'
    '${jsonEncode(_pageWidget(tester).data, toEncodable: (value) => value is Set ? value.toList() : value.toString())}',
  );
}

DeclarativePage _pageWidget(WidgetTester tester) =>
    tester.widget<DeclarativePage>(find.byType(DeclarativePage));

Future<void> _mount(
  WidgetTester tester,
  AppState state,
  ExternalPlugin plugin, {
  NetworkTransport? transport,
}) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        home: ExternalPluginPage(
          key: UniqueKey(),
          pluginId: _pluginId,
          viewId: _viewId,
          pluginOverride: plugin,
          transportOverride: transport,
          grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
        ),
      ),
    ),
  );
  await _pumpFrames(tester, 4);
}

const String _loginPageHtml =
    '<html><body><div class=login_slogin>请登录</div></body></html>';

void main() {
  late Directory dir;
  late AppState state;

  setUp(() async {
    await appPlugins.detachStore();
    dir = await Directory.systemTemp.createTemp('s38_needs_login_');
    state = AppState(
      vault: _NoSaveVault(
        directory: dir,
        keyStore: InMemoryKeyStore(),
        crypto: CryptoService(),
      ),
    );
    await state.init();
    expect(await state.createVault(), isTrue);
  });

  tearDown(() async {
    state.dispose();
    await appPlugins.detachStore();
    for (var i = 0; i < 10; i++) {
      try {
        if (await dir.exists()) await dir.delete(recursive: true);
        break;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });

  testWidgets('200 + 登录页：errorKind=needsLogin 的断言失败映射为需要重新登录', (tester) async {
    final plugin = _plugin(
      includeLoginAssert: true,
      sourceSync: {
        'loginSync': [
          _entry('syncLoginLost', 'jwglxt', 'jwglxtEnabled', label: '新教务'),
        ],
      },
      buttons: const [
        {'label': '启用数据源', 'action': 'enable'},
        {'label': '登录同步', 'action': 'loginSync'},
      ],
    );
    final transport = _PageTransport(_loginPageHtml);
    await _mount(tester, state, plugin, transport: transport);
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          _pageWidget(tester).data['jwglxtEnabled'] == true,
    );
    await tester.tap(find.text('登录同步'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          (_pageWidget(tester).data['sourceSyncDatasetResults'] as List?)
                  ?.length ==
              1,
    );
    final data = _pageWidget(tester).data;
    expect(data['syncResultNeedsLogin'], isTrue);
    expect(data['syncResultSummary'], contains('需要重新登录'));
    final dataset = (data['sourceSyncDatasetResults'] as List).cast<Map>();
    expect(dataset.single['statusLabel'], '需要重新登录');
    expect(dataset.single['needsLogin'], isTrue);
    expect(transport.requests, hasLength(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('普通断言失败不算登录失效：仍按同步失败处理', (tester) async {
    final plugin = _plugin(
      includeLoginAssert: true,
      sourceSync: {
        'plainSync': [
          _entry('syncPlainFail', 'jwglxt', 'jwglxtEnabled', label: '新教务'),
        ],
      },
      buttons: const [
        {'label': '启用数据源', 'action': 'enable'},
        {'label': '普通同步', 'action': 'plainSync'},
      ],
    );
    final transport = _PageTransport(_loginPageHtml);
    await _mount(tester, state, plugin, transport: transport);
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          _pageWidget(tester).data['jwglxtEnabled'] == true,
    );
    await tester.tap(find.text('普通同步'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          (_pageWidget(tester).data['sourceSyncDatasetResults'] as List?)
                  ?.length ==
              1,
    );
    final data = _pageWidget(tester).data;
    expect(data['syncResultNeedsLogin'], isFalse);
    final dataset = (data['sourceSyncDatasetResults'] as List).cast<Map>();
    expect(dataset.single['statusLabel'], '同步失败');
    expect(dataset.single['needsLogin'], isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('同步后打开详情 sheet，渲染「更新」与旧值→新值', (tester) async {
    final plugin = _plugin(
      sourceSync: {
        'courseSyncA': [
          _entry('syncCourseA', 'jwglxt', 'jwglxtEnabled', label: '课表'),
        ],
        'courseSyncB': [
          _entry('syncCourseB', 'jwglxt', 'jwglxtEnabled', label: '课表'),
        ],
      },
      buttons: const [
        {'label': '启用数据源', 'action': 'enable'},
        {'label': '同步 A', 'action': 'courseSyncA'},
        {'label': '同步 B', 'action': 'courseSyncB'},
      ],
    );
    await _mount(tester, state, plugin);
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          _pageWidget(tester).data['jwglxtEnabled'] == true,
    );
    await tester.tap(find.text('同步 A'));
    await _waitUntil(
      tester,
      () =>
          _pageWidget(tester).data['syncBusy'] == false &&
          _pageWidget(tester).data['syncSummary'] == '同步完成：1 个数据源已保存',
    );
    await tester.tap(find.text('同步 B'));
    await _waitUntil(
      tester,
      () => state.repository!.document.courses.any(
        (course) => course.teacher == '李老师',
      ),
    );
    // 等 SnackBar 入场动画结束再点「详情」，否则这次点击落不到命中区域。
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('详情'));
    await tester.pumpAndSettle();
    expect(find.text('同步详情'), findsOneWidget);
    expect(find.text('更新'), findsOneWidget);
    // 课程明细是「教师 · 学分」这类拼接文案，这里只校验旧值/新值都渲染出来。
    expect(find.textContaining('原来 张老师'), findsOneWidget);
    expect(find.textContaining('现在 李老师'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
