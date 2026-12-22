import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/plugins/agent/agent_security.dart';
import 'package:gridnova_campus/plugins/agent/plugin_design_workflow.dart';
import 'package:gridnova_campus/plugins/agent/ptc_sandbox.dart';
import 'package:gridnova_campus/plugins/browser/browser_cdp_session.dart';
import 'package:gridnova_campus/plugins/browser/browser_tools.dart';
import 'package:gridnova_campus/plugins/browser/cdp_client.dart';

class _Model implements AgentModelClient {
  _Model(this.source);
  final String source;
  int calls = 0;
  @override
  Future<AgentModelResponse> complete(AgentModelRequest request) async {
    calls++;
    return AgentModelResponse(text: source);
  }
}

Map<String, Object?> _fixture(String name) =>
    (jsonDecode(
              File(
                'prototypes/p1_runtime/fixtures/demo_school/$name',
              ).readAsStringSync(),
            )
            as Map)
        .cast<String, Object?>();

void main() {
  test('脚本模型 PTC 经 P8 CDP 只读工具取合成页面/表格 → P7 安全管线 → 宿主校验待确认提案', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final expressions = <String>[];
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      socket.listen((dynamic raw) {
        final msg = jsonDecode(raw as String) as Map<String, dynamic>;
        final expr = (msg['params'] as Map)['expression'] as String;
        expressions.add(expr);
        final value = expr.contains('document.body')
            ? {
                'title': '合成教务系统',
                'url': 'https://jw.demo.invalid/',
                'text': '2026 秋 课程表',
                'headings': ['我的课表'],
                'links': [],
              }
            : {
                'found': true,
                'headers': ['课程', '时间', '地点'],
                'rows': [
                  ['高等数学', '周一 1-2节', 'A101'],
                  ['大学物理', '周三 3-4节', 'B203'],
                ],
              };
        socket.add(
          jsonEncode({
            'id': msg['id'],
            'result': {
              'result': {'type': 'object', 'value': value},
            },
          }),
        );
      });
    });
    final cdp = await CdpClient.connect(
      Uri.parse('ws://127.0.0.1:${server.port}/devtools/page/fixture'),
    );
    addTearDown(cdp.close);
    final program = {
      'format': kPtcProgramFormat,
      'version': kPtcProgramVersion,
      'instructions': [
        {
          'op': 'call',
          'tool': 'browser.snapshot',
          'arguments': {},
          'saveAs': 'page',
        },
        {
          'op': 'call',
          'tool': 'browser.readTable',
          'arguments': {'selector': '#timetable'},
          'saveAs': 'table',
        },
        {
          'op': 'return',
          'value': {
            r'$literal': {
              'manifest': _fixture('manifest.json'),
              'flows': _fixture('flows.json'),
              'views': _fixture('views.json'),
            },
          },
        },
      ],
    };
    final fence = String.fromCharCode(96) * 3;
    final model = _Model('${fence}json\n${jsonEncode(program)}\n$fence');
    final outcome =
        await PluginDesignWorkflow(
          client: model,
          security: HostSecurityPipeline(
            classifier: const LexicalSafetyClassifier(),
          ),
          sandboxTools: BrowserReadOnlyTools.registry(
            CdpBrowserReadSession(cdp),
          ),
        ).design(
          config: const AgentConfig(
            provider: AgentProvider.openai,
            model: 'scripted-ptc',
          ),
          request: '为合成教务系统设计课表插件',
        );
    expect(outcome.status, PluginDesignStatus.awaitingConfirmation);
    expect(outcome.proposal!.pluginId, 'org.demo.timetable');
    expect(outcome.sandbox!.toolCalls, 2);
    expect(expressions, hasLength(2));
    expect(expressions.every((e) => e.startsWith('(() => {')), isTrue);
    expect(expressions[1], contains('"#timetable"'));
    expect(model.calls, 1);
  });
}
