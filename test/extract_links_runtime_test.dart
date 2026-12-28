import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_flow.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';

class _NoTransport implements NetworkTransport {
  @override
  Future<TransportResponse> send(TransportRequest request) async {
    throw StateError('链接发现不应发起网络请求');
  }
}

/// 合成页面基地址：域名与路径都是测试固定值。
const String _pageUrl = 'https://jw.example/plan/index.html';

/// 由插件声明的方案词表，宿主不内置这些取值。
const List<String> _planKeywords = ['培养方案', '培养计划'];
const List<String> _notMajorTokens = [
  '本科',
  '全日制',
  '全校',
  '各专业',
  '各',
  '年级',
  '年度',
  '届',
  '级',
  '年',
  '版',
  '专业',
  '培养方案',
  '培养计划',
  '下载',
  '查看',
  '附件',
  '文件',
  '文档',
  '链接',
  '详情',
  '通知',
];
const List<String> _orgSuffixes = [
  '学院',
  '学部',
  '系',
  '部',
  '处',
  '中心',
  '办公室',
  '委员会',
  '学校',
];
const List<String> _stripSuffixes = [
  '培养方案',
  '培养计划',
  '本科人才培养',
  '人才培养',
  '普通本科',
  '全日制本科',
  '本科生',
  '本科',
  '专科',
  '专升本',
  '各专业',
  '专业',
  '年级',
  '年度',
  '届',
  '级',
  '年',
  '版本',
  '版',
  '修订版',
  '人才',
  '各',
  '下载',
  '查看',
  '预览',
  '打开',
  '点击',
  '文件',
  '文档',
  '附件',
  '链接',
  '详情',
  '进入',
];
const List<String> _stripPrefixes = [
  '附件一',
  '附件二',
  '点击查看',
  '点击下载',
  '请查看',
  '请点击',
  '请下载',
  '同学们',
  '同学',
  '查看',
  '点击',
  '下载',
  '预览',
  '打开',
  '关于',
  '有关',
  '全校',
  '学校',
  '我校',
  '普通本科',
  '全日制本科',
  '本科生',
  '本科',
  '各专业',
  '各',
];

Map<String, Object?> _majorFilter(String major) => {
  'major': major,
  'majorSuffix': '专业',
  'planKeywords': _planKeywords,
  'notMajorTokens': _notMajorTokens,
  'orgSuffixes': _orgSuffixes,
  'stripSuffixes': _stripSuffixes,
  'stripPrefixes': _stripPrefixes,
};

DeclarativeFlow _flow(Map<String, Object?> step) =>
    DeclarativeFlow.fromDocument({
      'schemaVersion': 2,
      'flows': {
        'f': {
          'id': 'f',
          'steps': [
            step,
            {
              'id': 'out',
              'op': 'emit',
              'input': step['saveAs'],
              'saveAs': 'links',
            },
          ],
        },
      },
    }, 'f');

Future<List<Map<String, Object?>>> _run(
  Map<String, Object?> step,
  String html, {
  Map<String, Object?> vars = const {},
}) async {
  final broker = HostBroker(
    transport: _NoTransport(),
    grants: const <String, PluginGrant>{},
  );
  final result = await _flow(step).run(
    broker: broker,
    pluginId: 'org.example.plan',
    prompts: (_) async => const <String, String>{},
    initialVars: {...vars, 'page': html},
  );
  return (result.outputs['links'] as List).cast<Map<String, Object?>>();
}

List<Object?> _urls(List<Map<String, Object?>> links) =>
    links.map((link) => link['url']).toList();

List<Object?> _labels(List<Map<String, Object?>> links) =>
    links.map((link) => link['label']).toList();

