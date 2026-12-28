import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/ui/external_plugin_page.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:provider/provider.dart';

/// 流程实时进度接进面板（宿主 1.37.0 / 解 A-23）：动作执行期间 formSheet 声明
/// 的 progressField/progressTextField 实时刷新，结束后清理。
const String _pluginId = 'org.demo.flowprogress';

Map<String, Object?> _manifest() => {
  'schemaVersion': 2,
  'id': _pluginId,
  'name': '登录进度回归',
  'description': '面板实时进度总线回归',
  'functionType': 'page',
  'category': 'tools',
  'version': '0.1.0',
  'hostRange': '>=1.6.0 <2.0.0',
  'license': 'MIT',
  'permissions': [
    {
      'capability': 'network.request',
      'origins': ['https://school.example'],
    },
  ],
  'dependencies': <Object?>[],
  'entry': {'flows': 'flows.json', 'views': 'views.json'},
  'contributes': [
    {'slot': 'ui.page', 'flow': 'submitLogin', 'view': 'login'},
  ],
};

Map<String, Object?> _flows() => {
  'schemaVersion': 2,
  'flows': {
    'submitLogin': {
      'id': 'submitLogin',
      'steps': [
        {'id': 'seed', 'op': 'set', 'value': true, 'saveAs': 'started'},
        {
          'id': 'fetch',
          'op': 'request',
          'method': 'GET',
          'url': 'https://school.example/login',
          'responseType': 'text',
          'saveAs': 'page',
        },
        {'id': 'done', 'op': 'set', 'value': '登录成功', 'saveAs': 'message'},
        {'id': 'emit', 'op': 'emit', 'input': 'message', 'saveAs': 'message'},
      ],
    },
  },
};

Map<String, Object?> _sheetRoot({
  String? progressField,
  String? progressTextField,
  String? progressTextTemplate,
}) => {
  'type': 'formSheet',
  'label': '统一身份认证',
  'title': '短信号码登录',
  'fields': [
    {'name': 'phone', 'label': '手机号', 'keyboard': 'phone'},
  ],
  'actions': [
    {'label': '登录', 'action': 'submitLogin'},
  ],
  'progressField': ?progressField,
  'progressTextField': ?progressTextField,
  'progressTextTemplate': ?progressTextTemplate,
};

Map<String, Object?> _views({
  String? progressField,
  String? progressTextField,
  String? progressTextTemplate,
}) => {
  'schemaVersion': 2,
  'pages': {
    'login': {
      'title': '认证',
      'actions': {'submitLogin': 'submitLogin'},
      'root': {
        'type': 'column',
        'children': [
          _sheetRoot(
            progressField: progressField,
            progressTextField: progressTextField,
            progressTextTemplate: progressTextTemplate,
          ),
          {'type': 'styledText', 'value': '{{message}}'},
        ],
      },
    },
  },
};

ExternalPlugin _plugin({
  String? progressField,
  String? progressTextField,
  String? progressTextTemplate,
}) => ExternalPlugin.fromJson(
  manifestSource: jsonEncode(_manifest()),
  flowsSource: jsonEncode(_flows()),
  viewsSource: jsonEncode(
    _views(
      progressField: progressField,
      progressTextField: progressTextField,
      progressTextTemplate: progressTextTemplate,
    ),
  ),
  hostVersion: '1.6.0',
);

/// 卡在第一次网络请求上的传输层：让流程停在第二步，便于观察中间态进度。
class _GateTransport implements NetworkTransport {
  final Completer<TransportResponse> gate = Completer<TransportResponse>();
  final List<TransportRequest> requests = [];

  @override
  Future<TransportResponse> send(TransportRequest request) {
    requests.add(request);
    return gate.future;
  }
}

List<LinearProgressIndicator> _bars(WidgetTester tester) => tester
    .widgetList<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
    .toList();

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.text('统一身份认证'));
  await tester.pumpAndSettle();
}

void main() {
  test('进度总线：只有开始过的动作能发布，结束时清空', () {
    final bus = DeclarativePageProgressController();
    addTearDown(bus.dispose);
    expect(bus.overlay.value, isEmpty);
    expect(bus.activeAction, isNull);

    // 没 begin 过的动作写不进来。
    bus.publish('submitLogin', {'progress': 0.5});
    expect(bus.overlay.value, isEmpty);

    bus.begin('submitLogin');
    bus.publish('submitLogin', {'progress': 0.5});
    expect(bus.overlay.value, {'progress': 0.5});
    // 旧动作迟到的步骤不能污染新一轮。
    bus.begin('other');
    bus.publish('submitLogin', {'progress': 0.9});
    expect(bus.overlay.value, isEmpty);
    bus.publish('other', {'progress': 0.2});
    expect(bus.overlay.value, {'progress': 0.2});

    bus.end('submitLogin');
    expect(bus.overlay.value, {'progress': 0.2});
    bus.end('other');
    expect(bus.overlay.value, isEmpty);
    expect(bus.activeAction, isNull);
  });

  testWidgets('面板总线发布进度时渲染进度条与文案，结束后清理', (tester) async {
    final bus = DeclarativePageProgressController();
    addTearDown(bus.dispose);
    final page = DeclarativeViews.parse(
      _views(
        progressField: 'loginProgress',
        progressTextField: 'loginProgressText',
        progressTextTemplate: '提交中 {{completed}}/{{total}}',
      ),
    ).page('login')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DeclarativePage(
          definition: page,
          data: const {},
          onSeededActionChecked: (_, _) async => true,
          progressController: bus,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openSheet(tester);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    bus.begin('submitLogin');
    bus.publish('submitLogin', {
      'loginProgress': 0.0,
      'loginProgressText': '提交中 0/4',
    });
    await tester.pump();
    // 0 表示还没完成任何一步：进度条为不确定态（value 为 null）。
    expect(_bars(tester).single.value, isNull);
    expect(find.text('提交中 0/4'), findsOneWidget);

    bus.publish('submitLogin', {
      'loginProgress': 0.5,
      'loginProgressText': '提交中 2/4',
    });
    await tester.pump();
    expect(_bars(tester).single.value, 0.5);
    expect(find.text('提交中 2/4'), findsOneWidget);

    bus.end('submitLogin');
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.textContaining('提交中'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('流程执行期间面板读到实时进度，结束后进度条与文案清空', (tester) async {
    final plugin = _plugin(
      progressField: 'loginProgress',
      progressTextField: 'loginProgressText',
      progressTextTemplate: '提交中 {{completed}}/{{total}}',
    );
    final transport = _GateTransport();
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: ExternalPluginPage(
            pluginId: _pluginId,
            viewId: 'login',
            pluginOverride: plugin,
            grantOverride: PluginGrant.fromManifestApproved(plugin.manifest),
            transportOverride: transport,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openSheet(tester);
    await tester.tap(find.text('登录'));
    await tester.pump();
    await tester.pump();
    await tester.pump();

    // 流程停在第二步（1/4）：面板已经能读到实时值与文案。
    expect(transport.requests, hasLength(1));
    final bars = _bars(tester).where((bar) => bar.value != null).toList();
    expect(bars, hasLength(1));
    expect(bars.single.value, closeTo(0.25, 1e-9));
    expect(find.text('提交中 1/4'), findsOneWidget);

    transport.gate.complete(const TransportResponse(status: 200, body: 'ok'));
    await tester.pumpAndSettle();
    expect(_bars(tester), isEmpty);
    expect(find.textContaining('提交中'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
