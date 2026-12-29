import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/external_plugin.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/host_version.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/random_string.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('unused');
}

Map<String, Object?> _document(
  List<Map<String, Object?>> steps, {
  int schemaVersion = 2,
}) => {
  'schemaVersion': schemaVersion,
  'flows': {
    'main': {'id': 'main', 'steps': steps},
  },
};

DeclarativeFlow _flow(
  List<Map<String, Object?>> steps, {
  int schemaVersion = 2,
}) => DeclarativeFlow.fromDocument(
  _document(steps, schemaVersion: schemaVersion),
  'main',
);

HostBroker _broker() => HostBroker(transport: _NoTransport(), grants: const {});

Future<({Map<String, Object?> outputs, HostBroker broker})> _run(
  List<Map<String, Object?>> steps,
) async {
  final broker = _broker();
  final result = await _flow(steps).run(
    broker: broker,
    pluginId: 'org.example.randomstring',
    prompts: (_) async => const {},
  );
  return (outputs: result.outputs, broker: broker);
}

Matcher _flowFailure(String code) =>
    isA<PluginFailure>().having((failure) => failure.code, 'code', code);

const _alnum = r'^[0-9A-Za-z]+$';

String _nextPatch(String version) {
  final parts = version.split('.');
  return [
    parts[0],
    parts[1],
    '${(int.tryParse(parts.last) ?? 0) + 1}',
  ].join('.');
}

