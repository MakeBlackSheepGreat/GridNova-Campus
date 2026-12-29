import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/credit_metrics.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';

/// 学分修读进度卡：分段条四段比例与图例/大字必须同源（同一遍聚合）。
///
/// 历史缺陷：分段条在插件流程里用 14 步重算分类（natureGroup 等值白名单 +
/// `default: elePending` 兜底）、权重（恒用 planCredit）与完成判定（只认布尔），
/// 与图例的 `credit_summary` 三处口径不同，于是出现「块宽与图例一致、块内切分
/// 错位」。修复后四段比例是 `computeCreditSummary` 同一遍聚合的副产品，三条
/// 不变量成为恒等式；本文件把这三条不变量与两个反例（M1 权重、M2 分类）锁死。

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) =>
      throw StateError('学分分段条测试不应发起网络请求');
}

/// 一行培养方案课。`natureGroup` 与 `creditText` 等字段由快照层派生，这里显式
/// 写出，是为了让夹具与插件 `planCourses` 的真实输入形状一致（`credit_summary`
/// 只读 `courseType`/`credit`/`planCredit`/`completed`/`status`/`inPlan`）。
Map<String, Object?> _course(
  String name,
  double credit,
  String type,
  String status, {
  double? planCredit,
  String? natureGroup,
  bool? completed,
  bool inPlan = true,
}) => {
  'courseName': name,
  'credit': credit,
  'planCredit': planCredit ?? credit,
  'courseType': type,
  'natureGroup': natureGroup ?? (type.contains('必修') ? '必修' : type),
  'status': status,
  'completed': completed ?? (status == '4'),
  'inPlan': inPlan,
};

/// 干净行集：20 门课全部落在 {必修,限选,任选} 且 credit == planCredit。
/// 与 `test/credit_exam_metrics_test.dart` 的 `_planCourses()` 同值，因此
/// 大字 37.0/54.0、图例 30.5/43.5 与 6.5/10.5 可直接对拍。
List<Map<String, Object?>> _cleanCourses() => [
  _course('高等数学（一）', 5, '必修', '4'),
  _course('大学英语（一）', 3, '必修', '4'),
  _course('程序设计基础', 3.5, '必修', '4'),
  _course('线性代数', 2.5, '限选', '4'),
  _course('体育（一）', 1, '必修', '4'),
  _course('大学物理', 4, '必修', '4'),
  _course('军事理论', 2, '任选', '4'),
  _course('心理健康教育', 1, '任选', '4'),
  _course('数据结构', 4, '必修', '4'),
  _course('中国近现代史纲要', 3, '必修', '4'),
  _course('大学英语（二）', 3, '必修', '4'),
  _course('概率论与数理统计', 3, '必修', '4'),
  _course('体育（二）', 1, '必修', '4'),
  _course('国家安全教育', 1, '任选', '4'),
  _course('操作系统', 4, '必修', '1'),
  _course('计算机网络', 3, '必修', '1'),
  _course('软件工程', 3, '必修', '3'),
  _course('编译原理', 3, '必修', '3'),
  _course('人工智能导论', 2, '限选', '3'),
  _course('创新创业实践', 2, '任选', '3'),
];

/// M1 反例：历史导入让同一门课的 planCredit(4.0) != credit(2.0)。
Map<String, Object?> _m1Course() =>
    _course('工程训练', 2, '必修', '4', planCredit: 4);

/// M2 反例：`courseType='选修'` 使快照 `natureGroup` 原样透传成第 5 种取值，
/// 旧白名单会把它落到 `default: elePending`（已修课被算成选修未修）。
Map<String, Object?> _m2Course() => _course('公选·艺术鉴赏', 1, '选修', '4');

/// M3 反例：成绩侧 `status='4'` 但布尔 `completed` 未同步。
Map<String, Object?> _m3Course() =>
    _course('认识实习', 3, '必修', '4', completed: false);

List<double> _segments(Map<String, Object?> summary) => [
  summary['segReqEarned']! as double,
  summary['segReqPending']! as double,
  summary['segEleEarned']! as double,
  summary['segElePending']! as double,
];

/// 三条不变量：四段和 = 1；前两段和 = 必修/需修；两段已修之和 = 大字比例。
void _expectInvariants(Map<String, Object?> summary, {String? reason}) {
  final seg = _segments(summary);
  final total = summary['requiredTotal']! as double;
  final mandatory = summary['mandatoryTotal']! as double;
  final ratio = summary['ratio'] as double?;
  expect(
    seg.fold<double>(0, (a, b) => a + b),
    closeTo(1.0, 1e-12),
    reason: '不变量 A：四段和必须是 1（${reason ?? ''}）',
  );
  expect(
    seg[0] + seg[1],
    closeTo(mandatory / total, 1e-12),
    reason: '不变量 B：前两段和 = 必修合计/需修合计（${reason ?? ''}）',
  );
  expect(
    seg[0] + seg[2],
    closeTo(ratio!, 1e-12),
    reason: '不变量 C：必修已修+选修已修 = 大字比例（${reason ?? ''}）',
  );
}