void main() {
  group('来源元素与地址规范化', () {
    const html = '''
<html><body>
  <a href="/a/plan-one.pdf">方案一</a>
  <map name="m"><area href="/a/plan-area.pdf" alt="方案二"></map>
  <iframe src="/b/plan-frame.pdf" title="方案框架"></iframe>
  <embed src="/b/plan-embed.pdf" title="方案嵌入">
  <object data="/b/plan-object.pdf">方案对象</object>
  <object><param name="src" value="/b/plan-param.pdf">方案参数</object>
  <object data="/b/plan-data.pdf"><param name="src" value="/b/ignored.pdf">方案数据</object>
  <object><param name="width" value="/b/ignored2.pdf"></object>
  <param name="movie" value="/b/orphan.pdf">
  <a href="/a/plan-one.pdf#page=2">方案一重复</a>
  <a href="https://other.example/a/plan.pdf">方案外站</a>
  <a href="ftp://jw.example/a/plan.pdf">方案非 HTTP</a>
  <a href="/a/plan-user.pdf?u=1">方案带参数</a>
</body></html>
''';

    test(
      'sources 覆盖 a/area/iframe/embed/object/objectParam 并保持文档顺序去重',
      () async {
        final links = await _run({
          'id': 'links',
          'op': 'extract_links',
          'input': 'page',
          'baseUrl': _pageUrl,
          'sources': ['a', 'area', 'iframe', 'embed', 'object', 'objectParam'],
          'labelFields': ['text', 'title', 'alt'],
          'pdfSignal': 'require',
          'max': 16,
          'saveAs': 'links',
        }, html);

        expect(_urls(links), [
          'https://jw.example/a/plan-one.pdf',
          'https://jw.example/a/plan-area.pdf',
          'https://jw.example/b/plan-frame.pdf',
          'https://jw.example/b/plan-embed.pdf',
          'https://jw.example/b/plan-object.pdf',
          'https://jw.example/b/plan-param.pdf',
          'https://jw.example/b/plan-data.pdf',
          'https://jw.example/a/plan-user.pdf?u=1',
        ]);
        // area 没有文本时用 alt 聚合出标签。
        expect(links[1]['label'], '方案二');
      },
    );

    test('frame 元素按 src 参与发现', () async {
      const frameset = '''
<frameset rows="50%,50%">
  <frame src="/b/plan-frameset.pdf">
</frameset>
''';
      final links = await _run({
        'id': 'links',
        'op': 'extract_links',
        'input': 'page',
        'baseUrl': _pageUrl,
        'sources': ['frame'],
        'labelFields': ['title', 'alt'],
        'pdfSignal': 'off',
        'saveAs': 'links',
      }, frameset.replaceFirst('<frame ', '<frame title="方案框架" '));
      expect(_urls(links), ['https://jw.example/b/plan-frameset.pdf']);
    });

    test('未声明 sources 时只扫描 a[href]，片段被去掉', () async {
      final links = await _run({
        'id': 'links',
        'op': 'extract_links',
        'input': 'page',
        'baseUrl': _pageUrl,
        'pdfSignal': 'require',
        'max': 16,
        'saveAs': 'links',
      }, html);
      expect(_urls(links), [
        'https://jw.example/a/plan-one.pdf',
        'https://jw.example/a/plan-user.pdf?u=1',
      ]);
    });
  });

  group('base 与安全校验', () {
    test('安全 <base href> 参与相对地址解析，绝对地址不受影响', () async {
      const html = '''
<base href="/base/dir/">
<a href="plan-b1.pdf">方案一</a>
<a href="/abs/plan-b2.pdf">方案二</a>
''';
      final links = await _run({
        'id': 'links',
        'op': 'extract_links',
        'input': 'page',
        'baseUrl': _pageUrl,
        'pdfSignal': 'require',
        'saveAs': 'links',
      }, html);
      expect(_urls(links), [
        'https://jw.example/base/dir/plan-b1.pdf',
        'https://jw.example/abs/plan-b2.pdf',
      ]);
    });

    test('带反斜杠的 <base> 被忽略，退回页面地址', () async {
      const html = '''
<base href="\\other.example/x/">
<a href="plan-c1.pdf">方案一</a>
''';
      final links = await _run({
        'id': 'links',
        'op': 'extract_links',
        'input': 'page',
        'baseUrl': _pageUrl,
        'pdfSignal': 'require',
        'saveAs': 'links',
      }, html);
      expect(_urls(links), ['https://jw.example/plan/plan-c1.pdf']);
    });

    test('跨源 <base> 让相对地址变成外站地址并被同源规则丢弃', () async {
      const html = '''
<base href="https://other.example/base/">
<a href="plan-d1.pdf">方案一</a>
''';
      final links = await _run({
        'id': 'links',
        'op': 'extract_links',
        'input': 'page',
        'baseUrl': _pageUrl,
        'pdfSignal': 'require',
        'saveAs': 'links',
      }, html);
      expect(links, isEmpty);
    });

    test('控制字符、反斜杠与带用户信息的地址被拒绝', () async {
      const html = '''
<a href="/e/plan-ok.pdf">方案正常</a>
<a href="/e/plan&#92;bad.pdf">方案反斜杠</a>
<a href="/e/plan-tab.pdf&#9;x">方案制表符</a>
<a href="https://user@jw.example/e/plan-user.pdf">方案用户信息</a>
<a href="/e/view.html?file=https://other.example/e/x.pdf">方案嵌套外站</a>
<a href="/e/view.html?file=%2Fe%2Fplan-nested.pdf">方案嵌套同源</a>
''';
      final links = await _run({
        'id': 'links',
        'op': 'extract_links',
        'input': 'page',
        'baseUrl': _pageUrl,
        'pdfSignal': 'require',
        'saveAs': 'links',
      }, html);
      expect(_urls(links), [
        'https://jw.example/e/plan-ok.pdf',
        'https://jw.example/e/view.html?file=%2Fe%2Fplan-nested.pdf',
      ]);
    });
  });

  group('标签文字聚合', () {
    test('labelFields 依次采集 text/title/aria-label/alt/download 与子元素', () async {
      const html = '''
<a href="/f/plan-t1.pdf" title="方案标题"><img alt="图标">正文</a>
<a href="/f/plan-t2.pdf" aria-label="方案无障碍"></a>
<a href="/f/plan-t3.pdf" download="plan.pdf"></a>
<a href="/f/plan-t4.pdf" alt="方案属性"></a>
<a href="/f/plan-t5.pdf" title="方案提示"></a>
<a href="/f/plan-t6.pdf"><img alt="方案图片"></a>
''';
      final links = await _run({
        'id': 'links',
        'op': 'extract_links',
        'input': 'page',
        'baseUrl': _pageUrl,
        'labelFields': [
          'text',
          'title',
          'ariaLabel',
          'alt',
          'download',
          'descendants',
        ],
        'pdfSignal': 'require',
        'max': 16,
        'saveAs': 'links',
      }, html);
      expect(_labels(links), [
        '正文 方案标题 图标',
        '方案无障碍',
        'plan.pdf',
        '方案属性',
        '方案提示',
        '方案图片',
      ]);
    });

    test('默认只采集元素文本，空文本候选被丢弃', () async {
      const html = '''
<a href="/f/plan-t1.pdf" title="方案标题">正文</a>
<a href="/f/plan-t2.pdf" title="只有标题"></a>
''';
      final links = await _run({
        'id': 'links',
        'op': 'extract_links',
        'input': 'page',
        'baseUrl': _pageUrl,
        'pdfSignal': 'require',
        'saveAs': 'links',
      }, html);
      expect(_labels(links), ['正文']);
    });
  });

  group('PDF 信号与非 PDF 排除', () {
    const html = '''
<a href="/g/plan-r1.pdf">方案一</a>
<a href="/g/view-r2.html?file=%2Fg%2Fplan-r2.PDF">方案二</a>
<a href="/g/view-r3.html?doc=/g/plan-r3.pdf">方案三</a>
<a href="/g/download-r4.html?id=plan-r4">方案四 .pdf</a>
<object data="/g/plan-r5" type="application/pdf">方案五</object>
<a href="/g/plan-r6.docx">方案六</a>
<a href="/g/plan-r7.html">方案七</a>
<a href="/g/plan-r8">方案八.docx</a>
<a href="/g/plan-r9.pdf;jsessionid=ABC">方案九</a>
''';

    test('pdfSignal=require 只接受路径/查询值/标签/type 的 PDF 信号', () async {
      final links = await _run({
        'id': 'links',
        'op': 'extract_links',
        'input': 'page',
        'baseUrl': _pageUrl,
        'sources': ['a', 'object'],
        'pdfSignal': 'require',
        'max': 16,
        'saveAs': 'links',
      }, html);
      expect(_urls(links), [
        'https://jw.example/g/plan-r1.pdf',
        'https://jw.example/g/view-r2.html?file=%2Fg%2Fplan-r2.PDF',
        'https://jw.example/g/view-r3.html?doc=/g/plan-r3.pdf',
        'https://jw.example/g/download-r4.html?id=plan-r4',
        'https://jw.example/g/plan-r5',
        'https://jw.example/g/plan-r9.pdf;jsessionid=ABC',
      ]);
    });

    test('pdfSignalsOnly:true 与 pdfSignal=require 等价', () async {
      final links = await _run({
        'id': 'links',
        'op': 'extract_links',
        'input': 'page',
        'baseUrl': _pageUrl,
        'sources': ['a', 'object'],
        'pdfSignalsOnly': true,
        'max': 16,
        'saveAs': 'links',
      }, html);
      expect(_urls(links), hasLength(6));
    });
  });

  group('下载语义', () {
    const html = '''
<a href="/h/plan-file.html?action=download&id=1">方案一</a>
<a href="/h/getfile?id=2">方案二</a>
<a href="/h/plan-dl"><span>方案三</span> 下载</a>
<a href="/h/download-plan.pdf">方案四</a>
<a href="/h/plan-office.docx?action=download">方案五</a>
<a href="/h/plan-plain.html">方案六</a>
''';

    test('pdfSignal=requireOrDownload 接受明确的下载入口', () async {
      final links = await _run({
        'id': 'links',
        'op': 'extract_links',
        'input': 'page',
        'baseUrl': _pageUrl,
        'pdfSignal': 'requireOrDownload',
        'max': 16,
        'saveAs': 'links',
      }, html);
      expect(_labels(links), ['方案一', '方案二', '方案三 下载', '方案四']);
    });

    test('下载入口仍不能是明确非 PDF 的附件', () async {
      final links = await _run({
        'id': 'links',
        'op': 'extract_links',
        'input': 'page',
        'baseUrl': _pageUrl,
        'pdfSignal': 'require',
        'excludeExtensions': ['ofd'],
        'max': 16,
        'saveAs': 'links',
      }, '<a href="/h/plan-ofd.ofd">方案一</a><a href="/h/plan-ok.pdf">方案二</a>');
      expect(_urls(links), ['https://jw.example/h/plan-ok.pdf']);
    });
  });

  group('页面链接发现与负向过滤', () {
    const html = '''
<a href="/i/detail/plan-main.html">查看培养方案</a>
<a href="/i/detail/plan-second.html">我的培养计划详情</a>
<a href="/i/plan-file.pdf">培养方案</a>
<a href="/i/plan-office.docx">培养方案</a>
<a href="/i/news/plan-notice.html">培养方案通知</a>
<a href="/i/detail/plan-leaf.html">培养方案</a>
<a href="/plan/index.html">培养方案页自身</a>
''';

    test('pdfSignal=exclude 用于发现详情页，丢弃 PDF 与非 PDF 附件', () async {
      final links = await _run({
        'id': 'links',
        'op': 'extract_links',
        'input': 'page',
        'baseUrl': _pageUrl,
        'matchAny': ['培养方案', '培养计划'],
        'labelPattern':
            r'^(?:查看|我的|个人|专业|学生|本科|人才)*'
            r'(?:培养方案|培养计划)(?:查看|查询|详情|预览)?$',
        'pdfSignal': 'exclude',
        'max': 16,
        'saveAs': 'links',
      }, html);
      expect(_urls(links), [
        'https://jw.example/i/detail/plan-main.html',
        'https://jw.example/i/detail/plan-second.html',
        'https://jw.example/i/detail/plan-leaf.html',
      ]);
    });

    test('excludeTextAny 只检查标签与文件名类文本', () async {
      const page = '''
<a href="/j/plan-a.pdf">2024级培养方案</a>
<a href="/j/plan-notice.pdf">培养方案通知</a>
<a href="/j/transcript.pdf">培养方案成绩单</a>
<a href="/j/notice/plan-b.pdf">培养方案</a>
<a href="/j/notice-plan-c.pdf">培养方案</a>
''';
      final links = await _run({
        'id': 'links',
        'op': 'extract_links',
        'input': 'page',
        'baseUrl': _pageUrl,
        'matchAny': ['培养方案', '培养计划', 'curriculum'],
        'excludeTextAny': ['通知', '成绩', 'notice', 'announcement'],
        'pdfSignal': 'require',
        'max': 16,
        'saveAs': 'links',
      }, page);
      expect(_urls(links), [
        'https://jw.example/j/plan-a.pdf',
        'https://jw.example/j/notice/plan-b.pdf',
      ]);
    });

    test('matchAny 在标签、路径与查询值上折叠空白与大小写', () async {
      const page = '''
<a href="/k/CURRICULUM-plan.pdf">Curriculum</a>
<a href="/k/其他.pdf">其他资料</a>
''';
      final links = await _run({
        'id': 'links',
        'op': 'extract_links',
        'input': 'page',
        'baseUrl': _pageUrl,
        'matchAny': ['curriculum'],
        'pdfSignal': 'require',
        'saveAs': 'links',
      }, page);
      expect(_urls(links), ['https://jw.example/k/CURRICULUM-plan.pdf']);
    });
  });

  group('专业过滤', () {
    const html = '''
<a href="/l/plan-sample.pdf">样本工程专业培养方案</a>
<a href="/l/plan-sample2.pdf">2024级样本工程培养方案</a>
<a href="/l/plan-other.pdf">示例科学专业培养方案</a>
<a href="/l/plan-other2.pdf">示例科学培养方案</a>
<a href="/l/示例科学/plan-x.pdf">培养方案路径示例</a>
<a href="/l/plan-college.pdf">信息工程学院培养方案</a>
<a href="/l/plan-all.pdf">全校各专业培养方案</a>
<a href="/l/plan-grade.pdf">2024级培养方案</a>
<a href="/l/plan-plain.pdf">培养方案</a>
''';

    test('majorFilter 保留本专业与通用方案，排除明确的其他专业', () async {
      final links = await _run(
        {
          'id': 'links',
          'op': 'extract_links',
          'input': 'page',
          'baseUrl': _pageUrl,
          'pdfSignal': 'require',
          'majorFilter': _majorFilter('{{major}}'),
          'max': 16,
          'saveAs': 'links',
        },
        html,
        vars: {'major': '样本工程'},
      );
      expect(_urls(links), [
        'https://jw.example/l/plan-sample.pdf',
        'https://jw.example/l/plan-sample2.pdf',
        'https://jw.example/l/plan-college.pdf',
        'https://jw.example/l/plan-all.pdf',
        'https://jw.example/l/plan-grade.pdf',
        'https://jw.example/l/plan-plain.pdf',
      ]);
    });

    test('空的专业变量不启用过滤', () async {
      final links = await _run(
        {
          'id': 'links',
          'op': 'extract_links',
          'input': 'page',
          'baseUrl': _pageUrl,
          'pdfSignal': 'require',
          'majorFilter': _majorFilter('{{major}}'),
          'max': 16,
          'saveAs': 'links',
        },
        html,
        vars: {'major': ''},
      );
      expect(links, hasLength(9));
    });
  });

  group('解析期校验', () {
    Map<String, Object?> base(Map<String, Object?> extra) => {
      'id': 'links',
      'op': 'extract_links',
      'input': 'page',
      'baseUrl': _pageUrl,
      'saveAs': 'links',
      ...extra,
    };

    test('非法取值在解析期被拒绝', () {
      final invalid = <Map<String, Object?>>[
        base({
          'selector': 'a[href]',
          'sources': ['a'],
        }),
        base({
          'sources': ['a', 'video'],
        }),
        base({
          'sources': ['a', 'a'],
        }),
        base({
          'labelFields': ['text', 'data-src'],
        }),
        base({'labelPattern': '('}),
        base({'pdfSignal': 'maybe'}),
        base({'pdfSignal': 'require', 'pdfSignalsOnly': true}),
        base({
          'excludeExtensions': ['PDF'],
        }),
        base({
          'majorFilter': {'major': '样本工程', 'unknown': 1},
        }),
        base({
          'majorFilter': {'major': '样本工程', 'majorSuffix': 2024},
        }),
      ];
      for (final step in invalid) {
        expect(
          () => _flow(step),
          throwsA(
            isA<PluginFailure>().having(
              (failure) => failure.code,
              'code',
              'FLOW_INVALID',
            ),
          ),
        );
      }
    });
  });
}
