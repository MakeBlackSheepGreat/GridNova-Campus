/// 矩阵教务管理系统适配器（ColdFusion）。
///
/// 对应：西南科技大学「老教务系统（查询）」
/// 入口：https://matrix.dean.swust.edu.cn/acadmicManager/
///      学生门户 index.cfm?event=studentPortal:DEFAULT_EVENT
///
/// 已实测的部分：
///   * 首页可由 `acadmicManager/index.cfm` 访问，页面标题「西南科技大学教务管理系统」；
///   * 资源目录 `/acadmicRes/`，页面元数据带 `Page Metadata Generated On` 的 ColdFusion 指纹；
///   * 学生门户未登录时会跳转统一身份认证（CAS）。
///
/// 未实测的部分：登录成功之后的功能页 URL 命名。ColdFusion 的 `event=模块:动作`
/// 是一套内部枚举，不同学校/版本不一样，硬编码必然失效。因此这里不猜路径，
/// 而是登录后从门户页面**发现**功能入口，再用通用表格解析器抽取。
/// 这套"自适应发现"对结构未知的系统更稳，也符合本项目"多系统混乱"的前提。
library;

import 'package:html/dom.dart' as dom;

import '../auth/unified_auth.dart';
import '../data/models.dart';
import '../net/session.dart';
import 'adapter.dart';
import 'generic_parser.dart';
import 'parsers.dart';

class MatrixAdapter implements AcademicAdapter {
  @override
  SourceKind get kind => SourceKind.matrix;

  @override
  Set<FetchCapability> get capabilities => {
    // 课表只认新教务（正方 jwglxt）——它的接口返回结构化 JSON，字段齐全。
    // 老教务的课表只能靠通用表格解析器猜，实测会把菜单和统计表误当成课程，
    // 混进课表后同一格出现好几条重复，所以这里只取成绩与考试。
    FetchCapability.grades,
    FetchCapability.exams,
  };

  static const String _portalPath =
      'index.cfm?event=studentPortal:DEFAULT_EVENT';

  String _root(String baseUrl) => baseUrl.replaceAll(RegExp(r'/+$'), '');

  Uri _portal(String baseUrl) => Uri.parse('${_root(baseUrl)}/$_portalPath');

  @override
  Future<DetectResult> detect(AcademicSession session, Uri baseUrl) async {
    final evidence = <String>[];
    try {
      final res = await session.get(
        _portal(baseUrl.toString()),
        followRedirects: true,
      );
      if (res.body.contains('acadmicManager')) evidence.add('acadmicManager');
      if (res.body.contains('ColdFusion') ||
          res.body.contains('Page Metadata Generated On')) {
        evidence.add('coldfusion');
      }
      if (res.body.contains('教务管理系统')) evidence.add('教务管理系统');
      if (res.body.contains('studentPortal')) evidence.add('studentPortal');
      if (res.url.host.contains('matrix')) evidence.add('matrix');
      return DetectResult(
        matched: evidence.isNotEmpty,
        kind: SourceKind.matrix,
        version: 'ColdFusion',
        evidence: evidence,
      );
    } catch (_) {
      return DetectResult.none(SourceKind.matrix);
    }
  }

  @override
  Future<String?> currentTermLabel(AcademicSession session, Uri baseUrl) async {
    // ColdFusion 门户的学期字段需要登录后才知道，交给同步时解析。
    return null;
  }

  @override
  Future<bool> isSessionAlive(AcademicSession session, Uri baseUrl) async {
    try {
      final res = await session.get(
        _portal(baseUrl.toString()),
        followRedirects: true,
      );
      if (res.url.host.contains('cas.')) return false;
      if (res.body.contains('name="password"')) return false;
      return res.body.contains('studentPortal') ||
          res.body.contains('acadmicManager');
    } catch (_) {
      return false;
    }
  }

