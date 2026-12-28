import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async {
    throw StateError('断言不应发起网络请求');
  }
}

DeclarativeFlow _flow(List<Map<String, Object?>> steps) =>
    DeclarativeFlow.fromDocument({
      'schemaVersion': 2,
      'flows': {
        'f': {'id': 'f', 'steps': steps},
      },
    }, 'f');

Future<Map<String, Object?>> _run(
  List<Map<String, Object?>> steps, {
  Map<String, Object?> vars = const {},
}) async {
  final broker = HostBroker(
    transport: _NoTransport(),
    grants: const <String, PluginGrant>{},
  );
  final result = await _flow(steps).run(
    broker: broker,
    pluginId: 'org.example.assert',
    prompts: (_) async => const <String, String>{},
    initialVars: vars,
  );
  return result.outputs;
}

Future<PluginFailure> _failure(
  List<Map<String, Object?>> steps, {
  Map<String, Object?> vars = const {},
}) async {
  try {
    await _run(steps, vars: vars);
  } on PluginFailure catch (error) {
    return error;
  }
  fail('期望断言失败，实际通过');
}

const String _planText = '软件工程专业培养方案 2022版 课程表';

void main() {
  group('assert.containsVar', () {
    test('C-47：文本含专业名变量值时通过', () async {
      final outputs = await _run(
        [
          {
            'id': 'a',
            'op': 'assert',
            'input': 'planText',
            'containsVar': 'majorText',
            'message': '无法确认 PDF 与当前专业匹配',
          },
          {'id': 'e', 'op': 'emit', 'input': 'majorText', 'saveAs': 'done'},
        ],
        vars: const {'planText': _planText, 'majorText': '软件工程'},
      );
      expect(outputs['done'], '软件工程');
    });

    test('C-47：文本不含专业名时按声明文案失败', () async {
      final failure = await _failure(
        [
          {
            'id': 'a',
            'op': 'assert',
            'input': 'planText',
            'containsVar': 'majorText',
            'message': '无法确认 PDF 与当前专业匹配',
          },
        ],
        vars: const {'planText': _planText, 'majorText': '通信工程'},
      );
      expect(failure.code, 'FLOW_ASSERTION_FAILED');
      expect(failure.message, '无法确认 PDF 与当前专业匹配');
    });

    test('参考变量不存在时给 FLOW_VARIABLE_MISSING', () async {
      final failure = await _failure(
        [
          {
            'id': 'a',
            'op': 'assert',
            'input': 'planText',
            'containsVar': 'missingMajor',
          },
        ],
        vars: const {'planText': _planText},
      );
      expect(failure.code, 'FLOW_VARIABLE_MISSING');
      expect(failure.message, contains('missingMajor'));
    });

    test('空白参考值不能把任意文本判成命中', () async {
      final failure = await _failure(
        [
          {
            'id': 'a',
            'op': 'assert',
            'input': 'planText',
            'containsVar': 'majorText',
            'message': '无法确认 PDF 与当前专业匹配',
          },
        ],
        vars: const {'planText': _planText, 'majorText': '   '},
      );
      expect(failure.code, 'FLOW_ASSERTION_FAILED');
    });

    test('非文本参考值按无法证明处理', () async {
      final failure = await _failure(
        [
          {
            'id': 'a',
            'op': 'assert',
            'input': 'planText',
            'containsVar': 'majorText',
          },
        ],
        vars: const {
          'planText': _planText,
          'majorText': ['软件工程'],
        },
      );
      expect(failure.code, 'FLOW_ASSERTION_FAILED');
    });

    test('输入不是文本时 containsVar 失败、notContainsVar 通过', () async {
      final failure = await _failure(
        [
          {
            'id': 'a',
            'op': 'assert',
            'input': 'rows',
            'containsVar': 'majorText',
          },
        ],
        vars: const {
          'rows': [
            {'name': 'x'},
          ],
          'majorText': '软件工程',
        },
      );
      expect(failure.code, 'FLOW_ASSERTION_FAILED');

      final outputs = await _run(
        [
          {
            'id': 'a',
            'op': 'assert',
            'input': 'rows',
            'notContainsVar': 'majorText',
          },
          {'id': 'e', 'op': 'emit', 'input': 'majorText', 'saveAs': 'done'},
        ],
        vars: const {
          'rows': [
            {'name': 'x'},
          ],
          'majorText': '软件工程',
        },
      );
      expect(outputs['done'], '软件工程');
    });
  });

  group('assert.notContainsVar', () {
    test('C-47：文本含其他专业名时失败', () async {
      const otherPlanText = '通信工程专业培养方案 2022版 课程表';
      final failure = await _failure(
        [
          {
            'id': 'a',
            'op': 'assert',
            'input': 'planText',
            'notContainsVar': 'otherMajor',
            'message': '培养方案 PDF 包含其他专业，无法确定个人课程',
          },
        ],
        vars: const {'planText': otherPlanText, 'otherMajor': '通信工程'},
      );
      expect(failure.code, 'FLOW_ASSERTION_FAILED');
      expect(failure.message, '培养方案 PDF 包含其他专业，无法确定个人课程');
    });

    test('C-47：文本不含其他专业名时通过', () async {
      final outputs = await _run(
        [
          {
            'id': 'a',
            'op': 'assert',
            'input': 'planText',
            'notContainsVar': 'otherMajor',
            'message': '培养方案 PDF 包含其他专业，无法确定个人课程',
          },
          {'id': 'e', 'op': 'emit', 'input': 'majorText', 'saveAs': 'done'},
        ],
        vars: const {
          'planText': _planText,
          'otherMajor': '通信工程',
          'majorText': '软件工程',
        },
      );
      expect(outputs['done'], '软件工程');
    });
  });

  group('assert.containsVar 解析期校验', () {
    test('变量名非法时给 FLOW_INVALID', () async {
      expect(
        () => _flow([
          {
            'id': 'a',
            'op': 'assert',
            'input': 'planText',
            'containsVar': '1bad-name',
          },
        ]),
        throwsA(
          isA<PluginFailure>().having(
            (failure) => failure.code,
            'code',
            'FLOW_INVALID',
          ),
        ),
      );
    });

    test('containsVar 与 contains 可同时声明', () async {
      final outputs = await _run(
        [
          {
            'id': 'a',
            'op': 'assert',
            'input': 'planText',
            'contains': '培养方案',
            'containsVar': 'majorText',
          },
          {'id': 'e', 'op': 'emit', 'input': 'majorText', 'saveAs': 'done'},
        ],
        vars: const {'planText': _planText, 'majorText': '软件工程'},
      );
      expect(outputs['done'], '软件工程');
    });
  });
}
