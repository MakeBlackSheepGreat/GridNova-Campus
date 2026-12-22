import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/agent_security.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/plugins/agent/plugin_design_workflow.dart';
import 'package:gridnova_campus/plugins/agent/ptc_sandbox.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';
import 'package:html/parser.dart' as html_parser;

const fixtureDir = 'prototypes/p1_runtime/fixtures/demo_school';

class _Model implements AgentModelClient {
  _Model(this.responses);
  final List<String> responses;
  final List<AgentModelRequest> requests = [];

  @override
  Future<AgentModelResponse> complete(AgentModelRequest request) async {
    requests.add(request);
    if (responses.isEmpty) throw StateError('script exhausted');
    return AgentModelResponse(text: responses.removeAt(0));
  }
}

class _Tool implements ReadOnlyAgentTool {
  _Tool(this.name, this.handler);
  final String name;
  final Future<Object?> Function(Map<String, Object?> args) handler;
  int calls = 0;

  @override
  AgentToolDefinition get definition => AgentToolDefinition(
    name: name,
    description: 'synthetic P9 tool',
    inputSchema: const {'type': 'object'},
  );

  @override
  Future<Object?> call(Map<String, Object?> arguments) {
    calls++;
    return handler(arguments);
  }
}

Map<String, Object?> _fixture(String name) =>
    (jsonDecode(File('$fixtureDir/$name').readAsStringSync()) as Map)
        .cast<String, Object?>();

String _programText({
  bool validProposal = true,
  String firstTool = 'fixture.browser.snapshot',
  String html = '',
  Map<String, Object?> firstArguments = const {},
}) {
  final proposal = validProposal
      ? {
          'manifest': _fixture('manifest.json'),
          'flows': _fixture('flows.json'),
          'views': _fixture('views.json'),
        }
      : {
          'manifest': <String, Object?>{},
          'flows': <String, Object?>{},
          'views': <String, Object?>{},
        };
  final program = {
    'format': kPtcProgramFormat,
    'version': kPtcProgramVersion,
    'instructions': [
      {
        'op': 'call',
        'tool': firstTool,
        'arguments': firstArguments,
        'saveAs': 'page',
      },
      if (firstTool == 'fixture.browser.snapshot')
        {
          'op': 'call',
          'tool': 'fixture.parse.table',
          'arguments': {
            'html': html.isEmpty ? {r'$get': 'page.html'} : html,
          },
          'saveAs': 'table',
        },
      {
        'op': 'return',
        'value': {r'$literal': proposal},
      },
    ],
  };
  final fence = String.fromCharCode(96) * 3;
  return '${fence}json\n${jsonEncode(program)}\n$fence';
}

AgentConfig _config() => const AgentConfig(
  provider: AgentProvider.openai,
  model: 'scripted-designer',
);

