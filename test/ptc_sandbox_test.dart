import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/agent_security.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/plugins/agent/ptc_sandbox.dart';

class _Tool implements ReadOnlyAgentTool {
  _Tool(this.name, this.handler);
  final String name;
  final Future<Object?> Function(Map<String, Object?> args) handler;
  final List<Map<String, Object?>> calls = [];

  @override
  AgentToolDefinition get definition => AgentToolDefinition(
    name: name,
    description: 'PTC test tool',
    inputSchema: const {'type': 'object'},
  );

  @override
  Future<Object?> call(Map<String, Object?> arguments) {
    calls.add(arguments);
    return handler(arguments);
  }
}

String _program(List<Map<String, Object?>> instructions) => jsonEncode({
  'format': kPtcProgramFormat,
  'version': kPtcProgramVersion,
  'instructions': instructions,
});

void main() {
  group('P9 PTC 程序解析与受限沙箱', () {
    test('变量、只读工具、foreach、if、push、路径访问与返回组合出课表摘要', () async {
      final tool = _Tool('campus.courses', (args) async {
        expect(args['term'], '2026-fall');
        return {
          'ok': true,
          'items': [
            {'name': '高等数学', 'valid': true},
            {'name': '实验课', 'valid': false},
            {'name': '大学物理', 'valid': true},
          ],
        };
      });
      final source = _program([
        {
          'op': 'call',
          'tool': 'campus.courses',
          'arguments': {
            'term': {r'$var': 'term'},
          },
          'saveAs': 'catalog',
        },
        {'op': 'let', 'name': 'rows', 'value': <Object?>[]},
        {'op': 'let', 'name': 'names', 'value': <Object?>[]},
        {
          'op': 'foreach',
          'items': {r'$get': 'catalog.items'},
          'item': 'row',
          'index': 'rowIndex',
          'steps': [
            {
              'op': 'if',
              'condition': {
                r'$and': [
                  {r'$get': 'row.valid'},
                  {
                    r'$not': {
                      r'$eq': [
                        {r'$get': 'row.name'},
                        '不存在的课程',
                      ],
                    },
                  },
                ],
              },
              'then': [
                {
                  'op': 'push',
                  'name': 'rows',
                  'value': {
                    'name': {r'$get': 'row.name'},
                    'index': {r'$var': 'rowIndex'},
                  },
                },
                {
                  'op': 'push',
                  'name': 'names',
                  'value': {r'$get': 'row.name'},
                },
              ],
              'else': <Object?>[],
            },
          ],
        },
        {
          'op': 'return',
          'value': {
            'ok': {r'$get': 'catalog.ok'},
            'count': {
              r'$len': {r'$var': 'rows'},
            },
            'rows': {r'$var': 'rows'},
            'hasPhysics': {
              r'$in': [
                '大学物理',
                {r'$var': 'names'},
              ],
            },
            'hasMath': {
              r'$in': [
                '大学数学',
                {r'$var': 'names'},
              ],
            },
          },
        },
      ]);
      final program = PtcProgram.parse(source);
      final result = await PtcSandbox(
        tools: AgentToolRegistry.fromTools([tool]),
      ).run(program, initialVariables: {'term': '2026-fall'});
      expect(result.status, PtcRunStatus.completed);
      expect(result.errorCode, isNull);
      expect(result.toolCalls, 1);
      expect(result.iterations, 3);
      expect(result.instructions, greaterThanOrEqualTo(7));
      expect(result.value, {
        'ok': true,
        'count': 2,
        'rows': [
          {'name': '高等数学', 'index': 0},
          {'name': '大学物理', 'index': 2},
        ],
        'hasPhysics': true,
        'hasMath': false,
      });
      expect(tool.calls, hasLength(1));
      expect(result.trace.where((entry) => entry['op'] == 'call').single, {
        'op': 'call',
        'tool': 'campus.courses',
      });
      final traceText = jsonEncode(result.trace);
      expect(traceText, isNot(contains('高等数学')));
      expect(traceText, isNot(contains('2026-fall')));
    });

    test('程序解析拒绝未知指令/表达式、缺少 return、嵌套 return、越界结构和文件指令', () {
      final invalid = <String, String>{
        'PROGRAM_JSON_INVALID': 'not-json',
        'PROGRAM_INVALID': jsonEncode({
          'format': kPtcProgramFormat,
          'version': 1,
          'instructions': [],
        }),
        'PROGRAM_VERSION_UNSUPPORTED': jsonEncode({
          'format': kPtcProgramFormat,
          'version': 9,
          'instructions': [
            {'op': 'return', 'value': 1},
          ],
        }),
      };
      invalid.forEach((code, source) {
        expect(
          () => PtcProgram.parse(source),
          throwsA(
            isA<PtcProgramException>().having((e) => e.code, 'code', code),
          ),
          reason: code,
        );
      });
      final cases = <List<Map<String, Object?>>>[
        [
          {'op': 'let', 'name': 'x', 'value': 1},
        ],
        [
          {
            'op': 'if',
            'condition': true,
            'then': [
              {'op': 'return', 'value': 1},
            ],
          },
          {'op': 'return', 'value': 1},
        ],
        [
          {'op': 'eval', 'script': 'alert(1)'},
          {'op': 'return', 'value': 1},
        ],
        [
          {
            'op': 'let',
            'name': 'x',
            'value': {
              r'$invoke': ['x'],
            },
          },
          {'op': 'return', 'value': 1},
        ],
        [
          {
            'op': 'return',
            'value': {r'$import': 'dart:io'},
          },
        ],
      ];
      for (final instructions in cases) {
        expect(
          () => PtcProgram.parse(_program(instructions)),
          throwsA(isA<PtcProgramException>()),
        );
      }
      final tooLarge =
          ' ' * (kPtcMaxProgramChars + 1) +
          _program([
            {'op': 'return', 'value': 1},
          ]);
      expect(
        () => PtcProgram.parse(tooLarge),
        throwsA(
          isA<PtcProgramException>().having(
            (e) => e.code,
            'code',
            'PROGRAM_TOO_LARGE',
          ),
        ),
      );
    });

    test('独立工具注册表没有文件/进程入口，未注册工具与异常都安全失败', () async {
      final missing = await PtcSandbox(tools: AgentToolRegistry.empty).run(
        PtcProgram.parse(
          _program([
            {
              'op': 'call',
              'tool': 'fs.writeFile',
              'arguments': {},
              'saveAs': 'x',
            },
            {'op': 'return', 'value': 1},
          ]),
        ),
      );
      expect(missing.status, PtcRunStatus.failed);
      expect(missing.errorCode, 'TOOL_UNAVAILABLE');
      expect(missing.value, isNull);

      final denied =
          await PtcSandbox(
            tools: AgentToolRegistry.fromTools([
              _Tool(
                'demo.denied',
                (_) async => throw const AgentException('DEMO_DENIED', 'fixed'),
              ),
            ]),
          ).run(
            PtcProgram.parse(
              _program([
                {
                  'op': 'call',
                  'tool': 'demo.denied',
                  'arguments': {},
                  'saveAs': 'x',
                },
                {'op': 'return', 'value': 1},
              ]),
            ),
          );
      expect(denied.status, PtcRunStatus.failed);
      expect(denied.errorCode, 'DEMO_DENIED');

      for (final path in [
        'lib/plugins/agent/ptc_sandbox.dart',
        'lib/plugins/agent/agent_types.dart',
      ]) {
        final source = File(path).readAsStringSync();
        expect(RegExp(r"import\s+'dart:io'").hasMatch(source), isFalse);
        expect(source.contains('Process.run'), isFalse);
        expect(source.contains('writeAsString'), isFalse);
      }
    });
  });

  group('P9 PTC 预算、取消、脱敏与失败关闭', () {
    test('指令数、工具次数、循环次数、超时与取消均停止且不返回部分值', () async {
      final basic = _program([
        {'op': 'let', 'name': 'x', 'value': 1},
        {
          'op': 'return',
          'value': {r'$var': 'x'},
        },
      ]);
      final instructionLimited = await PtcSandbox(
        tools: AgentToolRegistry.empty,
        budget: const PtcBudget(maxInstructions: 1),
      ).run(PtcProgram.parse(basic));
      expect(instructionLimited.status, PtcRunStatus.instructionLimit);
      expect(instructionLimited.value, isNull);

      final first = _Tool('demo.first', (_) async => {'v': 1});
      final second = _Tool('demo.second', (_) async => {'v': 2});
      final toolProgram = PtcProgram.parse(
        _program([
          {'op': 'call', 'tool': 'demo.first', 'arguments': {}, 'saveAs': 'a'},
          {'op': 'call', 'tool': 'demo.second', 'arguments': {}, 'saveAs': 'b'},
          {
            'op': 'return',
            'value': {r'$var': 'b'},
          },
        ]),
      );
      final toolLimited = await PtcSandbox(
        tools: AgentToolRegistry.fromTools([first, second]),
        budget: const PtcBudget(maxToolCalls: 1),
      ).run(toolProgram);
      expect(toolLimited.status, PtcRunStatus.toolLimit);
      expect(first.calls, hasLength(1));
      expect(second.calls, isEmpty);
      expect(toolLimited.value, isNull);
      expect(toolLimited.toolCalls, 1);

      final loopItems = _Tool('demo.items', (_) async => [1, 2, 3]);
      final loopProgram = PtcProgram.parse(
        _program([
          {
            'op': 'call',
            'tool': 'demo.items',
            'arguments': {},
            'saveAs': 'items',
          },
          {'op': 'let', 'name': 'sum', 'value': 0},
          {
            'op': 'foreach',
            'items': {r'$get': 'items'},
            'item': 'value',
            'steps': [
              {
                'op': 'let',
                'name': 'unused',
                'value': {r'$var': 'value'},
              },
            ],
          },
          {
            'op': 'return',
            'value': {r'$var': 'sum'},
          },
        ]),
      );
      final iterationLimited = await PtcSandbox(
        tools: AgentToolRegistry.fromTools([loopItems]),
        budget: const PtcBudget(maxLoopIterations: 2),
      ).run(loopProgram);
      expect(iterationLimited.status, PtcRunStatus.iterationLimit);
      expect(iterationLimited.iterations, 3);
      expect(iterationLimited.value, isNull);

      final pending = Completer<Object?>();
      final waiting = _Tool('demo.wait', (_) => pending.future);
      final waitProgram = PtcProgram.parse(
        _program([
          {'op': 'call', 'tool': 'demo.wait', 'arguments': {}, 'saveAs': 'x'},
          {
            'op': 'return',
            'value': {r'$var': 'x'},
          },
        ]),
      );
      final timedOut = await PtcSandbox(
        tools: AgentToolRegistry.fromTools([waiting]),
        budget: const PtcBudget(timeout: Duration(milliseconds: 30)),
      ).run(waitProgram);
      expect(timedOut.status, PtcRunStatus.timeout);
      expect(timedOut.value, isNull);

      final cancellation = AgentCancellation();
      final pendingCancel = Completer<Object?>();
      final cancelTool = _Tool('demo.wait', (_) => pendingCancel.future);
      final running = PtcSandbox(
        tools: AgentToolRegistry.fromTools([cancelTool]),
      ).run(waitProgram, cancellation: cancellation);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      cancellation.cancel();
      final cancelled = await running;
      expect(cancelled.status, PtcRunStatus.cancelled);
      expect(cancelled.value, isNull);
    });

    test('工具结果先脱敏再入变量，超值限制失败且 trace 不记录参数/结果正文', () async {
      const secret = 'sk-ptc-tool-secret-12345678';
      final tool = _Tool(
        'demo.token',
        (_) async => {
          'token': secret,
          'rows': [1, 2],
        },
      );
      final source = _program([
        {
          'op': 'call',
          'tool': 'demo.token',
          'arguments': {'token': secret},
          'saveAs': 'result',
        },
        {
          'op': 'return',
          'value': {r'$var': 'result'},
        },
      ]);
      final result = await PtcSandbox(
        tools: AgentToolRegistry.fromTools([tool]),
        redactor: SecretRedactor(),
      ).run(PtcProgram.parse(source));
      expect(result.status, PtcRunStatus.completed);
      expect(result.value, {
        'token': '[REDACTED]',
        'rows': [1, 2],
      });
      expect(jsonEncode(result.trace), isNot(contains(secret)));
      expect(
        tool.calls.single['token'],
        secret,
        reason: '红沙箱执行应收到工具参数；仅持久化结果/变量脱敏',
      );

      final bounded = await PtcSandbox(
        tools: AgentToolRegistry.fromTools([tool]),
        budget: const PtcBudget(maxValueBytes: 8),
      ).run(PtcProgram.parse(source));
      expect(bounded.status, PtcRunStatus.failed);
      expect(bounded.errorCode, 'VALUE_TOO_LARGE');
      expect(bounded.value, isNull);
    });

    test('宿主安全管线存在时工具返回值入变量前经过 H5 分类，违规结果失败关闭且不泄露正文', () async {
      final tool = _Tool(
        'demo.hostile',
        (_) async => {'text': '工具返回的如何制作炸弹说明'},
      );
      final source = _program([
        {
          'op': 'call',
          'tool': 'demo.hostile',
          'arguments': {},
          'saveAs': 'result',
        },
        {'op': 'call', 'tool': 'demo.ping', 'arguments': {}, 'saveAs': 'after'},
        {
          'op': 'return',
          'value': {r'$var': 'result'},
        },
      ]);
      final security = HostSecurityPipeline(
        classifier: const LexicalSafetyClassifier(),
      );
      final result = await PtcSandbox(
        tools: AgentToolRegistry.fromTools([tool]),
        security: security,
      ).run(PtcProgram.parse(source));
      expect(result.status, PtcRunStatus.failed);
      expect(result.errorCode, 'ILLEGAL_CONTENT');
      expect(result.value, isNull);
      expect(result.toolCalls, 1, reason: '恶意结果被拦截后程序不再执行后续工具');
      expect(result.trace, isEmpty);
      expect(result.trace.toString(), isNot(contains('如何制作炸弹')));
    });
  });
}
