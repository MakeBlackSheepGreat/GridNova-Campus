import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/credit_metrics.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unused');
}

Map<String, Object?> _course(
  String name,
  double credit,
  String category,
  String status,
) => {
  'courseName': name,
  'credit': credit,
  'planCredit': credit,
  'courseType': '任选',
  'category': category,
  'status': status,
  'completed': status == '4',
  'inPlan': true,
};

List<Map<String, Object?>> _courses() => [
  _course('军事理论', 2, '通识选修', '4'),
  _course('心理健康教育', 1, '通识选修', '4'),
  _course('中国近现代史纲要', 3, '通识', '4'),
  _course('国家安全教育', 1, '通识选修', '4'),
  _course('形势与政策', 2, '通识选修', '3'),
  _course('数据结构', 4, '专业课', '4'),
];

const _requirements = [
  {
    'name': '国家安全教育',
    'credit': 1,
    'matchers': ['国家安全'],
  },
  {
    'name': '美育通识课',
    'credit': 2,
    'matchers': ['美育', '艺术', '音乐', '美术', '鉴赏', '书画', '舞蹈', '戏剧'],
  },
  {
    'name': '其他任选通识课',
    'credit': 2,
    'matchers': ['通识'],
  },
];

void main() {
  test('computeRequirementMatches 复现 v5.1.1 通识选修 3 / 5 与命中课程', () {
    final result = computeRequirementMatches(
      _courses(),
      _requirements.cast<Map<String, Object?>>(),
    );
    expect(result['earnedTotalText'], '3');
    expect(result['requiredTotalText'], '5');
    expect(result['remainingText'], '2');
    final items = (result['items']! as List).cast<Map>();
    expect(items, hasLength(3));
    expect(items[0]['name'], '国家安全教育');
    expect(items[0]['earnedText'], '1');
    expect(items[0]['creditText'], '1');
    expect(items[0]['satisfied'], isTrue);
    expect(items[1]['name'], '美育通识课');
    expect(items[1]['earnedText'], '0');
    expect(items[1]['satisfied'], isFalse);
    expect(items[2]['name'], '其他任选通识课');
    expect(items[2]['earnedText'], '7');
    expect(items[2]['matchedText'], '军事理论、心理健康教育、中国近现代史纲要、国家安全教育');
    expect(items[2]['matchedCount'], 4);
  });

  test('flow v2 match_requirements 通过 runFlow 输出列表与合计', () async {
    final manifest = {
      'schemaVersion': 2,
      'id': 'org.demo.req',
      'name': '通识要求演示',
      'description': 'requirements',
      'functionType': 'page',
      'category': 'tools',
      'version': '0.1.0',
      'hostRange': '>=1.0.0 <2.0.0',
      'license': 'MIT',
      'permissions': <Object?>[],
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {'slot': 'ui.page', 'flow': 'preview', 'view': 'home'},
      ],
    };
    final flows = {
      'schemaVersion': 2,
      'flows': {
        'preview': {
          'id': 'preview',
          'steps': [
            {'id': 's', 'op': 'set', 'value': 'ok', 'saveAs': 'status'},
          ],
        },
        'run': {
          'id': 'run',
          'steps': [
            {
              'id': 'gr',
              'op': 'match_requirements',
              'input': 'planCourses',
              'requirements': _requirements,
              'saveItemsAs': 'generalReqs',
              'saveEarnedTotalTextAs': 'generalEarned',
              'saveRequiredTotalTextAs': 'generalRequired',
              'saveRemainingTextAs': 'generalRemaining',
            },
            {
              'id': 'e1',
              'op': 'emit',
              'input': 'generalReqs',
              'saveAs': 'generalReqs',
            },
            {
              'id': 'e2',
              'op': 'emit',
              'input': 'generalEarned',
              'saveAs': 'generalEarned',
            },
            {
              'id': 'e3',
              'op': 'emit',
              'input': 'generalRequired',
              'saveAs': 'generalRequired',
            },
            {
              'id': 'e4',
              'op': 'emit',
              'input': 'generalRemaining',
              'saveAs': 'generalRemaining',
            },
          ],
        },
      },
    };
    final views = {
      'schemaVersion': 2,
      'pages': {
        'home': {
          'title': '要求',
          'actions': {'run': 'run'},
          'root': {'type': 'styledText', 'value': 'ok'},
        },
      },
    };
    final plugin = ExternalPlugin.fromJson(
      manifestSource: jsonEncode(manifest),
      flowsSource: jsonEncode(flows),
      viewsSource: jsonEncode(views),
    );
    final out = await plugin.runFlow(
      'run',
      broker: HostBroker(
        transport: _NoTransport(),
        grants: {
          plugin.manifest.id: PluginGrant.fromManifestApproved(plugin.manifest),
        },
      ),
      prompts: (_) async => {},
      initialVars: {'planCourses': _courses()},
    );
    expect((out['generalReqs']! as List), hasLength(3));
    expect(out['generalEarned'], '3');
    expect(out['generalRequired'], '5');
    expect(out['generalRemaining'], '2');
  });
}