  @override
  String get casService => CasServices.matrix;
  @override
  Future<FetchBundle> fetchAll(
    FetchContext ctx, {
    Semester? semester,
    SyncScope scope = SyncScope.full,
  }) async {
    final bundle = FetchBundle();
    final baseUrl = _root(ctx.account.baseUrl);
    final province = Provenance(
      sourceId: ctx.account.id,
      fetchedAt: DateTime.now(),
    );
    final semId = semester?.id ?? _guessSemesterId();

    ctx.report(0.1, '打开学生门户');
    final portal = await ctx.session.get(
      _portal(baseUrl),
      followRedirects: true,
    );
    if (portal.url.host.contains('cas.')) {
      throw FetchException(
        '老教务系统会话已失效，请重新同步以触发登录',
        kind: FetchErrorKind.forbidden,
      );
    }

    final portalDoc = parseHtml(portal.body);

    // 先把门户本身扫一遍（有些部署门户首页就带课表摘要）。
    final portalScan = GenericTableParser.scanPage(portalDoc, semId, province);
    _absorbScan(bundle, portalScan);

    // 再发现功能入口。
    final entries = _discoverEntries(portalDoc, portal.url);
    ctx.report(0.3, '发现 ${entries.length} 个功能入口');

    final wanted = entries.where((e) => e.relevant).toList();
    var processed = 0;
    for (final entry in wanted.take(8)) {
      processed++;
      ctx.report(
        0.3 + 0.6 * processed / wanted.length.clamp(1, 8),
        '读取 ${entry.label}',
      );
      try {
        final page = await ctx.session.get(entry.uri, followRedirects: true);
        if (!page.isOk) continue;
        if (page.url.host.contains('cas.')) continue;
        final scan = GenericTableParser.scanPage(
          parseHtml(page.body),
          semId,
          province,
        );
        _absorbScan(bundle, scan);
      } catch (e) {
        bundle.addWarning('${entry.label} 读取失败：$e');
      }
    }

    if (bundle.sessions.isEmpty &&
        bundle.grades.isEmpty &&
        bundle.exams.isEmpty) {
      bundle.addWarning('未从老教务系统中识别出可解析的数据表，可能该账号下本学期暂无数据');
    }

    bundle.semesters.addIf(semester == null, _guessSemester(semId));
    ctx.report(1.0, '完成');
    return bundle;
  }

  void _absorbScan(FetchBundle bundle, GenericScan scan) {
    bundle.courses.addAll(scan.courses);
    bundle.sessions.addAll(scan.sessions);
    bundle.grades.addAll(scan.grades);
    bundle.exams.addAll(scan.exams);
  }

  /// 从门户页面发现功能入口。
  List<_Entry> _discoverEntries(dom.Document doc, Uri base) {
    final out = <_Entry>[];
    final seen = <String>{};

    for (final a in doc.querySelectorAll('a')) {
      final href = a.attributes['href'];
      if (href == null) continue;
      final text = normalizeText(a.text);
      if (text.isEmpty) continue;
      final uri = base.resolve(href);
      if (uri.scheme != 'http' && uri.scheme != 'https') continue;
      if (uri.path.contains('logout') || href.startsWith('javascript')) {
        continue;
      }
      final key = uri.toString();
      if (!seen.add(key)) continue;

      final relevant = _isRelevant(text);
      if (!relevant) continue;
      out.add(_Entry(label: text, uri: uri, relevant: true));
    }

    // 去重：同一个 label 只保留第一个。
    final byLabel = <String, _Entry>{};
    for (final e in out) {
      byLabel.putIfAbsent(e.label, () => e);
    }
    return byLabel.values.toList();
  }

  bool _isRelevant(String text) {
    const keys = ['课表', '课程表', '成绩', '考试', '安排', '查询', '学生课表', '学期'];
    return keys.any(text.contains);
  }

  String _guessSemesterId() {
    final now = DateTime.now();
    final year = now.month >= 8 ? now.year : now.year - 1;
    final idx = now.month >= 8 ? 1 : 2;
    return '$year-${year + 1}-$idx';
  }

  Semester _guessSemester(String id) {
    final m = RegExp(r'(\d{4})-(\d{4})-(\d)').firstMatch(id);
    final year = m != null ? int.parse(m.group(1)!) : DateTime.now().year;
    final idx = m != null ? int.parse(m.group(3)!) : 1;
    final start = idx == 1 ? DateTime(year, 9, 1) : DateTime(year + 1, 2, 23);
    return Semester(
      id: id,
      name: '$year-${year + 1}学年${idx == 1 ? '第一' : '第二'}学期',
      startDate: start,
      totalWeeks: 20,
    );
  }
}

class _Entry {
  _Entry({required this.label, required this.uri, required this.relevant});
  final String label;
  final Uri uri;
  final bool relevant;
}

extension _ListExt<T> on List<T> {
  void addIf(bool condition, T value) {
    if (condition) add(value);
  }
}
