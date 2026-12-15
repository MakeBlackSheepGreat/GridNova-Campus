import 'dart:io';
import 'dart:typed_data';

import 'package:pdfrx_engine/pdfrx_engine.dart';

import '../data/models.dart';
import '../school/degree_courses.dart';
import 'plan_links.dart';

const maxPlanBytes = 24 * 1024 * 1024;

/// 只保留结构化结果。链接可能含动态查询参数，不能写入备份或日志。
typedef PlanResult = ({DegreeCoursePlan? plan, String? issue});

Future<PlanResult> fetchPlanPdf({
  required Uri page,
  required String html,
  required StudentProfile? profile,
  required Future<Uint8List> Function(Uri) download,
  Future<String> Function(Uri)? loadPage,
  Uri? menu,
}) async {
  final major = profile?.major?.trim();
  if (major == null || major.isEmpty) {
    return (plan: null, issue: '未获取到学籍专业，请重新全量同步');
  }
  final candidates = [...planPdfLinks(html, page, major: major)];
  final detailPages = <String, Uri>{};
  if (candidates.isEmpty && loadPage != null) {
    final details = planDetailLinks(html, page).toSet();
    if (details.isEmpty && menu != null && menu.origin == page.origin) {
      final menuHtml = await loadPage(menu);
      candidates.addAll(planPdfLinks(menuHtml, menu, major: major));
      details.addAll(planDetailLinks(menuHtml, menu));
    }
    for (final detail in details.take(2)) {
      if (candidates.isNotEmpty) break;
      // 部分教务系统的 .html 详情地址直接返回 application/pdf。
      // 先按字节请求一次。若它实际返回 HTML，再读取页面并继续找嵌入链接，
      // 避免直接 PDF 的详情地址被文本接口重复请求和解码。
      candidates.add(detail);
      detailPages[detail.toString()] = detail;
    }
  }
  if (candidates.isEmpty) return (plan: null, issue: '教务页面未提供可识别的培养方案 PDF 链接');
  var issue = '培养方案 PDF 下载失败，请稍后重试';
  Future<void> loadEmbeddedPlanLinks(Uri candidate) async {
    final detail = detailPages[candidate.toString()];
    if (detail == null || loadPage == null) return;
    final detailHtml = await loadPage(detail);
    for (final link in planPdfLinks(
      detailHtml,
      detail,
      major: major,
      inPlanPage: true,
    )) {
      if (!candidates.contains(link)) candidates.add(link);
    }
  }

  var attempted = 0;
  for (var index = 0; index < candidates.length && attempted < 3; index++) {
    final candidate = candidates[index];
    attempted++;
    try {
      var uri = candidate;
      final file = uri.queryParameters['file'];
      if (file != null && uri.path.endsWith('viewer.html')) {
        uri = uri.resolve(file);
        if (uri.origin != page.origin || uri.userInfo.isNotEmpty) continue;
      }
      final bytes = await download(uri);
      if (bytes.length < 5 ||
          bytes.length > maxPlanBytes ||
          String.fromCharCodes(bytes.take(5)) != '%PDF-') {
        await loadEmbeddedPlanLinks(candidate);
        continue;
      }
      await pdfrxInitialize(tmpPath: Directory.systemTemp.path);
      final document = await PdfDocument.openData(bytes);
      try {
        if (document.pages.length > 150) {
          issue = '培养方案页数过多，无法自动识别个人方案';
          continue;
        }
        final pages = <String>[];
        for (final page in document.pages) {
          pages.add((await page.loadText())?.fullText ?? '');
        }
        final result = parsePlanPages(pages, profile!);
        if (result.plan != null) return result;
        issue = result.issue!;
      } finally {
        await document.dispose();
      }
    } catch (_) {
      // 单个附件失败不影响其他附件及原有教务成绩、学分同步。
      try {
        await loadEmbeddedPlanLinks(candidate);
      } catch (_) {
        // 详情页与附件都失败时继续尝试其余候选。
      }
    }
  }
  return (plan: null, issue: issue);
}