String _pct(double value) => (value * 100).toStringAsFixed(2);

/// 一次 `credit_summary` 流程：只声明分段条与图例要用的输出，走真实解析器与
/// 执行器（不是在测试里重算），以此证明 `saveSeg*As` 键表已接进宿主。
const List<String> _savedVars = [
  'segReqEarned',
  'segReqPending',
  'segEleEarned',
  'segElePending',
  'legendReqEarned',
  'legendReqTotal',
  'legendEleEarned',
  'legendEleTotal',
  'requiredTotal',
  'planEarned',
  'ratioText',
];

Map<String, Object?> _flowSteps() => {
  'schemaVersion': 2,
  'flows': {
    'credit': {
      'id': 'credit',
      'steps': [
        {
          'id': 'cs',
          'op': 'credit_summary',
          'input': 'planCourses',
          'saveRequiredEarnedTextAs': 'legendReqEarned',
          'saveMandatoryTotalTextAs': 'legendReqTotal',
          'saveElectiveEarnedTextAs': 'legendEleEarned',
          'saveElectiveTotalTextAs': 'legendEleTotal',
          'saveRequiredTotalTextAs': 'requiredTotal',
          'savePlanEarnedTextAs': 'planEarned',
          'saveRatioTextAs': 'ratioText',
          'saveSegReqEarnedAs': 'segReqEarned',
          'saveSegReqPendingAs': 'segReqPending',
          'saveSegEleEarnedAs': 'segEleEarned',
          'saveSegElePendingAs': 'segElePending',
        },
        // 与插件 `cs` 步骤同样的收尾：声明的变量要经 emit 才离开流程。
        for (var index = 0; index < _savedVars.length; index++)
          {
            'id': 'e$index',
            'op': 'emit',
            'input': _savedVars[index],
            'saveAs': _savedVars[index],
          },
      ],
    },
  },
};

Map<String, Object?> _flowViews() => {
  'schemaVersion': 2,
  'pages': {
    'credit': {
      'title': '学分修读进度',
      'root': {
        'type': 'column',
        'children': [
          {
            'type': 'segmentBar',
            'height': 7,
            'items': [
              {
                'value': {'field': 'segReqEarned'},
                'tone': 'accent',
              },
              {
                'value': {'field': 'segReqPending'},
                'tone': 'accent',
                'alpha': 0.2,
              },
              {
                'value': {'field': 'segEleEarned'},
                'tone': 'success',
              },
              {
                'value': {'field': 'segElePending'},
                'tone': 'success',
                'alpha': 0.2,
              },
            ],
          },
          {
            'type': 'styledText',
            'value': '必修 {{legendReqEarned}}/{{legendReqTotal}}',
          },
          {
            'type': 'styledText',
            'value': '选修 {{legendEleEarned}}/{{legendEleTotal}}',
          },
          {
            'type': 'styledText',
            'value': '{{planEarned}}/{{requiredTotal}} · {{ratioText}}',
          },
        ],
      },
    },
  },
};

Future<Map<String, Object?>> _runFlow(
  List<Map<String, Object?>> planCourses,
) async {
  final flow = DeclarativeFlow.fromDocument(_flowSteps(), 'credit');
  final result = await flow.run(
    broker: HostBroker(transport: _NoTransport(), grants: const {}),
    pluginId: 'org.demo.credit.bar',
    prompts: (_) async => const <String, String>{},
    initialVars: {'planCourses': planCourses},
  );
  return result.outputs;
}

