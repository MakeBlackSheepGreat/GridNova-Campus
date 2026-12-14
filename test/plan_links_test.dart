import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/fetch/plan_links.dart';

void main() {
  final page = Uri.parse(
    'https://jwxt.swust.edu.cn/xsxy/xsxyqk_cxXsxyqkIndex.html?gnmkdm=N105515',
  );

  group('planPdfLinks', () {
    test('识别同源 PDF 链接：相对地址、查询参数、实体与去重', () {
      const html = '''
        <html><body>
          <a href="../files/2024级培养方案.pdf?version=1&amp;lang=zh">2024级培养方案</a>
          <a href="/files/2024级培养方案.pdf?version=1&amp;lang=zh#page=2">重复链接</a>
          <a href="./plan.pdf?from=list">下载</a>
        </body></html>
      ''';

      final result = planPdfLinks(html, page);

      expect(result, [
        Uri.parse(
          'https://jwxt.swust.edu.cn/files/2024级培养方案.pdf?version=1&lang=zh',
        ),
        Uri.parse('https://jwxt.swust.edu.cn/xsxy/plan.pdf?from=list'),
      ]);
      expect(result.first.queryParameters, {'version': '1', 'lang': 'zh'});
    });

    test('识别 iframe / embed / object 及 param 回退中的嵌入方案文档', () {
      const html = '''
        <iframe src="/pdfjs/viewer.html?file=%2Ffiles%2F2024%E5%9F%B9%E5%85%BB%E6%96%B9%E6%A1%88.pdf" title="培养方案"></iframe>
        <embed src="/files/培养方案.pdf#page=1" type="application/pdf">
        <object data="/files/方案.pdf" type="application/pdf" title="2024级培养方案"></object>
        <object type="application/pdf"><param name="src" value="/files/2024培养方案.pdf"></object>
      ''';

      final result = planPdfLinks(html, page);

      expect(result, [
        Uri.parse(
          'https://jwxt.swust.edu.cn/pdfjs/viewer.html?file=%2Ffiles%2F2024%E5%9F%B9%E5%85%BB%E6%96%B9%E6%A1%88.pdf',
        ),
        Uri.parse('https://jwxt.swust.edu.cn/files/培养方案.pdf'),
        Uri.parse('https://jwxt.swust.edu.cn/files/方案.pdf'),
        Uri.parse('https://jwxt.swust.edu.cn/files/2024培养方案.pdf'),
      ]);
      expect(result[0].queryParameters['file'], '/files/2024培养方案.pdf');
    });

    test('识别明确的方案下载链接，并保留查询参数', () {
      const html = '''
        <a href="/system/_downloadfile?fileName=2024%E5%9F%B9%E5%85%BB%E6%96%B9%E6%A1%88.pdf&amp;id=7">附件下载</a>
        <a href="/xszc/downloadFile.html?id=99">2024级人才培养方案下载</a>
        <a href="/xszc/file?id=100" download="2024级培养方案.pdf">下载</a>
      ''';

      final result = planPdfLinks(html, page);

      expect(result, [
        Uri.parse(
          'https://jwxt.swust.edu.cn/system/_downloadfile?fileName=2024%E5%9F%B9%E5%85%BB%E6%96%B9%E6%A1%88.pdf&id=7',
        ),
        Uri.parse('https://jwxt.swust.edu.cn/xszc/downloadFile.html?id=99'),
        Uri.parse('https://jwxt.swust.edu.cn/xszc/file?id=100'),
      ]);
      expect(result.first.queryParameters['fileName'], '2024培养方案.pdf');
    });

    test('严格限制同源，排除跨源、危险协议、凭据与外链参数', () {
      const html = r'''
        <a href="https://evil.example/培养方案.pdf">培养方案</a>
        <a href="//evil.example/培养方案.pdf">培养方案</a>
        <a href="http://jwxt.swust.edu.cn/培养方案.pdf">培养方案</a>
        <a href="https://jwxt.swust.edu.cn:8443/培养方案.pdf">培养方案</a>
        <a href="javascript:alert('培养方案.pdf')">培养方案</a>
        <a href="data:application/pdf;base64,JVBERi0=">培养方案</a>
        <a href="vbscript:msgbox(1)">培养方案</a>
        <a href="file:///C:/培养方案.pdf">培养方案</a>
        <a href="mailto:jw@example.com?subject=培养方案.pdf">培养方案</a>
        <a href="https://user:pass@jwxt.swust.edu.cn/培养方案.pdf">培养方案</a>
        <a href="https://jwxt.swust.edu.cn\@evil.example/培养方案.pdf">培养方案</a>
        <iframe src="https://evil.example/embed/培养方案.pdf" title="培养方案"></iframe>
        <a href="//jwxt.swust.edu.cn/files/培养方案.pdf">同源协议相对地址</a>
        <a href="/files/培养方案.pdf?next=https://evil.example/x">培养方案</a>
        <a href="/pdfjs/viewer.html?file=https://evil.example/培养方案.pdf">培养方案</a>
        <a href="/files/培养方案2.pdf?from=https://jwxt.swust.edu.cn/list">培养方案</a>
      ''';

      final result = planPdfLinks(html, page);

      expect(result, [
        Uri.parse('https://jwxt.swust.edu.cn/files/培养方案.pdf'),
        Uri.parse(
          'https://jwxt.swust.edu.cn/files/培养方案2.pdf?from=https://jwxt.swust.edu.cn/list',
        ),
      ]);
    });

    test('排除无关附件、非 PDF 文档与普通方案页面', () {
      const html = '''
        <a href="/files/转专业名单.pdf">2024级转专业名单</a>
        <a href="/files/成绩单.pdf">成绩单打印</a>
        <a href="/files/2024培养方案修订通知.pdf">关于修订2024级培养方案的通知</a>
        <a href="/files/培养方案.pdf">成绩单</a>
        <a href="/files/2024培养方案.docx">2024级培养方案（Word版）</a>
        <a href="/download/培养方案.zip">2024级培养方案压缩包下载</a>
        <a href="/files/考试安排.pdf">2024级培养方案考试安排</a>
        <a href="/xszc/plan.html">培养方案</a>
        <a href="/files/培养方案.pdf">查阅</a>
      ''';

      final result = planPdfLinks(html, page);

      expect(result, [Uri.parse('https://jwxt.swust.edu.cn/files/培养方案.pdf')]);
    });

    test('按专业排除明确标注为其他专业的方案，保留目标专业与通用方案', () {
      const html = '''
        <a href="/files/计算机科学与技术专业培养方案.pdf">计算机科学与技术专业培养方案</a>
        <a href="/files/软件工程专业培养方案.pdf">软件工程专业培养方案</a>
        <a href="/files/软件工程-2024培养方案.pdf">下载</a>
        <a href="/files/软件工程/2024培养方案.pdf">下载</a>
        <a href="/files/信息工程学院2024级培养方案.pdf">信息工程学院2024级培养方案</a>
        <a href="/files/2024级本科人才培养方案.pdf">2024级本科人才培养方案</a>
        <a href="/files/通信工程2024级培养方案.pdf">通信工程2024级培养方案</a>
        <a href="/files/2024培养方案.pdf">软件工程</a>
      ''';

      expect(planPdfLinks(html, page, major: '计算机科学与技术'), [
        Uri.parse('https://jwxt.swust.edu.cn/files/计算机科学与技术专业培养方案.pdf'),
        Uri.parse('https://jwxt.swust.edu.cn/files/信息工程学院2024级培养方案.pdf'),
        Uri.parse('https://jwxt.swust.edu.cn/files/2024级本科人才培养方案.pdf'),
      ]);

      expect(planPdfLinks(html, page, major: '软件工程'), [
        Uri.parse('https://jwxt.swust.edu.cn/files/软件工程专业培养方案.pdf'),
        Uri.parse('https://jwxt.swust.edu.cn/files/软件工程-2024培养方案.pdf'),
        Uri.parse('https://jwxt.swust.edu.cn/files/软件工程/2024培养方案.pdf'),
        Uri.parse('https://jwxt.swust.edu.cn/files/信息工程学院2024级培养方案.pdf'),
        Uri.parse('https://jwxt.swust.edu.cn/files/2024级本科人才培养方案.pdf'),
        Uri.parse('https://jwxt.swust.edu.cn/files/2024培养方案.pdf'),
      ]);

      expect(planPdfLinks(html, page), hasLength(8));
    });

    test('专业名带括号方向时仍能匹配对应专业', () {
      const html = '''
        <a href="/files/软件工程专业培养方案.pdf">软件工程专业培养方案</a>
        <a href="/files/计算机科学与技术专业培养方案.pdf">计算机科学与技术专业培养方案</a>
        <a href="/files/2024级本科人才培养方案.pdf">2024级本科人才培养方案</a>
      ''';

      expect(planPdfLinks(html, page, major: ' 软件工程（卓越工程师） '), [
        Uri.parse('https://jwxt.swust.edu.cn/files/软件工程专业培养方案.pdf'),
        Uri.parse('https://jwxt.swust.edu.cn/files/2024级本科人才培养方案.pdf'),
      ]);
    });

    test('遵循同源 base 解析相对地址，跨源 base 下的相对链接被拒绝', () {
      const sameOriginBase = '''
        <base href="/jw/2024/">
        <a href="files/培养方案.pdf">培养方案</a>
      ''';

      expect(planPdfLinks(sameOriginBase, page), [
        Uri.parse('https://jwxt.swust.edu.cn/jw/2024/files/培养方案.pdf'),
      ]);

      const crossOriginBase = '''
        <base href="https://evil.example/jw/">
        <a href="files/培养方案.pdf">培养方案</a>
        <a href="https://jwxt.swust.edu.cn/files/培养方案.pdf">培养方案</a>
      ''';

      expect(planPdfLinks(crossOriginBase, page), [
        Uri.parse('https://jwxt.swust.edu.cn/files/培养方案.pdf'),
      ]);
    });

    test('同源要求端口一致，非法页面地址返回空列表', () {
      const html = '''
        <a href="/files/培养方案.pdf">培养方案</a>
        <a href="https://jwxt.swust.edu.cn/files/培养方案.pdf">培养方案</a>
      ''';

      expect(
        planPdfLinks(
          html,
          Uri.parse('https://jwxt.swust.edu.cn:8443/xsxy/index.html'),
        ),
        [Uri.parse('https://jwxt.swust.edu.cn:8443/files/培养方案.pdf')],
      );

      expect(
        planPdfLinks(
          '<a href="/培养方案.pdf">培养方案</a>',
          Uri.parse('ftp://jwxt.swust.edu.cn/xsxy/index.html'),
        ),
        isEmpty,
      );
      expect(
        planPdfLinks(
          '<a href="/培养方案.pdf">培养方案</a>',
          Uri.parse('/xsxy/index.html'),
        ),
        isEmpty,
      );
      expect(planPdfLinks('', page), isEmpty);
    });

    test('识别查询参数中的 PDF 文件名并保留参数', () {
      const html = '''
        <a href="?file=%E5%9F%B9%E5%85%BB%E6%96%B9%E6%A1%88.pdf&amp;download=1">下载</a>
      ''';

      final result = planPdfLinks(html, page);

      expect(result, hasLength(1));
      expect(result.single.path, page.path);
      expect(result.single.queryParameters['file'], '培养方案.pdf');
      expect(result.single.queryParameters['download'], '1');
    });
  });
}
