import 'dart:convert';
import 'dart:io';

import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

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
    if (request.method == 'GET' &&
        url.contains('jwxt.swust.edu.cn/xtgl/login_slogin.html')) {
      return const TransportResponse(
        status: 200,
        body:
            '<input id="csrftoken" value="csrf-synthetic">'
            '<input id="mmsfjm" value="0">',
        headers: {'content-type': 'text/html'},
      );
    }
    if (request.method == 'POST' &&
        url.contains('jwxt.swust.edu.cn/xtgl/login_slogin.html')) {
      return TransportResponse(
        status: 200,
        body: '教务首页',
        finalUri: Uri.parse(
          'https://jwxt.swust.edu.cn/xtgl/index_initMenu.html',
        ),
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
    if (url.contains('xspj_cxXspjqk.html')) {
      return const TransportResponse(
        status: 200,
        body: '{"wpgs":1,"bcgs":2,"tjgs":3}',
        headers: {'content-type': 'application/json'},
      );
    }
    if (url.contains('xspj_cxXspjIndex.html')) {
      return TransportResponse(
        status: 200,
        body: jsonEncode({
          'items': [
            {
              'jxb_id': 'j1',
              'kcmc': '合成课程',
              'jsxm': '合成教师',
              'jxbmc': '合成教学班',
              'tjztmc': '未评',
              'xnm': '2026',
              'xqm': '3',
            },
          ],
        }),
        headers: const {'content-type': 'application/json'},
      );
    }
    if (url.contains('zzxkyzb_cxZzxkYzbIndex.html')) {
      return const TransportResponse(
        status: 200,
        body: '<input id="iskxk" value="1">',
        headers: {'content-type': 'text/html'},
      );
    }
    if (url.contains('xsxyqk_cxXsxyqkIndex.html')) {
      String table(List<String> names) {
        final header =
            '<tr><th>修读状态</th><th>成绩学年</th><th>学期</th><th>课程号</th>'
            '<th></th><th>课程名称</th><th>学时</th><th>课程性质</th>'
            '<th>学分</th><th>课程类别</th><th>最大成绩</th><th>绩点</th>'
            '<th>成绩</th><th>补考</th><th>重修</th><th>建议修读学年</th>'
            '<th>学期</th><th>课程重要性系数</th></tr>';
        final rows = names
            .map(
              (name) =>
                  '<tr><td>未修</td><td></td><td></td><td>C1</td><td></td>'
                  '<td>$name</td><td>32</td><td>必修</td><td>2</td>'
                  '<td>通识必修</td><td></td><td></td><td></td><td></td>'
                  '<td></td><td>2026</td><td>秋</td><td>1</td></tr>',
            )
            .join();
        return '<table class="table text-center"><thead>$header</thead>'
            '<tbody>$rows</tbody></table>';
      }

      return TransportResponse(
        status: 200,
        body:
            '${table(['必修合成课程'])}${table(['限选合成课程'])}'
            '${table(['其他合成课程'])}',
        headers: const {'content-type': 'text/html'},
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

  final portalBroker = HostBroker(
    transport: transport,
    grants: {
      plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
    },
  );
  final evaluations = await plugin.runFlow(
    'loadEvaluations',
    broker: portalBroker,
    prompts: (_) async => {},
  );
  final selection = await plugin.runFlow(
    'loadSelectionStatus',
    broker: portalBroker,
    prompts: (_) async => {},
  );
  final plan = await plugin.runFlow(
    'loadAcademicPlan',
    broker: portalBroker,
    prompts: (_) async => {},
  );
  if ((evaluations['evaluationTasks'] as List?)?.length != 1 ||
      evaluations['evaluationSummaryText'] != '未评 1 · 已保存 2 · 已提交 3' ||
      selection['selectionOpen'] != '1' ||
      (plan['planRequiredCourses'] as List?)?.length != 1 ||
      (plan['planElectiveCourses'] as List?)?.length != 1 ||
      (plan['planOtherCourses'] as List?)?.length != 1) {
    throw StateError('v2 portal flow contract failed');
  }
  stdout.writeln(
    'OK synthetic v2 portal (evaluations=1, selection=open, plan=3 tables)',
  );

  final directTransport = _ScrapeTransport();
  final direct = await plugin.runFlow(
    'loginJwxtDirectAndTimetable',
    broker: HostBroker(
      transport: directTransport,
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
  if (directTransport.requests.length != 3 ||
      directTransport.requests[1].formBody?['csrftoken'] != 'csrf-synthetic' ||
      (direct['courses'] as List?)?.length != 1) {
    throw StateError('v2 direct login contract failed');
  }
  stdout.writeln('OK synthetic direct login (requests=3, courses=1)');
}