void main() {
  group('分段条四段与图例同源', () {
    test('干净行集：四段锁定 56.48 / 24.07 / 12.04 / 7.41 且三条不变量成立', () {
      final summary = computeCreditSummary(_cleanCourses());
      final seg = _segments(summary);
      expect(
        seg.map(_pct).toList(),
        ['56.48', '24.07', '12.04', '7.41'],
        reason: '30.5/54、13.0/54、6.5/54、4.0/54 —— 设备上应有的形状',
      );
      _expectInvariants(summary, reason: '干净行集');
      expect(summary['segReqEarned'], closeTo(30.5 / 54, 1e-12));
      expect(summary['segReqPending'], closeTo(13.0 / 54, 1e-12));
      expect(summary['segEleEarned'], closeTo(6.5 / 54, 1e-12));
      expect(summary['segElePending'], closeTo(4.0 / 54, 1e-12));
      // 图例与大字仍是同一遍聚合的老值，本改动没有动它们。
      expect(summary['requiredEarnedText'], '30.5');
      expect(summary['mandatoryTotalText'], '43.5');
      expect(summary['electiveEarnedText'], '6.5');
      expect(summary['electiveTotalText'], '10.5');
      expect(summary['planEarnedText'], '37.0');
      expect(summary['requiredTotalText'], '54.0');
      expect(summary['ratioText'], '68.5%');
    });

    test('M1 反例 credit != planCredit：权重按 credit 取值，分段条不再自带第二套权重', () {
      final summary = computeCreditSummary([..._cleanCourses(), _m1Course()]);
      final seg = _segments(summary);
      // 这门课 credit=2.0（图例口径）而不是 planCredit=4.0（旧分段条口径）。
      expect(summary['requiredTotal'], closeTo(56.0, 1e-12));
      expect(summary['mandatoryTotal'], closeTo(45.5, 1e-12));
      expect(summary['requiredEarned'], closeTo(32.5, 1e-12));
      expect(seg[0], closeTo(32.5 / 56, 1e-12));
      // 旧实现的形状：34.5 / 59（planCredit 当权重、分母 Σ planCredit）。
      expect(seg[0], isNot(closeTo(34.5 / 59, 1e-6)));
      _expectInvariants(summary, reason: 'M1');
      // 图例数字与块宽一一对应：必修段宽 = (必修已修+必修未修)/需修。
      expect(seg[0] + seg[1], closeTo(45.5 / 56, 1e-12));
    });

    test('M2 反例 courseType=选修：分类只有 contains(必修) 一条判定，已修课不会掉进未修段', () {
      final summary = computeCreditSummary([..._cleanCourses(), _m2Course()]);
      final seg = _segments(summary);
      expect(summary['electiveEarned'], closeTo(7.5, 1e-12));
      expect(summary['electiveTotal'], closeTo(11.5, 1e-12));
      expect(summary['requiredTotal'], closeTo(55.0, 1e-12));
      expect(seg[2], closeTo(7.5 / 55, 1e-12));
      expect(seg[3], closeTo(4.0 / 55, 1e-12));
      // 旧实现的形状：这门课被 default=elePending 吞掉 → 6.5/(55+1)。
      expect(seg[2], isNot(closeTo(6.5 / 56, 1e-6)));
      _expectInvariants(summary, reason: 'M2');
    });

    test('M3 反例 status=4 但 completed=false：完成判定同样只有一处定义', () {
      final summary = computeCreditSummary([
        _m3Course(),
        _course('待修课', 2, '必修', '3'),
      ]);
      final seg = _segments(summary);
      expect(summary['requiredEarned'], closeTo(3.0, 1e-12));
      expect(seg[0], closeTo(3.0 / 5.0, 1e-12));
      expect(seg[1], closeTo(2.0 / 5.0, 1e-12));
      _expectInvariants(summary, reason: 'M3');
    });

    test('没有培养方案要求时四段为 0，不出现 NaN', () {
      final summary = computeCreditSummary([
        _course('计划外课程', 3, '任选', '4', inPlan: false),
      ]);
      expect(_segments(summary), [0.0, 0.0, 0.0, 0.0]);
      expect(summary['ratio'], isNull);
      expect(summary['requiredPendingText'], '0.0');
      expect(summary['electivePendingText'], '0.0');
    });

    test('未修学分 = 图例合计 − 已修，且与文本输出一致', () {
      final summary = computeCreditSummary([
        ..._cleanCourses(),
        _m1Course(),
        _m2Course(),
      ]);
      expect(summary['requiredPending'], closeTo(13.0, 1e-12));
      expect(summary['electivePending'], closeTo(4.0, 1e-12));
      expect(summary['requiredPendingText'], '13.0');
      expect(summary['electivePendingText'], '4.0');
      expect(
        (summary['requiredPending']! as double) +
            (summary['requiredEarned']! as double),
        closeTo(summary['mandatoryTotal']! as double, 1e-12),
      );
    });

    test('22 门合成夹具（审计 §3）：三条不变量全 PASS，两处旧口径都消掉', () {
      final fixture = [..._cleanCourses(), _m1Course(), _m2Course()];
      final summary = computeCreditSummary(fixture);
      // 图例（审计 §3.2 的期望读数）。
      expect(summary['requiredTotal'], closeTo(57.0, 1e-12));
      expect(summary['mandatoryTotal'], closeTo(45.5, 1e-12));
      expect(summary['requiredEarned'], closeTo(32.5, 1e-12));
      expect(summary['electiveEarned'], closeTo(7.5, 1e-12));
      expect(summary['electiveTotal'], closeTo(11.5, 1e-12));
      expect(summary['planEarned'], closeTo(40.0, 1e-12));
      final seg = _segments(summary);
      expect(seg.map(_pct).toList(), ['57.02', '22.81', '13.16', '7.02']);
      _expectInvariants(summary, reason: '22 门合成夹具');
      // 旧实现在 B、C 上 FAIL（80.51% vs 79.82%、69.49% vs 70.18%）。
      expect(seg[0] + seg[1], isNot(closeTo(47.5 / 59, 1e-6)));
      expect(seg[0] + seg[2], isNot(closeTo(41.0 / 59, 1e-6)));
    });

    test('flow v2 把四段直接写进视图变量（saveSeg*As 已接进键表）', () async {
      final out = await _runFlow(_cleanCourses());
      expect(out['segReqEarned'], closeTo(30.5 / 54, 1e-12));
      expect(out['segReqPending'], closeTo(13.0 / 54, 1e-12));
      expect(out['segEleEarned'], closeTo(6.5 / 54, 1e-12));
      expect(out['segElePending'], closeTo(4.0 / 54, 1e-12));
      expect(out['legendReqEarned'], '30.5');
      expect(out['legendReqTotal'], '43.5');
      expect(out['legendEleEarned'], '6.5');
      expect(out['legendEleTotal'], '10.5');
      expect(out['planEarned'], '37.0');
      expect(out['requiredTotal'], '54.0');
      expect(out['ratioText'], '68.5%');
    });
  });

  group('分段条渲染：块宽与图例数字同源', () {
    testWidgets('块宽比例与四段比例一致（渲染量化在 1/10 档内），图例是大字同一遍聚合', (tester) async {
      final data = await _runFlow(_cleanCourses());
      final page = DeclarativeViews.parse(_flowViews()).page('credit')!;
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DeclarativePage(definition: page, data: data),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final widths = [
        for (var index = 0; index < 4; index++)
          tester.getSize(find.byKey(ValueKey('segmentBar-$index'))).width,
      ];
      final barWidth = widths.reduce((a, b) => a + b);
      expect(barWidth, greaterThan(0));
      final rendered = widths.map((width) => width / barWidth).toList();
      final raw = _segments(computeCreditSummary(_cleanCourses()));
      for (var index = 0; index < 4; index++) {
        expect(
          rendered[index],
          closeTo(raw[index], 0.055),
          reason:
              '第 ${index + 1} 段：块宽比例应等于四段比例（容差 0.055 = segmentBar '
              '现有 value*10 取整到 1/10 档的上限）',
        );
      }
      expect(rendered[0], greaterThan(rendered[2]));
      expect(rendered[1], greaterThan(rendered[3]));
      // 图例与大字来自同一次 credit_summary：三行文字必须自洽。
      expect(find.text('必修 30.5/43.5'), findsOneWidget);
      expect(find.text('选修 6.5/10.5'), findsOneWidget);
      expect(find.text('37.0/54.0 · 68.5%'), findsOneWidget);
      // 图例两者的块宽之和 == (30.5+13.0)/54 + (6.5+4.0)/54 == 1。
      expect(rendered[0] + rendered[1], closeTo(43.5 / 54, 0.055));
      expect(rendered[0] + rendered[2], closeTo(37.0 / 54, 0.055));
      expect(tester.takeException(), isNull);
    });

    testWidgets('22 门夹具渲染后块宽仍与图例同源（M1/M2 不再把切分错位）', (tester) async {
      final fixture = [..._cleanCourses(), _m1Course(), _m2Course()];
      final data = await _runFlow(fixture);
      final page = DeclarativeViews.parse(_flowViews()).page('credit')!;
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DeclarativePage(definition: page, data: data),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final widths = [
        for (var index = 0; index < 4; index++)
          tester.getSize(find.byKey(ValueKey('segmentBar-$index'))).width,
      ];
      final barWidth = widths.reduce((a, b) => a + b);
      final rendered = widths.map((width) => width / barWidth).toList();
      final summary = computeCreditSummary(fixture);
      final seg = _segments(summary);
      for (var index = 0; index < 4; index++) {
        expect(
          rendered[index],
          closeTo(seg[index], 0.055),
          reason: '第 ${index + 1} 段',
        );
      }
      expect(find.text('必修 32.5/45.5'), findsOneWidget);
      expect(find.text('选修 7.5/11.5'), findsOneWidget);
      expect(find.text('40.0/57.0 · 70.2%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
