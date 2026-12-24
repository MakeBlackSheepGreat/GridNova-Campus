import 'dart:convert';
import 'dart:io';

import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';

class _ScrapeTransport implements NetworkTransport {
  final List<TransportRequest> requests = [];

  @override
  Future<TransportResponse> send(TransportRequest request) async {
    requests.add(request);
    final url = request.url.toString();
    if (request.method == 'GET' &&
        url.contains('cas.swust.edu.cn/authserver/login')) {
      return TransportResponse(
        status: 200,
        body: '<input name="execution" value="e1s1">',
        finalUri: request.url,
        headers: const {'content-type': 'text/html'},
      );
    }
    if (request.method == 'POST' && request.url.host == 'cas.swust.edu.cn') {
      return TransportResponse(
        status: 200,
        body: '教务首页',
        finalUri: Uri.parse(
          'https://jwxt.swust.edu.cn/xtgl/index_initMenu.html',
        ),
        headers: const {'content-type': 'text/html'},
      );
    }
    if (request.method == 'POST' && url.contains('xskbcx_cxXsKb.html')) {
      return TransportResponse(
        status: 200,
        body: jsonEncode({
          'kbList': [
            {
              'kch': 'C1',
              'kcmc': '合成课程',
              'xm': '合成教师',
              'xf': '2.0',
              'kcxzmc': '必修',
              'xqj': '1',
              'jc': '1-2',
              'zcd': '1-16周',
              'cdmc': '合成教室',
            },
          ],
        }),
        headers: const {'content-type': 'application/json'},
      );
    }
    throw StateError('unexpected request: ${request.method} $url');
  }
}

Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln('usage: dart run tool/verify_v2_scrape.dart <plugin-dir>');
    exitCode = 64;
    return;
  }
  final dir = args.single;
  final plugin = ExternalPlugin.fromJson(
    manifestSource: File('$dir/manifest.json').readAsStringSync(),
    flowsSource: File('$dir/flows.json').readAsStringSync(),
    viewsSource: File('$dir/views.json').readAsStringSync(),
  );
  final transport = _ScrapeTransport();
  final output = await plugin.runFlow(
    'loginAndTimetable',
    broker: HostBroker(
      transport: transport,
      grants: {
        plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
      },
    ),
    prompts: (_) async => {
      'username': 'synthetic-user',
      'password': 'synthetic-password',
      'termYear': '2026',
      'termXqm': '3',
      'semesterId': '2026-2027-1',
      'semesterName': '合成学期',
      'semesterStart': '2026-09-07',
    },
  );
  if (transport.requests.length != 3 ||
      transport.requests[1].formBody?['execution'] != 'e1s1' ||
      !transport.requests.every(
        (request) =>
            request.headers['User-Agent']?.contains('Windows NT') == true,
      ) ||
      (output['courses'] as List?)?.length != 1 ||
      (output['sessions'] as List?)?.length != 1) {
    throw StateError('synthetic scraper contract failed');
  }
  stdout.writeln(
    'OK synthetic login + timetable scrape '
    '(requests=${transport.requests.length}, courses=1, sessions=1)',
  );
}