void main() {
  group('纯函数生成', () {
    test('字符集固定为 62 位 ASCII 字母数字且无重复', () {
      expect(kRandomStringCharset.length, 62);
      expect(kRandomStringCharset.split('').toSet().length, 62);
      expect(RegExp(_alnum).hasMatch(kRandomStringCharset), isTrue);
      expect(kRandomStringCharset.contains(RegExp(r'[^0-9A-Za-z]')), isFalse);
    });

    test('按声明长度生成，1..256 内每个边界都可用', () {
      for (final length in const [1, 2, 63, 64, 255, 256]) {
        final value = generateRandomString(length: length);
        expect(value.length, length);
        expect(RegExp(_alnum).hasMatch(value), isTrue);
      }
    });

    test('默认长度对齐 CAS 64 位字母数字前缀', () {
      expect(kRandomStringDefaultLength, 64);
      expect(
        generateRandomString(length: kRandomStringDefaultLength).length,
        64,
      );
    });

    test('连续生成不复用同一结果', () {
      final values = {
        for (var i = 0; i < 16; i++) generateRandomString(length: 64),
      };
      expect(values.length, 16);
    });

    test('长度越界抛 ArgumentError', () {
      expect(() => generateRandomString(length: 0), throwsArgumentError);
      expect(() => generateRandomString(length: -1), throwsArgumentError);
      expect(() => generateRandomString(length: 257), throwsArgumentError);
    });

    test('注入随机源时可复现，且字符集不随注入改变', () {
      final first = generateRandomString(length: 32, random: Random(7));
      final second = generateRandomString(length: 32, random: Random(7));
      expect(first, second);
      expect(RegExp(_alnum).hasMatch(first), isTrue);
    });
  });

  group('解析', () {
    test('接受显式长度与缺省长度，结果写入显式 saveAs', () {
      final explicit = _flow(const [
        {
          'id': 'salt',
          'op': 'random_string',
          'length': 64,
          'saveAs': 'casSalt',
        },
      ]);
      expect(explicit.version, 2);

      final implicit = _flow(const [
        {'id': 'salt', 'op': 'random_string', 'saveAs': 'casSalt'},
      ]);
      expect(implicit.version, 2);
    });

    test('长度非整数或越界在解析期以 FLOW_INVALID 拒绝', () {
      for (final length in const <Object>[0, 257, -1, '64', 64.0, true]) {
        expect(
          () => _flow([
            {
              'id': 'salt',
              'op': 'random_string',
              'length': length,
              'saveAs': 'casSalt',
            },
          ]),
          throwsA(_flowFailure('FLOW_INVALID')),
          reason: 'length=$length 应被拒绝',
        );
      }
    });

    test('缺少或非法 saveAs 在解析期以 FLOW_INVALID 拒绝', () {
      expect(
        () => _flow(const [
          {'id': 'salt', 'op': 'random_string', 'length': 64},
        ]),
        throwsA(_flowFailure('FLOW_INVALID')),
      );
      for (final saveAs in const <Object>['Cas Salt', '1salt', '', 7]) {
        expect(
          () => _flow([
            {
              'id': 'salt',
              'op': 'random_string',
              'length': 64,
              'saveAs': saveAs,
            },
          ]),
          throwsA(_flowFailure('FLOW_INVALID')),
        );
      }
    });

    test('拒绝插件自带字符集或其它未知字段', () {
      for (final extra in const <String>[
        'charset',
        'alphabet',
        'characters',
        'regex',
        'lowercase',
      ]) {
        expect(
          () => _flow([
            {
              'id': 'salt',
              'op': 'random_string',
              'length': 64,
              'saveAs': 'casSalt',
              extra: 'abc',
            },
          ]),
          throwsA(_flowFailure('FLOW_INVALID')),
          reason: '未知字段 $extra 应被拒绝',
        );
      }
    });

    test('flow v1 不声明该操作码', () {
      expect(
        () => _flow(const [
          {'id': 'salt', 'op': 'random_string', 'length': 64, 'saveAs': 'salt'},
        ], schemaVersion: 1),
        throwsA(_flowFailure('FLOW_UNKNOWN_OP')),
      );
    });

    test('操作码已登记到 v2 能力集合', () {
      expect(kFlowOperationsV2.contains('random_string'), isTrue);
      expect(kFlowOperationsV1.contains('random_string'), isFalse);
    });
  });

  group('执行', () {
    test('生成值写入 saveAs 并可按需 emit', () async {
      final result = await _run(const [
        {
          'id': 'salt',
          'op': 'random_string',
          'length': 64,
          'saveAs': 'casSalt',
        },
        {'id': 'out', 'op': 'emit', 'input': 'casSalt', 'saveAs': 'salt'},
      ]);
      final salt = result.outputs['salt'];
      expect(salt, isA<String>());
      expect((salt as String).length, 64);
      expect(RegExp(_alnum).hasMatch(salt), isTrue);
    });

    test('缺省长度执行结果为 64 位，两次运行结果不同', () async {
      const steps = [
        {'id': 'salt', 'op': 'random_string', 'saveAs': 'casSalt'},
        {'id': 'out', 'op': 'emit', 'input': 'casSalt', 'saveAs': 'salt'},
      ];
      final first = (await _run(steps)).outputs['salt'] as String;
      final second = (await _run(steps)).outputs['salt'] as String;
      expect(first.length, 64);
      expect(second.length, 64);
      expect(first, isNot(second));
    });

    test('可与既有动作串联，且不覆盖其它变量', () async {
      final broker = _broker();
      final result =
          await _flow(const [
            {'id': 'seed', 'op': 'set', 'value': 'keep', 'saveAs': 'marker'},
            {
              'id': 'salt',
              'op': 'random_string',
              'length': 8,
              'saveAs': 'nonce',
            },
            {'id': 'out', 'op': 'emit', 'input': 'marker', 'saveAs': 'marker'},
          ]).run(
            broker: broker,
            pluginId: 'org.example.randomstring',
            prompts: (_) async => const {},
            initialVars: const {'marker': 'fromInit'},
          );
      expect(result.outputs['marker'], 'keep');
      expect(
        broker.trace.map((entry) => entry['type']),
        contains('random_string'),
      );
    });

    test('每次运行独立，不写入初始变量以外的全局状态', () async {
      final first = await _run(const [
        {'id': 'salt', 'op': 'random_string', 'length': 16, 'saveAs': 'nonce'},
        {'id': 'out', 'op': 'emit', 'input': 'nonce', 'saveAs': 'value'},
      ]);
      final second = await _run(const [
        {'id': 'salt', 'op': 'random_string', 'length': 16, 'saveAs': 'nonce'},
        {'id': 'out', 'op': 'emit', 'input': 'nonce', 'saveAs': 'value'},
      ]);
      expect(first.outputs['value'], isNot(second.outputs['value']));
    });
  });

  group('零日志与敏感值边界', () {
    test('trace 只记录步骤名与长度，不含生成值', () async {
      final result = await _run(const [
        {
          'id': 'salt',
          'op': 'random_string',
          'length': 64,
          'saveAs': 'casSalt',
        },
        {'id': 'out', 'op': 'emit', 'input': 'casSalt', 'saveAs': 'salt'},
      ]);
      final secret = result.outputs['salt'] as String;
      final trace = result.broker.trace;
      expect(trace, hasLength(2));
      final entry = trace.firstWhere((item) => item['type'] == 'random_string');
      expect(entry['step'], 'salt');
      expect(entry['name'], 'casSalt');
      expect(entry['length'], 64);
      expect(entry.values.contains(secret), isFalse);
      expect(jsonEncode(trace), isNot(contains(secret)));
    });

    test('执行过程不产生任何 print 输出', () async {
      final printed = <String>[];
      final outputs = await runZoned(
        () async => (await _run(const [
          {
            'id': 'salt',
            'op': 'random_string',
            'length': 64,
            'saveAs': 'casSalt',
          },
          {'id': 'out', 'op': 'emit', 'input': 'casSalt', 'saveAs': 'salt'},
        ])).outputs,
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => printed.add(line),
        ),
      );
      expect(printed, isEmpty);
      expect((outputs['salt'] as String).length, 64);
    });
  });

  group('宿主协议门禁', () {
    Map<String, Object?> manifest(String hostRange) => {
      'schemaVersion': 1,
      'id': 'org.example.randomstring',
      'name': '随机前缀',
      'version': '0.1.0',
      'hostRange': hostRange,
      'license': 'MIT',
      'permissions': <Object?>[],
      'dependencies': <Object?>[],
      'entry': {'flows': 'flows.json', 'views': 'views.json'},
      'contributes': [
        {'slot': 'ui.page', 'flow': 'main', 'view': 'home'},
      ],
    };

    const views = {
      'schemaVersion': 1,
      'pages': {
        'home': {
          'title': '页面',
          'root': {'type': 'text', 'value': 'ok'},
        },
      },
    };

    ExternalPlugin plugin(String hostRange, {String? hostVersion}) =>
        ExternalPlugin.fromJson(
          manifestSource: jsonEncode(manifest(hostRange)),
          flowsSource: jsonEncode(
            _document(const [
              {
                'id': 'salt',
                'op': 'random_string',
                'length': 64,
                'saveAs': 'casSalt',
              },
            ]),
          ),
          viewsSource: jsonEncode(views),
          hostVersion: hostVersion ?? kHostProtocolVersion,
        );

    test('宿主协议版本为当前常量', () {
      expect(kHostProtocolVersion, matches(RegExp(r'^\d+\.\d+\.\d+$')));
    });

    test('声明 1.23.0 下限的插件在当前宿主可用，在 1.22.0 宿主被拒绝', () {
      expect(plugin('>=1.23.0 <2.0.0').hostVersion, kHostProtocolVersion);
      expect(
        () => plugin('>=1.23.0 <2.0.0', hostVersion: '1.22.0'),
        throwsA(_flowFailure('MANIFEST_HOST_INCOMPATIBLE')),
      );
    });

    test('声明更高下限的插件在当前宿主被拒绝', () {
      expect(
        () => plugin('>=${_nextPatch(kHostProtocolVersion)} <2.0.0'),
        throwsA(_flowFailure('MANIFEST_HOST_INCOMPATIBLE')),
      );
    });
  });
}
