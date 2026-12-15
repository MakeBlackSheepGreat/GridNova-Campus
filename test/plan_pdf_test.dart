import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/fetch/adapter.dart';
import 'package:gridnova_campus/fetch/plan_pdf.dart';
import 'package:gridnova_campus/sync/document_checkpoint.dart';

void main() {
  const profile = StudentProfile(major: '软件工程', studentNo: 'demo');
  final page = Uri.parse('https://example.edu/xsxy/index.html');
  test('从教务菜单进入个人方案页，跟进同源嵌入附件', () async {
    final requests = <String>[];
    final result = await fetchPlanPdf(
      page: page,
      html: '',
      profile: profile,
      menu: page.resolve('/menu'),
      loadPage: (uri) async {
        requests.add(uri.path);
        return uri.path == '/menu'
            ? '<a href="https://other.example/other">培养方案</a><a href="/details.html" title="培养方案">培养方案查询</a>'
            : '<embed src="/files/123.pdf" type="application/pdf">';
      },
      download: (uri) async {
        requests.add(uri.path);
        return Uint8List(0);
      },
    );
    expect(requests, [
      '/menu',
      '/details.html',
      '/details.html',
      '/files/123.pdf',
    ]);
    expect(result.issue, contains('下载失败'));
  });
  test('培养方案详情地址直接返回 PDF 时按字节解析', () async {
    final result = await fetchPlanPdf(
      page: page,
      html:
          '<a href="/jxzxjhgl/jxzxjhxxwh_cxDyJxzxjhxx.html?jxzxjhxx_id=demo&amp;gnmkdm=N100801">我的培养方案</a>',
      profile: profile,
      loadPage: (_) async =>
          throw StateError('direct PDF should not load as text'),
      download: (uri) {
        expect(uri.path, '/jxzxjhgl/jxzxjhxxwh_cxDyJxzxjhxx.html');
        return File(
          'test/fixtures/software_engineering_curriculum.pdf',
        ).readAsBytes();
      },
    );

    expect(result.plan, isNotNull, reason: result.issue);
    expect(result.plan!.allCourses.length, greaterThan(20));
  });
  test('年级和专业必须一致，未声明学位课列时不推断星号含义', () {
    const row = 'AB123456 测试课程 1 16 16 0 1 ★';
    const heading = '软件工程专业培养方案';
    expect(
      parsePlanPages(['$heading\n$row'], profile).plan!.degreeCourses,
      isEmpty,
    );
    expect(
      parsePlanPages(['$heading\n$row', '自动化专业培养方案\n$row'], profile).plan,
      isNull,
    );
    expect(
      parsePlanPages([
        '2023级$heading\n$row',
      ], const StudentProfile(major: '软件工程', grade: '2025')).plan,
      isNull,
    );
  });
  test('教务页面内嵌 PDF 读取真实文本层，课程与学分可持久化', () async {
    final result = await fetchPlanPdf(
      page: page,
      html:
          '<iframe title="培养方案" src="/pdfjs/viewer.html?file=%2Ffiles%2Fplan.pdf"></iframe>',
      profile: profile,
      download: (uri) {
        expect(uri.toString(), 'https://example.edu/files/plan.pdf');
        return File(
          'test/fixtures/software_engineering_curriculum.pdf',
        ).readAsBytes();
      },
    );
    final plan = result.plan;
    expect(plan, isNotNull, reason: result.issue);
    expect(plan!.allCourses.length, greaterThan(20));
    final course = plan.allCourses.firstWhere((c) => c.code == 'MY220010');
    expect(course.name, '思想道德与法治');
    expect(course.semester, 1);
    expect(course.credit, 3);
    expect(plan.degreeCourses.any((c) => c.code == 'WY160372'), isTrue);
    final doc = VaultDocument(profile: profile);
    final repo = Repository(doc);
    final checkpoint = SyncDocumentCheckpoint.capture(doc);
    repo.merge(FetchBundle(pdfPlan: plan));
    expect(
      VaultDocument.fromJson(doc.toJson()).pdfPlan!.allCourses.length,
      plan.allCourses.length,
    );
    repo.merge(FetchBundle(pdfPlanIssue: '下载失败'));
    expect(doc.pdfPlan, same(plan));
    expect(doc.pdfPlanIssue, '下载失败');
    repo.merge(
      FetchBundle(
        profile: const StudentProfile(studentNo: 'different', major: '软件工程'),
      ),
    );
    expect(doc.pdfPlan, isNull);
    repo.merge(FetchBundle(pdfPlan: plan));
    checkpoint.restore(doc);
    expect(doc.pdfPlan, isNull);
  });
  test('缺链接、异专业、纯扫描件和非 PDF 均无内置回退', () async {
    expect(parsePlanPages([''], profile).issue, contains('扫描'));
    expect(
      parsePlanPages(['自动化培养方案\nAB123456 课程 1 16 16 0 1'], profile).plan,
      isNull,
    );
    var calls = 0;
    for (final html in [
      '<a href="/calendar.pdf">校历</a>',
      '<a href="/plan.pdf">培养方案</a>',
    ]) {
      final result = await fetchPlanPdf(
        page: page,
        html: html,
        profile: profile,
        download: (uri) async {
          calls++;
          return Uint8List.fromList('login'.codeUnits);
        },
      );
      expect(result.plan, isNull);
      expect(result.issue, isNotNull);
    }
    expect(calls, 1);
  });
}
