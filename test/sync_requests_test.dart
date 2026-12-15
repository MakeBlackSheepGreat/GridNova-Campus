import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/fetch/adapter.dart';
import 'package:gridnova_campus/fetch/aexp.dart';
import 'package:gridnova_campus/fetch/jwglxt.dart';
import 'package:gridnova_campus/fetch/registry.dart';
import 'package:gridnova_campus/net/session.dart';

class _Session extends AcademicSession {
  final requests = <Uri>[];
  final terms = <String>[];
  String lab = '';
  int examStatus = 200;
  @override
  Future<Uint8List> downloadPdf(Uri url, {required int maxBytes}) async {
    requests.add(url);
    return File(
      'test/fixtures/software_engineering_curriculum.pdf',
    ).readAsBytes();
  }

  @override
  Future<HttpResult> send(
    String method,
    Uri url, {
    Map<String, String>? form,
    Map<String, String>? headers,
    List<int>? bodyBytes,
    String? contentType,
    bool followRedirects = false,
    int maxRedirects = 8,
    String? userAgentOverride,
  }) async {
    requests.add(url);
    if (form != null) terms.add('${form['xnm']}/${form['xqm']}');
    final body = switch (url.pathSegments.first) {
      'xsxxxggl' => '<span id="zymc">软件工程</span><span id="xh">demo</span>',
      'xsxy' => '<a href="/files/plan.pdf">培养方案</a>',
      'kbcx' => '{"kbList":[{"kcmc":"课程","xqj":"1","jc":"1-2","zcd":"1-16周"}]}',
      'cjcx' || 'kwgl' => '{"items":[]}',
      _ => lab,
    };
    return HttpResult(
      statusCode: url.path.contains('/kwgl/') ? examStatus : 200,
      url: url,
      bytes: Uint8List(0),
      headers: const {},
      body: body,
    );
  }
}

void main() {
  late _Session session;
  setUp(() => session = _Session());
  tearDown(() => session.close());
  Future<FetchBundle> fetch(SyncScope scope, {bool lab = false}) {
    final AcademicAdapter adapter = lab ? AexpAdapter() : JwglxtAdapter();
    final ctx = FetchContext(
      account: defaultAccountFor(adapter.kind),
      session: session,
    );
    return adapter.fetchAll(
      ctx,
      semester: Semester(
        id: '2026-2027-1',
        name: '秋季',
        startDate: DateTime(2026, 9),
      ),
      scope: scope,
    );
  }

  test('全量同步从当前学籍和教务附件生成方案', () async {
    final result = await fetch(SyncScope.full);
    expect(
      session.requests.where((uri) => uri.path == '/files/plan.pdf'),
      hasLength(1),
    );
    expect(result.pdfPlan?.major, '软件工程');
    expect(result.pdfPlan?.allCourses, isNotEmpty);
    expect(result.pdfPlanIssue, isNull);
  });
  for (final entry in {
    SyncScope.weekly: ['kbcx', 'kwgl'],
    SyncScope.grades: ['cjcx'],
    SyncScope.exams: ['kwgl'],
  }.entries) {
    test('${entry.key} 仅请求指定模块', () async {
      final result = await fetch(entry.key);
      expect(result.warnings, isEmpty);
      expect(session.requests.map((u) => u.pathSegments.first), entry.value);
      if (entry.key != SyncScope.grades) {
        expect(session.terms, everyElement('2026/3'));
      }
      expect(entry.key.includes(SourceKind.matrix), isFalse);
      expect(
        entry.key.includes(SourceKind.aexp),
        entry.key == SyncScope.weekly,
      );
    });
  }
  test('考试请求失败只尝试本学期', () async {
    session.examStatus = 503;
    final result = await fetch(SyncScope.weekly);
    expect(result.warnings, isNotEmpty);
    expect(session.terms, everyElement('2026/3'));
  });
  test('实验只查本学期，空表与解析失败分开处理', () async {
    session.lab =
        '<table class="tablelist"><tr><th>课程名称</th><th>项目名称</th><th>上课时间</th><th>地点</th><th>教师</th></tr></table>';
    final result = await fetch(SyncScope.weekly, lab: true);
    expect(
      session.requests
          .where((u) => u.queryParameters.containsKey('currYearterm'))
          .map((u) => u.queryParameters['currYearterm']),
      ['2026-2027-1'],
    );
    expect(result.confirmedEmpty, isTrue);
    session.lab = '<html>错误页面</html>';
    final failed = await fetch(SyncScope.weekly, lab: true);
    expect(failed.confirmedEmpty, isFalse);
    expect(failed.warnings, isNotEmpty);
  });
}