PlanResult parsePlanPages(List<String> pages, StudentProfile profile) {
  final text = pages.join('\n').replaceAll('\r', '');
  final compact = text.replaceAll(RegExp(r'\s+'), '');
  if (compact.isEmpty) return (plan: null, issue: 'PDF 缺少文本层，暂不支持扫描版');
  final major = profile.major?.trim() ?? '';
  final target = major.replaceAll(RegExp(r'\s+|[（(].*?[）)]'), '');
  if (target.isEmpty ||
      !compact.contains(target) ||
      !RegExp('培养方案|培养计划').hasMatch(compact)) {
    return (plan: null, issue: '无法确认 PDF 与当前专业匹配');
  }
  // 合订本里，大类公共课可与单个专业共存。其他专业标题意味着不能按全文取课。
  final titles = RegExp(
    r'^([\u4e00-\u9fff]{2,32})专业(?:本科)?(?:人才)?培养(?:方案|计划)$',
  );
  final grade = RegExp(r'20\d{2}').firstMatch(profile.grade ?? '')?[0];
  for (final line in text.split('\n')) {
    final heading = line.replaceAll(RegExp(r'\s+'), '');
    if (!RegExp(r'培养(?:方案|计划)$').hasMatch(heading)) continue;
    final year = RegExp(r'(20\d{2})级').firstMatch(heading)?[1];
    if (year != null && grade != null && grade != year) {
      return (plan: null, issue: '培养方案 PDF 与当前年级不匹配');
    }
    final name = titles.firstMatch(
      heading.replaceFirst(RegExp(r'^[\d.、]+[级版]?'), ''),
    )?[1];
    if (name != null && !name.endsWith('大类') && !name.endsWith(target)) {
      return (plan: null, issue: '培养方案 PDF 包含其他专业，无法确定个人课程');
    }
  }
  // 课程号和完整的学分、总学时、理论、实践、开课学期列共同定位课程。
  final code = RegExp(r'\b[A-Z]{2,4}\d{5,7}\b');
  final columns = RegExp(
    r'(?:^|\s)(\d{1,2}(?:\.\d{1,2})?)\s+(\d{1,3})\s+(\d{1,3})\s+(\d{1,3})\s+(1[0-2]|[1-9])(?:[ \t]*(★|√|是))?[ \t]*(?:\n|$)',
  );
  final courses = <DegreeCourse>[];
  final seen = <(String, int, String)>{};
  for (final page in pages) {
    final body = page.replaceAll('\r', '');
    final degreeColumn = body.replaceAll(RegExp(r'\s+'), '').contains('学位课');
    final matches = code.allMatches(body).toList();
    for (var i = 0; i < matches.length; i++) {
      final key = matches[i].group(0)!;
      final row = body.substring(
        matches[i].end,
        i + 1 < matches.length ? matches[i + 1].start : body.length,
      );
      final values = columns.firstMatch(row);
      if (values == null || values.start > 360) continue;
      final name = row
          .substring(0, values.start)
          .trim()
          .split('\n')
          .first
          .trim();
      if (!RegExp(r'[\u4e00-\u9fff]').hasMatch(name) || name.length > 65) {
        continue;
      }
      final term = int.parse(values[5]!);
      final hours = int.parse(values[2]!);
      if (hours != int.parse(values[3]!) + int.parse(values[4]!)) continue;
      if (!seen.add((key, term, name))) continue;
      courses.add(
        DegreeCourse(
          code: key,
          name: name,
          credit: double.parse(values[1]!),
          hours: hours,
          semester: term,
          isDegree: degreeColumn && values[6] != null ? true : null,
        ),
      );
    }
  }
  if (courses.isEmpty) return (plan: null, issue: '未识别到 PDF 中的课程表，请核对教务原文');
  return (
    plan: DegreeCoursePlan(
      major: major,
      college: profile.college,
      version: RegExp(r'(20\d{2})版').firstMatch(compact)?[1],
      fetchedAt: DateTime.now(),
      allCourses: courses,
    ),
    issue: null,
  );
}