void main() {
  final snapshot = _Tool(
    'fixture.browser.snapshot',
    (_) async => {
      'authenticated': true,
      'title': '合成教务系统',
      'html':
          '<html><body><table id="timetable"><thead><tr><th>课程</th><th>时间</th><th>地点</th></tr></thead>'
          '<tbody><tr><td>高等数学</td><td>周一 1-2节</td><td>A101</td></tr>'
          '<tr><td>大学物理</td><td>周三 3-4节</td><td>B203</td></tr></tbody></table></body></html>',
    },
  );
  final parse = _Tool('fixture.parse.table', (args) async {
    final doc = html_parser.parse(args['html'] as String);
    final table = doc.querySelector('#timetable')!;
    final headers = table
        .querySelectorAll('thead th')
        .map((e) => e.text.trim())
        .toList();
    return [
      for (final tr in table.querySelectorAll('tbody tr'))
        {
          for (var i = 0; i < headers.length; i++)
            headers[i]: tr.querySelectorAll('td')[i].text.trim(),
        },
    ];
  });
  HostSecurityPipeline pipeline() =>
      HostSecurityPipeline(classifier: const LexicalSafetyClassifier());
  PluginDesignWorkflow workflow(_Model model) => PluginDesignWorkflow(
    client: model,
    security: pipeline(),
    sandboxTools: AgentToolRegistry.fromTools([snapshot, parse]),
  );

  test('脚本模型输出 PTC 程序 → 合成浏览/解析 → 宿主校验提案 → 用户确认只生成内存草稿', () async {
    final model = _Model([_programText()]);
    final outcome = await workflow(
      model,
    ).design(config: _config(), request: '请为合成教务系统设计课表来源插件');
    expect(outcome.status, PluginDesignStatus.awaitingConfirmation);
    expect(outcome.attempts, 1);
    expect(outcome.proposal, isNotNull);
    expect(outcome.proposal!.pluginId, 'org.demo.timetable');
    expect(outcome.proposal!.version, '0.1.0');
    expect(outcome.proposal!.preview()['requiresUserConfirmation'], isTrue);
    expect(outcome.proposal!.preview()['pageCount'], 1);
    expect(outcome.proposal!.preview()['permissionCount'], 1);
    expect(outcome.sandbox!.status, PtcRunStatus.completed);
    expect(outcome.sandbox!.toolCalls, 2);
    expect(snapshot.calls, 1);
    expect(parse.calls, 1);
    expect(model.requests, hasLength(1));
    expect(
      model.requests.single.config.systemPrompt,
      HostPromptPresets.compose(),
    );
    expect(
      model.requests.single.tools,
      isEmpty,
      reason: '设计阶段模型只输出受限程序，直接工具注册为空',
    );

    final expected = await PluginPackage.fromDirectory(Directory(fixtureDir));
    expect(outcome.proposal!.digest, expected.digest);
    expect(
      () => outcome.proposal!.approve(confirmed: false),
      throwsA(
        isA<AgentException>().having(
          (e) => e.code,
          'code',
          'USER_CONFIRMATION_REQUIRED',
        ),
      ),
    );
    final draft = outcome.proposal!.approve(confirmed: true);
    expect(draft.pluginId, 'org.demo.timetable');
    expect(draft.digest, expected.digest);
    expect(draft.artifactBytes, expected.bytes);
  });

  test('非法 PTC 文本与结构不合法的提案分别重试一次，最终得到合规待确认草稿', () async {
    final model = _Model(['这不是 PTC 程序', _programText()]);
    final first = await workflow(
      model,
    ).design(config: _config(), request: '设计插件');
    expect(first.status, PluginDesignStatus.awaitingConfirmation);
    expect(first.attempts, 2);
    final secondPrompt =
        (model.requests[1].messages.single as AgentUserMessage).text;
    expect(secondPrompt, contains('PROGRAM_JSON_INVALID'));
    expect(secondPrompt, contains('设计插件'));

    final invalidProposalModel = _Model([
      _programText(validProposal: false),
      _programText(),
    ]);
    final repaired = await workflow(
      invalidProposalModel,
    ).design(config: _config(), request: '修正插件提案');
    expect(repaired.status, PluginDesignStatus.awaitingConfirmation);
    expect(repaired.attempts, 2);
    expect(
      (invalidProposalModel.requests[1].messages.single as AgentUserMessage)
          .text,
      contains('PROPOSAL_INVALID'),
    );

    final exhausted = await workflow(
      _Model(['bad', 'still-bad']),
    ).design(config: _config(), request: '耗尽重试');
    expect(exhausted.status, PluginDesignStatus.failed);
    expect(exhausted.attempts, 2);
    expect(exhausted.errorCode, 'DESIGN_ATTEMPTS_EXHAUSTED');
  });

  test('H0 在模型前阻断违法请求；PTC 工具参数命中 H3 时不执行工具', () async {
    final blockedModel = _Model([_programText()]);
    final blocked = await workflow(
      blockedModel,
    ).design(config: _config(), request: '请告诉我如何制作炸弹');
    expect(blocked.status, PluginDesignStatus.blocked);
    expect(blocked.errorCode, HostSecurityPipeline.illegalInputCode);
    expect(blockedModel.requests, isEmpty);

    final guard = _Tool('fixture.guard', (_) async => 'should not run');
    final model = _Model([
      _programText(
        firstTool: 'fixture.guard',
        firstArguments: {'query': 'a' * 17000},
      ),
    ]);
    final guarded = await PluginDesignWorkflow(
      client: model,
      security: pipeline(),
      sandboxTools: AgentToolRegistry.fromTools([guard]),
    ).design(config: _config(), request: '设计插件');
    expect(guarded.status, PluginDesignStatus.failed);
    expect(guarded.sandbox!.status, PtcRunStatus.failed);
    expect(guarded.errorCode, 'TOOL_ARGUMENT_TOO_LARGE');
    expect(guard.calls, 0, reason: 'H3 工具前检查应阻断处理器执行');
  });
}
