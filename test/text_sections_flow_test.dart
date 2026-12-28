import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/text_sections.dart';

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
    pluginId: 'org.example.textsections',
    prompts: (_) async => const {},
  );
  return (outputs: result.outputs, broker: broker);
}

Matcher _flowFailure(String code) =>
    isA<PluginFailure>().having((failure) => failure.code, 'code', code);

/// 三小标题正文：覆盖空行、粘连正文、纯标点行并入上一段。
const String _bodyWithHeadings = '''
一、负责人介绍张老师，教授、博士生导师
长期从事机器人教学

二、班级简介
本班面向智能制造与机器人产业需求
依托机械、控制与工业设计等专业资源
：:

三、师资团队
现有学生 30 人，专兼职教师 14 人。
''';

const List<String> _titles = ['负责人介绍', '班级简介', '师资团队'];

void main() {
  group('纯函数：段落合并', () {
    test('空行丢弃、非标题行并入上一段、纯标点行并入上一段', () {
      final result = splitTextSections(
        _bodyWithHeadings,
        headingTitles: _titles,
        summaryAnchor: '班级简介',
      );
      expect(result.paragraphs, hasLength(3));
      expect(result.paragraphs.first.text, '一、负责人介绍张老师，教授、博士生导师长期从事机器人教学');
      expect(
        result.paragraphs[1].text,
        '二、班级简介本班面向智能制造与机器人产业需求依托机械、控制与工业设计等专业资源：:',
      );
      expect(result.paragraphs[2].text, '三、师资团队现有学生 30 人，专兼职教师 14 人。');
      expect(result.paragraphs.every((item) => item.isHeading), isTrue);
      expect(result.headingCount, 3);
    });

    test('首行无论是否标题都单独成段，后续无标题行持续并入', () {
      final result = splitTextSections('甲段第一行\n甲段第二行\n\n\n乙段第一行');
      expect(result.paragraphs, hasLength(1));
      expect(result.paragraphs.single.text, '甲段第一行甲段第二行乙段第一行');
      expect(result.paragraphs.single.isHeading, isFalse);
      expect(result.paragraphs.single.title, '');
      expect(result.paragraphs.single.body, '');
    });

    test('空白与换行混排不产生空段', () {
      final result = splitTextSections('  \n\t\n一、短题\n  \n');
      expect(result.paragraphs, hasLength(1));
      expect(result.paragraphs.single.text, '一、短题');
    });
  });

  group('纯函数：小标题判定', () {
    test('中文序号、阿拉伯数字序号与短「（」行判定为小标题', () {
      expect(splitTextSections('一、标题').paragraphs.single.isHeading, isTrue);
      expect(splitTextSections('十二、标题').paragraphs.single.isHeading, isTrue);
      expect(splitTextSections('12. 标题').paragraphs.single.isHeading, isTrue);
      expect(splitTextSections('7、标题').paragraphs.single.isHeading, isTrue);
      expect(splitTextSections('（说明）').paragraphs.single.isHeading, isTrue);
    });

    test('「（」行超过短标题阈值时按正文处理，阈值可声明', () {
      final long = '（${'长' * 25}）';
      expect(long.length, 27);
      expect(splitTextSections(long).paragraphs.single.isHeading, isFalse);
      expect(
        splitTextSections(
          long,
          shortHeadingMaxChars: 40,
        ).paragraphs.single.isHeading,
        isTrue,
      );
      final boundary = '（${'长' * 18}）';
      expect(boundary.length, kTextSectionsDefaultShortHeadingChars);
      expect(splitTextSections(boundary).paragraphs.single.isHeading, isTrue);
      expect(
        splitTextSections('（${'长' * 19}）').paragraphs.single.isHeading,
        isFalse,
      );
    });

    test('普通正文行不是小标题', () {
      expect(splitTextSections('这里是正文。').paragraphs.single.isHeading, isFalse);
      expect(splitTextSections('1.5 学分').paragraphs.single.isHeading, isTrue);
    });
  });

  group('纯函数：小标题拆分', () {
    test('词表取最长前缀匹配，标题与粘连正文切开', () {
      final result = splitTextSections(
        '一、负责人简介王五，教授',
        headingTitles: const ['简介', '负责人简介'],
      );
      final paragraph = result.paragraphs.single;
      expect(paragraph.title, '一、负责人简介');
      expect(paragraph.body, '王五，教授');
    });

    test('词表未命中时退回「序号 + 遇标点前至多 8 字」', () {
      final result = splitTextSections('一、未知标题超出八字并且含标点，后文');
      final paragraph = result.paragraphs.single;
      expect(paragraph.title, '一、未知标题超出八字');
      expect(paragraph.body, '并且含标点，后文');
    });

    test('兜底长度可声明，遇到标点提前截断', () {
      final short = splitTextSections('一、甲乙，丙');
      expect(short.paragraphs.single.title, '一、甲乙');
      expect(short.paragraphs.single.body, '丙');
      final wide = splitTextSections(
        '一、甲乙丙丁戊己庚辛壬癸，后续',
        fallbackHeadingMaxChars: 20,
      );
      expect(wide.paragraphs.single.title, '一、甲乙丙丁戊己庚辛壬癸');
      expect(wide.paragraphs.single.body, '后续');
    });

    test('标题独立成段时正文为空串', () {
      final result = splitTextSections('一、负责人介绍\n二、班级简介');
      expect(result.paragraphs.first.title, '一、负责人介绍');
      expect(result.paragraphs.first.body, '');
      expect(result.paragraphs[1].title, '二、班级简介');
      expect(result.paragraphs[1].body, '');
    });

    test('阿拉伯数字与「（」小标题整段作标题，不切分粘连正文', () {
      final decimal = splitTextSections('12. 小节标题后文').paragraphs.single;
      expect(decimal.title, '12. 小节标题后文');
      expect(decimal.body, '');
      final paren = splitTextSections('（短说明）后文').paragraphs.single;
      expect(paren.title, '（短说明）后文');
      expect(paren.body, '');
    });
  });

  group('纯函数：摘要', () {
    test('锚点命中时取锚点后内容并续接后续非中文序号段', () {
      final result = splitTextSections(
        _bodyWithHeadings,
        headingTitles: _titles,
        summaryAnchor: '班级简介',
      );
      expect(result.summaryAnchorFound, isTrue);
      expect(result.summary, '本班面向智能制造与机器人产业需求依托机械、控制与工业设计等专业资源：:');
    });

    test('锚点段之后遇到中文序号标题立即停止续接', () {
      final result = splitTextSections(
        '一、总述\n二、班级简介短句。\n三、后续\n更多正文',
        headingTitles: const ['总述', '班级简介', '后续'],
        summaryAnchor: '班级简介',
      );
      expect(result.summary, '短句。');
    });

    test('阿拉伯数字序号段仍续接，累计到阈值后停止', () {
      final result = splitTextSections(
        '班级简介：短句。\n1. 补充一\n2. 补充二',
        summaryAnchor: '班级简介',
        summaryMinChars: 8,
      );
      expect(result.summary, '短句。1. 补充一');
    });

    test('锚点未命中时退回首个非中文序号段', () {
      final result = splitTextSections(
        '甲段内容。\n一、标题\n正文',
        summaryAnchor: '不存在的锚点',
      );
      expect(result.summaryAnchorFound, isFalse);
      expect(result.summary, '甲段内容。');
    });

    test('锚点为空串时不启用锚点，摘要走兜底', () {
      final result = splitTextSections('甲段内容。\n一、标题\n正文');
      expect(result.summaryAnchorFound, isFalse);
      expect(result.summary, '甲段内容。');
    });

    test('超过上限截断并追加省略号，阈值可声明', () {
      final long = splitTextSections('甲' * 70);
      expect(long.summary.length, 63);
      expect(long.summary.endsWith('…'), isTrue);
      expect(long.summary.substring(0, 62), '甲' * 62);
      final tighter = splitTextSections(
        '甲' * 70,
        summaryMinChars: 5,
        summaryMaxChars: 10,
      );
      expect(tighter.summary, '${'甲' * 10}…');
    });

    test('全标题正文没有可摘要段时返回空串', () {
      final result = splitTextSections('一、标题\n正文');
      expect(result.summary, '');
      expect(result.toJson()['summary'], '');
    });
  });

  group('纯函数：范围与参数校验', () {
    test('输入超过 20000 字符抛 ArgumentError', () {
      expect(
        () => splitTextSections('甲' * (kTextSectionsMaxInputChars + 1)),
        throwsArgumentError,
      );
      expect(
        splitTextSections('甲' * kTextSectionsMaxInputChars).paragraphs,
        hasLength(1),
      );
    });

    test('阈值越界、词表超限与上限小于累计阈值均被拒绝', () {
      expect(
        () => splitTextSections('甲', shortHeadingMaxChars: 0),
        throwsArgumentError,
      );
      expect(
        () => splitTextSections(
          '甲',
          shortHeadingMaxChars: kTextSectionsMaxShortHeadingChars + 1,
        ),
        throwsArgumentError,
      );
      expect(
        () => splitTextSections('甲', fallbackHeadingMaxChars: 0),
        throwsArgumentError,
      );
      expect(
        () => splitTextSections('甲', summaryMinChars: 0),
        throwsArgumentError,
      );
      expect(
        () => splitTextSections(
          '甲',
          summaryMinChars: kTextSectionsMaxSummaryChars + 1,
        ),
        throwsArgumentError,
      );
      expect(
        () => splitTextSections('甲', summaryMinChars: 60, summaryMaxChars: 40),
        throwsArgumentError,
      );
      expect(
        () => splitTextSections(
          '甲',
          headingTitles: List.filled(kTextSectionsMaxHeadingTitles + 1, '标题'),
        ),
        throwsArgumentError,
      );
      expect(
        () => splitTextSections('甲', headingTitles: const ['']),
        throwsArgumentError,
      );
      expect(
        () => splitTextSections(
          '甲',
          headingTitles: ['标' * (kTextSectionsMaxHeadingTitleChars + 1)],
        ),
        throwsArgumentError,
      );
      expect(
        () => splitTextSections(
          '甲',
          summaryAnchor: '锚' * (kTextSectionsMaxAnchorChars + 1),
        ),
        throwsArgumentError,
      );
    });
  });

  group('flow v2：解析限制', () {
    Map<String, Object?> step([Map<String, Object?> extra = const {}]) => {
      'id': 'split',
      'op': 'text_sections',
      'input': 'body',
      'saveAs': 'sections',
      ...extra,
    };

    test('未知字段一律拒绝', () {
      for (final extra in const <String>[
        'headingRegex',
        'summaryKeywords',
        'locale',
        'charset',
      ]) {
        expect(
          () => _flow([
            step({extra: 'x'}),
          ]),
          throwsA(_flowFailure('FLOW_INVALID')),
          reason: '未知字段 $extra 应被拒绝',
        );
      }
    });

    test('标题词表须为 1..64 项、每项 1..16 字符的数组', () {
      for (final value in const <Object?>[
        <Object?>[],
        '负责人介绍',
        <Object?>['标题', 7],
        <Object?>[''],
      ]) {
        expect(
          () => _flow([
            step({'headingTitles': value}),
          ]),
          throwsA(_flowFailure('FLOW_INVALID')),
          reason: 'headingTitles=$value 应被拒绝',
        );
      }
      expect(
        () => _flow([
          step({
            'headingTitles': ['标' * (kTextSectionsMaxHeadingTitleChars + 1)],
          }),
        ]),
        throwsA(_flowFailure('FLOW_INVALID')),
      );
      expect(
        () => _flow([
          step({
            'headingTitles': List<Object?>.filled(
              kTextSectionsMaxHeadingTitles + 1,
              '标题',
            ),
          }),
        ]),
        throwsA(_flowFailure('FLOW_INVALID')),
      );
    });

    test('摘要锚点须为 1..32 字符文本', () {
      for (final value in const <Object?>[
        '',
        7,
        <Object?>['锚点'],
      ]) {
        expect(
          () => _flow([
            step({'summaryAnchor': value}),
          ]),
          throwsA(_flowFailure('FLOW_INVALID')),
          reason: 'summaryAnchor=$value 应被拒绝',
        );
      }
      expect(
        () => _flow([
          step({'summaryAnchor': '锚' * (kTextSectionsMaxAnchorChars + 1)}),
        ]),
        throwsA(_flowFailure('FLOW_INVALID')),
      );
    });

    test('四项阈值须为范围内整数', () {
      for (final key in const <String>[
        'shortHeadingMaxChars',
        'fallbackHeadingMaxChars',
        'summaryMinChars',
        'summaryMaxChars',
      ]) {
        for (final value in const <Object?>[0, -1, '20', 20.0, true]) {
          expect(
            () => _flow([
              step({key: value}),
            ]),
            throwsA(_flowFailure('FLOW_INVALID')),
            reason: '$key=$value 应被拒绝',
          );
        }
      }
      expect(
        () => _flow([
          step({'shortHeadingMaxChars': kTextSectionsMaxShortHeadingChars + 1}),
        ]),
        throwsA(_flowFailure('FLOW_INVALID')),
      );
      expect(
        () => _flow([
          step({'summaryMinChars': kTextSectionsMaxSummaryChars + 1}),
        ]),
        throwsA(_flowFailure('FLOW_INVALID')),
      );
    });

    test('摘要上限小于累计阈值时拒绝', () {
      expect(
        () => _flow([
          step({'summaryMinChars': 60, 'summaryMaxChars': 40}),
        ]),
        throwsA(_flowFailure('FLOW_INVALID')),
      );
    });

    test('输入与输出变量名须合法', () {
      expect(
        () => _flow(const [
          {'id': 'split', 'op': 'text_sections', 'saveAs': 'sections'},
        ]),
        throwsA(_flowFailure('FLOW_INVALID')),
      );
      expect(
        () => _flow(const [
          {'id': 'split', 'op': 'text_sections', 'input': 'Body'},
        ]),
        throwsA(_flowFailure('FLOW_INVALID')),
      );
    });

    test('schemaVersion 1 不认识该算子', () {
      expect(
        () => _flow([step()], schemaVersion: 1),
        throwsA(_flowFailure('FLOW_UNKNOWN_OP')),
      );
    });
  });

  group('flow v2：执行与输出', () {
    test('默认参数输出段落结构，未声明词表时按兜底标题切分', () async {
      final result = await _run([
        {
          'id': 'seed',
          'op': 'set',
          'value': _bodyWithHeadings,
          'saveAs': 'body',
        },
        {
          'id': 'split',
          'op': 'text_sections',
          'input': 'body',
          'saveAs': 'sections',
        },
        {
          'id': 'out',
          'op': 'emit',
          'input': 'sections',
          'saveAs': 'sectionsOut',
        },
      ]);
      final sections = result.outputs['sectionsOut']! as Map<String, Object?>;
      expect(sections['paragraphCount'], 3);
      expect(sections['headingCount'], 3);
      expect(sections['summary'], '');
      expect(sections['summaryAnchorFound'], isFalse);
      final paragraphs = sections['paragraphs']! as List<Object?>;
      expect(paragraphs, hasLength(3));
      final first = paragraphs.first! as Map<String, Object?>;
      expect(first['isHeading'], true);
      expect(first['title'], '一、负责人介绍张老师');
      expect(first['body'], '教授、博士生导师长期从事机器人教学');
      expect(first['text'], '一、负责人介绍张老师，教授、博士生导师长期从事机器人教学');
    });

    test('声明词表与锚点后输出摘要与拆分后的标题/正文', () async {
      final result = await _run([
        {
          'id': 'seed',
          'op': 'set',
          'value': _bodyWithHeadings,
          'saveAs': 'body',
        },
        {
          'id': 'split',
          'op': 'text_sections',
          'input': 'body',
          'headingTitles': _titles,
          'summaryAnchor': '班级简介',
          'saveAs': 'sections',
        },
        {
          'id': 'out',
          'op': 'emit',
          'input': 'sections',
          'saveAs': 'sectionsOut',
        },
      ]);
      final sections = result.outputs['sectionsOut']! as Map<String, Object?>;
      expect(sections['summaryAnchorFound'], isTrue);
      expect(sections['summary'], '本班面向智能制造与机器人产业需求依托机械、控制与工业设计等专业资源：:');
      final paragraphs = sections['paragraphs']! as List<Object?>;
      final second = paragraphs[1]! as Map<String, Object?>;
      expect(second['title'], '二、班级简介');
      expect(second['body'], '本班面向智能制造与机器人产业需求依托机械、控制与工业设计等专业资源：:');
    });

    test('trace 只记录结构与长度，不含正文与摘要原文', () async {
      final result = await _run([
        {
          'id': 'seed',
          'op': 'set',
          'value': _bodyWithHeadings,
          'saveAs': 'body',
        },
        {
          'id': 'split',
          'op': 'text_sections',
          'input': 'body',
          'headingTitles': _titles,
          'summaryAnchor': '班级简介',
          'saveAs': 'sections',
        },
      ]);
      final entry = result.broker.trace.singleWhere(
        (item) => item['type'] == 'text_sections',
      );
      expect(entry['step'], 'split');
      expect(entry['paragraphs'], 3);
      expect(entry['headings'], 3);
      expect(entry['summaryLength'], 35);
      expect(jsonEncode(result.broker.trace), isNot(contains('负责人介绍')));
      expect(jsonEncode(result.broker.trace), isNot(contains('智能制造')));
    });

    test('输入变量缺失与类型错误分别报错', () async {
      await expectLater(
        _run(const [
          {
            'id': 'split',
            'op': 'text_sections',
            'input': 'body',
            'saveAs': 's',
          },
        ]),
        throwsA(_flowFailure('FLOW_VARIABLE_MISSING')),
      );
      await expectLater(
        _run(const [
          {'id': 'seed', 'op': 'set', 'value': 42, 'saveAs': 'body'},
          {
            'id': 'split',
            'op': 'text_sections',
            'input': 'body',
            'saveAs': 's',
          },
        ]),
        throwsA(_flowFailure('FLOW_INPUT_INVALID')),
      );
    });

    test('输出变量重名按 FLOW_INVALID 拒绝', () async {
      await expectLater(
        _run(const [
          {'id': 'seed', 'op': 'set', 'value': '正文', 'saveAs': 'body'},
          {'id': 'out', 'op': 'emit', 'input': 'body', 'saveAs': 'sections'},
          {
            'id': 'split',
            'op': 'text_sections',
            'input': 'body',
            'saveAs': 'sections',
          },
        ]),
        throwsA(_flowFailure('FLOW_INVALID')),
      );
    });
  });
}
