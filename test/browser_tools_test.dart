import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/plugins/browser/browser_tools.dart';

class _Session implements BrowserReadSession {
  final List<String> calls = [];
  bool fail = false;
  bool huge = false;
  @override
  Future<Map<String, Object?>> snapshot() async {
    calls.add('snapshot');
    if (fail) throw StateError('secret raw page error');
    return {
      'title': '合成页面',
      'url': 'https://jw.demo.invalid',
      'text': huge ? 'x' * (BrowserReadOnlyTools.maxResultBytes + 1) : '摘要',
      'headings': <String>['课程'],
      'links': <Object?>[],
    };
  }

  @override
  Future<Map<String, Object?>> queryText(String selector) async {
    calls.add('text:$selector');
    return {'found': true, 'text': '高等数学'};
  }

  @override
  Future<Map<String, Object?>> readTable(String selector) async {
    calls.add('table:$selector');
    return {
      'found': true,
      'headers': ['课程', '地点'],
      'rows': [
        ['高等数学', 'A101'],
      ],
    };
  }
}

void main() {
  test('只读工具注册表公开快照、文本与表格三项，宿主会话返回结构化读数', () async {
    final session = _Session();
    final tools = BrowserReadOnlyTools.registry(session);
    expect(tools.length, 3);
    expect(tools.definitions.map((d) => d.name), [
      'browser.snapshot',
      'browser.queryText',
      'browser.readTable',
    ]);
    expect(
      await tools['browser.snapshot']!.call({}),
      containsPair('title', '合成页面'),
    );
    expect(
      await tools['browser.queryText']!.call({'selector': '  #course-name  '}),
      containsPair('text', '高等数学'),
    );
    expect(
      await tools['browser.readTable']!.call({'selector': '#timetable'}),
      containsPair('headers', ['课程', '地点']),
    );
    expect(session.calls, [
      'snapshot',
      'text:#course-name',
      'table:#timetable',
    ]);
  });

  test('严格校验参数与结果上限，原始会话异常不向模型泄露', () async {
    final session = _Session();
    final tools = BrowserReadOnlyTools.registry(session);
    for (final args in [
      <String, Object?>{'selector': ''},
      {'selector': 'a\nb'},
      {'selector': 'x' * 257},
      {'selector': 1},
      {'selector': '#a', 'extra': true},
    ]) {
      await expectLater(
        tools['browser.queryText']!.call(args),
        throwsA(
          isA<AgentException>().having(
            (e) => e.code,
            'code',
            'BROWSER_TOOL_ARGUMENTS_INVALID',
          ),
        ),
      );
    }
    await expectLater(
      tools['browser.snapshot']!.call({'unexpected': true}),
      throwsA(
        isA<AgentException>().having(
          (e) => e.code,
          'code',
          'BROWSER_TOOL_ARGUMENTS_INVALID',
        ),
      ),
    );
    session.fail = true;
    await expectLater(
      tools['browser.snapshot']!.call({}),
      throwsA(
        isA<AgentException>()
            .having((e) => e.code, 'code', 'BROWSER_TOOL_FAILED')
            .having((e) => e.message, 'message', isNot(contains('secret'))),
      ),
    );
    session.fail = false;
    session.huge = true;
    await expectLater(
      tools['browser.snapshot']!.call({}),
      throwsA(
        isA<AgentException>().having(
          (e) => e.code,
          'code',
          'BROWSER_TOOL_RESULT_TOO_LARGE',
        ),
      ),
    );
  });
}
