import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/plugins/browser/browser_cdp_session.dart';
import 'package:gridnova_campus/plugins/browser/browser_tools.dart';
import 'package:gridnova_campus/plugins/browser/cdp_client.dart';

void main() {
  late HttpServer server;
  late CdpClient client;
  final expressions = <String>[];
  var malformed = false;
  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      socket.listen((dynamic raw) {
        final msg = jsonDecode(raw as String) as Map<String, dynamic>;
        final expression = (msg['params'] as Map)['expression'] as String;
        expressions.add(expression);
        Object? value;
        if (expression.contains('document.body')) {
          value = {
            'title': '合成教务',
            'url': 'https://jw.demo.invalid/',
            'text': '合成课表摘要',
            'headings': ['课程'],
            'links': [],
          };
        } else if (expression.contains(
          'const table = document.querySelector',
        )) {
          value = {
            'found': true,
            'headers': ['课程', '地点'],
            'rows': [
              ['高等数学', 'A101'],
            ],
          };
        } else {
          value = {
            'found': !expression.contains('#missing'),
            'text': expression.contains('#missing') ? '' : '高等数学',
          };
        }
        socket.add(
          jsonEncode({
            'id': msg['id'],
            'result': malformed
                ? {
                    'result': {'type': 'string', 'value': 'secret-raw'},
                  }
                : {
                    'result': {'type': 'object', 'value': value},
                  },
          }),
        );
      });
    });
    client = await CdpClient.connect(
      Uri.parse('ws://127.0.0.1:${server.port}/devtools/page/test'),
    );
  });
  tearDown(() async {
    await client.close();
    await server.close(force: true);
  });

  test('固定只读脚本经真实 CdpClient + 工具注册表返回页面快照、文本与表格', () async {
    final tools = BrowserReadOnlyTools.registry(CdpBrowserReadSession(client));
    final snap = await tools['browser.snapshot']!.call({}) as Map;
    expect(snap['title'], '合成教务');
    expect(snap['text'], '合成课表摘要');
    final text =
        await tools['browser.queryText']!.call({'selector': '#course-name'})
            as Map;
    expect(text, {'found': true, 'text': '高等数学'});
    final missing =
        await tools['browser.queryText']!.call({'selector': '#missing'}) as Map;
    expect(missing['found'], isFalse);
    final table =
        await tools['browser.readTable']!.call({'selector': '#timetable'})
            as Map;
    expect(table['headers'], ['课程', '地点']);
    expect(table['rows'], [
      ['高等数学', 'A101'],
    ]);
    expect(expressions, hasLength(4));
    expect(
      expressions.every((e) => e.startsWith('(() => {')),
      isTrue,
      reason: '仅发送宿主固定只读表达式',
    );
    expect(expressions[1], contains('"#course-name"'));
  });

  test('非对象 CDP 结果映射固定错误不泄露原始值；非法 selector 在发请求前失败', () async {
    final session = CdpBrowserReadSession(client);
    malformed = true;
    await expectLater(
      session.snapshot(),
      throwsA(
        isA<AgentException>()
            .having((e) => e.code, 'code', 'BROWSER_TOOL_FAILED')
            .having((e) => e.message, 'message', isNot(contains('secret'))),
      ),
    );
    final before = expressions.length;
    await expectLater(
      session.queryText('bad\nselector'),
      throwsA(
        isA<AgentException>().having(
          (e) => e.code,
          'code',
          'BROWSER_TOOL_ARGUMENTS_INVALID',
        ),
      ),
    );
    expect(expressions.length, before);
  });
}
