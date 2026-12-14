/// 正方新版教务管理系统（jwglxt）适配器。
///
/// 对应：西南科技大学「新教务系统 / 本研一体化管理平台」
/// 入口：http://jwxt.swust.edu.cn/xtgl/login_slogin.html
///
/// 该入口会 302 到统一身份认证 `cas.swust.edu.cn/authserver/login?service=...`，
/// 因此本适配器不再自行处理账号密码——登录由 [UnifiedAuthService] 统一完成，
/// 这里只负责在已建立的会话上抓取数据。
///
/// 实测协议（2026-12）：
///   * 登录页携带 `csrftoken`，服务端下发 `route` cookie；
///   * `GET /xtgl/login_getPublicKey.html` 返回 `{"modulus":"<base64>","exponent":"AQAB"}`；
///   * 密码需按 RSA PKCS#1 v1.5 加密后以 base64 提交到 `mm` 字段；
///   * 功能模块通过 `gnmkdm` 区分：课表 N2151、成绩 N305005、考试 N358105、学籍 N100801；
///   * 学期参数 `xnm`=学年起始年，`xqm`=3(秋) / 12(春) / 16(夏)。
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:html/dom.dart' as dom;

import '../auth/unified_auth.dart';
import '../debug/debug_recorder.dart';
import '../core/campus_time.dart';
import '../data/models.dart';
import '../net/session.dart';
import 'adapter.dart';
import 'parsers.dart';
import 'plan_pdf.dart';

class JwglxtAdapter implements AcademicAdapter {
  @override
  SourceKind get kind => SourceKind.jwglxt;

  @override
  Set<FetchCapability> get capabilities => {
    FetchCapability.timetable,
    FetchCapability.grades,
    FetchCapability.exams,
    FetchCapability.profile,
  };

  // 功能模块代码
  static const String _modTimetable = 'N2151';
  static const String _modExams = 'N358105';

  /// 部分部署把考试功能挂在 N105515 下，两个都试。
  static const String _modExamsAlt = 'N105515';
  static const String _modProfile = 'N100801';

  Uri _u(String base, String path) {
    final b = base.endsWith('/') ? base.substring(0, base.length - 1) : base;
    return Uri.parse('$b$path');
  }

  @override
  Future<DetectResult> detect(AcademicSession session, Uri baseUrl) async {
    final evidence = <String>[];
    try {
      final base = '${baseUrl.scheme}://${baseUrl.authority}';
      final res = await session.get(_u(base, '/xtgl/login_slogin.html'));
      final html = res.body;
      if (html.contains('jwglxt')) evidence.add('jwglxt');
      if (html.contains('zftal-ui')) evidence.add('zftal-ui');
      if (html.contains('login_slogin')) evidence.add('login_slogin');
      if (html.contains('ZFSOFT')) evidence.add('ZFSOFT');
      if (res.header('server').toLowerCase().contains('zfsoft')) {
        evidence.add('server:ZFSOFT');
      }

      return DetectResult(
        matched: evidence.isNotEmpty,
        kind: SourceKind.jwglxt,
        version: evidence.contains('zftal-ui') ? 'jwglxt v5' : 'jwglxt',
        evidence: evidence,
      );
    } catch (e) {
      return DetectResult.none(SourceKind.jwglxt);
    }
  }

  @override
  Future<String?> currentTermLabel(AcademicSession session, Uri baseUrl) async {
    final base = '${baseUrl.scheme}://${baseUrl.authority}';
    final res = await session.get(
      _u(base, '/kbcx/xskbcx_cxXsKb.html?gnmkdm=$_modTimetable'),
    );
    final term = _extractTerm(res.body);
    if (term == null) return null;
    final xnm = int.tryParse(term.$1);
    final xqm = int.tryParse(term.$2);
    if (xnm == null || xqm == null) return null;
    return '$xnm-${xnm + 1}-${_xqmToSemesterIndex(xqm)}';
  }

  @override
  Future<bool> isSessionAlive(AcademicSession session, Uri baseUrl) async {
    try {
      final base = '${baseUrl.scheme}://${baseUrl.authority}';
      final res = await session.get(_u(base, '/xtgl/index_initMenu.html'));
      if (res.statusCode == 302) return false;
      final body = res.body;
      // 未登录会被重定向回登录页。
      if (body.contains('login_slogin') || body.contains('用户登录')) return false;
      return body.contains('主控菜单') ||
          body.contains('gnmkdm') ||
          body.contains('xtgl');
    } catch (_) {
      return false;
    }
  }

  @override
  String get casService => CasServices.jwglxt;
  // ───────────────────────────────────────────────────────────
  // 数据抓取
  // ───────────────────────────────────────────────────────────

  @override
  Future<FetchBundle> fetchAll(
    FetchContext ctx, {
    Semester? semester,
    SyncScope scope = SyncScope.full,
  }) async {
    final bundle = FetchBundle();
    final base = ctx.account.baseUrl.replaceAll(RegExp(r'/+$'), '');
    final now = DateTime.now();

    ctx.report(0.1, '读取当前学期');
    final term = await _resolveTerm(ctx, base, semester);

    if (scope == SyncScope.grades) {
      ctx.report(0.5, '读取成绩');
      return _fetchGrades(ctx, base, term, now, semester);
    }
    if (scope == SyncScope.exams) {
      ctx.report(0.5, '读取本学期考试安排');
      return _fetchExams(ctx, base, term, now, semester, currentOnly: true);
    }
    if (scope == SyncScope.full) {
      // 校历：拿各学期的真实开学日。
      // 拿不到就退回 _guessSemester 的推算值，不影响主流程。
      ctx.report(0.15, '读取校历');
      final calendar = await _fetchCalendar(ctx, base, now);
      if (calendar.isNotEmpty) _calendar = calendar;

      // 学籍
      try {
        ctx.report(0.2, '读取学籍信息');
        final profile = await _fetchProfile(ctx, base, now);
        if (profile != null) {
          bundle.merge(FetchBundle(profile: profile));
        }
      } catch (e) {
        bundle.addWarning('学籍信息未取到：${_msg(e)}');
      }

      // 培养方案（学业情况）：拿全部课程与学分要求
      try {
        ctx.report(0.3, '读取培养方案');
        final plan = await _fetchPlan(ctx, base, bundle);
        bundle.planRequirements.addAll(plan.$1);
        bundle.planCourses.addAll(plan.$2);
      } catch (e) {
        bundle.pdfPlanIssue ??= bundle.pdfPlan == null
            ? '教务学业情况页面读取失败，请稍后全量同步'
            : null;
        bundle.addWarning('培养方案未取到：${_msg(e)}');
      }
    }
    // 课表：遍历所有可选学期，把历史课表也抓回来。
    //
    // 正方课表页的学年/学期是两个下拉，笛卡尔积就是全部可查学期。
    // 之前只抓当前学期，用户切到历史学期看到的是空白。
    try {
      ctx.report(0.4, '读取课表');
      // 课表接口只返回 JSON，页面里没有学年/学期下拉，
      // 所以按入学年份到当前年份枚举。
      //
      // 日常同步只取当前学期。
      final terms = scope == SyncScope.full
          ? _enumerateTerms(term, ctx, now)
          : [term];
      var done = 0;
      for (final t in terms) {
        done++;
        ctx.report(
          0.4 + 0.2 * done / terms.length,
          '读取课表 ${t.$1} 年第 ${_xqmToSemesterIndex(int.parse(t.$2))} 学期',
        );
        try {
          final tb = await _fetchTimetable(ctx, base, t, now, null);
          bundle.merge(tb);
        } catch (_) {
          if (t == term) bundle.addWarning('当前学期课表未取到，已保留本地记录');
        }
      }
    } catch (e) {
      bundle.addWarning('课表未取到：${_msg(e)}');
    }

    if (scope == SyncScope.full) {
      // 成绩
      try {
        ctx.report(0.65, '读取成绩');
        final g = await _fetchGrades(ctx, base, term, now, semester);
        bundle.merge(g);
      } catch (e) {
        bundle.addWarning('成绩未取到：${_msg(e)}');
      }
    }
    // 考试
    try {
      ctx.report(0.85, '读取考试安排');
      final ex = await _fetchExams(
        ctx,
        base,
        term,
        now,
        semester,
        currentOnly: scope != SyncScope.full,
      );
      bundle.merge(ex);
    } catch (e) {
      bundle.addWarning('考试安排未取到：${_msg(e)}');
    }

    ctx.report(1.0, '完成');
    return bundle;
  }

  String _msg(Object e) => e is FetchException ? e.message : e.toString();

  /// 抓取培养方案（学业情况）。
  ///
  /// ## 接口
  ///
  /// 主页面：`GET /xsxy/xsxyqk_cxXsxyqkIndex.html?gnmkdm=N105515`
  ///   返回学分要求树（HTML 片段，节点形如 `xfyqjd_id='202531105zx1wfx'`）
  ///
  /// 课程列表：`POST /xsxy/xsxyqk_cxJxzxjhxfyqKcxx.html?gnmkdm=N105515`
  ///   参数 `xfyqjd_id=<节点>&xh_id=<学号>`
  ///   返回该节点下全部课程的 JSON
  ///
  /// ## 为什么不用 GET
  ///
  /// 课程接口只接受 POST。参数里的 `xh_id` 是学号，
  /// 从学籍信息里取；取不到就退化为只抓主页面（拿不到课程明细）。
  Future<(List<PlanRequirement>, List<PlanCourse>)> _fetchPlan(
    FetchContext ctx,
    String base,
    FetchBundle bundle,
  ) async {
    final profile = bundle.profile;
    const mod = 'N105515';
    final reqs = <PlanRequirement>[];
    final courses = <PlanCourse>[];

    // ── 1. 主页面：拿学分要求树 ──
    final indexUri = Uri.parse(
      '$base/xsxy/xsxyqk_cxXsxyqkIndex.html'
      '?echarts=1&gnmkdm=$mod&layout=default',
    );
    final indexRes = await ctx.session.get(indexUri);
    final html = indexRes.body;
    ctx.report(0.31, '获取并解析培养方案 PDF');
    try {
      final pdf = await fetchPlanPdf(
        page: indexUri,
        html: html,
        profile: profile,
        menu: _u(base, '/xtgl/index_initMenu.html'),
        loadPage: (uri) async => (await ctx.session.get(uri)).body,
        download: (uri) => ctx.session.downloadPdf(uri, maxBytes: maxPlanBytes),
      );
      bundle.pdfPlan = pdf.plan;
      bundle.pdfPlanIssue = pdf.issue;
    } catch (_) {
      // 附件与学业情况表独立，附件获取异常时仍继续抓取学分要求。
      bundle.pdfPlanIssue = '教务培养方案页面读取失败，请稍后全量同步';
    }

    // 节点格式：
    //   xfyqjd_id='202531105zx1wfx' ... yxxf='14.0' yqzdxf='0' sftg='0'
    final nodeRe = RegExp(
      r"xfyqjd_id='([^']+)'[^>]*?>\s*<p[^>]*?yxxf='([^']*)'"
      r"[^>]*?yqzdxf='([^']*)'[^>]*?sftg='([^']*)'",
      multiLine: true,
    );
    final nodeIds = <String>[];
    for (final m in nodeRe.allMatches(html)) {
      final id = m.group(1)!;
      if (nodeIds.contains(id)) continue;
      nodeIds.add(id);
      reqs.add(
        PlanRequirement(
          id: id,
          name: _planNodeName(html, id),
          earnedCredit: double.tryParse(m.group(2) ?? ''),
          requiredCredit: double.tryParse(m.group(3) ?? ''),
          passed: m.group(4) == '1',
        ),
      );
    }

    debugPrint('[plan] 找到 ${reqs.length} 个学分要求节点');

    // ── 2. 逐个节点抓课程 ──
    // 学号：优先用学籍信息，拿不到就从个人设置接口取。
    //
    // `/xbsy/xbsy_cxGrxx.html` 返回当前登录用户的完整信息，
    // 其中的 `yhlybid` 就是学号——学籍信息抓取失败时靠它兜底。
    var xh = profile?.studentNo ?? '';
    if (xh.isEmpty) {
      try {
        final me = await ctx.session.get(
          Uri.parse(
            '$base/xbsy/xbsy_cxGrxx.html'
            '?_t=${DateTime.now().millisecondsSinceEpoch}',
          ),
        );
        if (me.statusCode == 200) {
          final m = RegExp(r'"yhlybid"\s*:\s*"([^"]+)"').firstMatch(me.body);
          if (m != null) xh = m.group(1)!;
        }
      } catch (e) {
        debugPrint('[plan] 取学号失败: $e');
      }
    }
    if (xh.isEmpty) {
      debugPrint('[plan] 没有学号，跳过课程明细');
      // 诊断：建议学期覆盖率。
      //
      // 这个数字应该接近「计划内课程数」——教务系统给每门计划内课
      // 都排了建议修读学期（任选课除外）。如果明显偏低，说明字段
      // 没取到，学分页会把大批课程堆进「未安排」。
      final withSuggested = courses
          .where((e) => e.suggestedSemester != null)
          .length;
      debugPrint('[plan] 建议学期覆盖 $withSuggested / ${courses.length} 门');
      if (withSuggested < courses.length ~/ 2) {
        debugPrint('[plan] ⚠ 覆盖率过低，检查 JYXDXNMC 字段或学号是否正确');
      }

      return (reqs, courses);
    }
    debugPrint('[plan] 学号 = $xh');

    // 只抓叶节点（带 wfx 后缀或特殊节点），父节点没有课程
    final leaves = nodeIds.where(
      (id) => id.endsWith('wfx') || id == 'qtkcxfyq' || id == 'cxcyqkxfyq',
    );

    for (final id in leaves) {
      try {
        final res = await ctx.session.postForm(
          Uri.parse('$base/xsxy/xsxyqk_cxJxzxjhxfyqKcxx.html?gnmkdm=$mod'),
          {'fromXh_id': '', 'xfyqjd_id': id, 'xh_id': xh},
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded;charset=UTF-8',
            'X-Requested-With': 'XMLHttpRequest',
            'Referer': indexUri.toString(),
          },
        );
        if (res.statusCode != 200) continue;
        final decoded = jsonDecode(res.body);
        if (decoded is! List) continue;

        for (final raw in decoded) {
          if (raw is! Map) continue;
          final j = raw.cast<String, dynamic>();
          courses.add(parsePlanCourse(j));
        }
        debugPrint('[plan] $id → ${decoded.length} 门课');
      } catch (e) {
        debugPrint('[plan] $id 失败: $e');
      }
    }

    debugPrint('[plan] 共 ${courses.length} 门课');
    return (reqs, courses);
  }

  /// 从主页面 HTML 里取节点名称（如「必修」「选修」「其他课程」）。
  String _planNodeName(String html, String id) {
    final idx = html.indexOf("xfyqjd_id='$id'");
    if (idx < 0) return id;
    final seg = html.substring(idx, (idx + 500).clamp(0, html.length));
    // 形如 data-content='必修' 或 >必修&nbsp;
    final m1 = RegExp(r"data-content='([^']+)'").firstMatch(seg);
    if (m1 != null) return m1.group(1)!;
    final m2 = RegExp(r">([\u4e00-\u9fa5]{2,8})&nbsp;").firstMatch(seg);
    if (m2 != null) return m2.group(1)!;
    return id;
  }

  /// 把接口返回的一条课程 JSON 转成 [PlanCourse]。
  /// "2025" → "2025-2026"。
  ///
  /// 教务系统里 `JYXDXNM` 只给了起始年，而学期标识要 "2025-2026"
  /// 这种跨年格式。学年起始年 n 对应的学年就是 n-(n+1)。
  static String? _expandAcademicYear(String? startYear) {
    if (startYear == null) return null;
    final y = int.tryParse(startYear);
    if (y == null || y < 2000 || y > 2100) return null;
    return '$y-${y + 1}';
  }

  /// 学期后缀是否合法（1 / 2 / 3）。
  ///
  /// `JYXDXQM` 是 "3"(秋) / "12"(春) / "16"(夏) 那套编码，
  /// 和 `JYXDXQMC` 的 "1"/"2"/"3" 不是一回事——混用会拼出
  /// "2025-2026-12" 这种非法学期。
  static bool _looksLikeSemesterSuffix(String s) =>
      s == '1' || s == '2' || s == '3';

  /// 解析一门培养方案课程。
  ///
  /// 标 `@visibleForTesting` 是为了能用真实接口 JSON 做回归测试——
  /// 之前「建议修读学期」字段丢失过，靠肉眼看不出来，必须有测试兜住。
  @visibleForTesting
  static PlanCourse parsePlanCourse(Map<String, dynamic> j) {
    String? str(String k) {
      final v = j[k];
      if (v == null) return null;
      final s = v.toString().trim();
      return s.isEmpty ? null : s;
    }

    double? num_(String k) {
      final v = str(k);
      return v == null ? null : double.tryParse(v);
    }

    // 实际修读学期：XNMC="2025-2026" + XQMMC="1" → "2025-2026-1"
    final xn = str('XNMC');
    final xq = str('XQMMC');
    final sem = (xn != null && xq != null) ? '$xn-$xq' : null;

    // 建议修读学期：JYXDXNMC + JYXDXQMC
    //
    // 注意用带 C 后缀的那组（JYXDXNMC="2025-2026"、JYXDXQMC="1"），
    // 不要用 JYXDXNM/JYXDXQM（那是 "2025" 和 "3"，3 表示秋季）。
    //
    // ## 为什么要多源兜底
    //
    // 实测发现：带 C 后缀的字段在某些响应里缺失（比如 POST 时
    // `xh_id` 为空，服务端返回精简结构）。而用户看到的直接后果是
    // 「85 门课全挤在未安排里」——其实教务系统给每门课都排了
    // 建议修读学期，除了任选课。
    //
    // 所以这里逐级降级：
    //   1. JYXDXNMC + JYXDXQMC（首选，"2025-2026" + "1"）
    //   2. CJXNMC + CJXQMC（成绩学年学期，通常与建议一致）
    //   3. JYXDXNM 推出的学年 + JYXDXQMC（"2025" → "2025-2026"）
    //   4. XNMC + JYXDXQMC（实际学年，作为最后兜底）
    final jxq = str('JYXDXQMC') ?? str('JYXDXQM');
    final jxn =
        str('JYXDXNMC') ??
        str('CJXNMC') ??
        _expandAcademicYear(str('JYXDXNM')) ??
        str('XNMC');
    // 只有「学年-学期」两段都齐了才算数。
    final suggested =
        (jxn != null && jxq != null && _looksLikeSemesterSuffix(jxq))
        ? '$jxn-$jxq'
        : null;

    return PlanCourse(
      courseName: str('KCMC') ?? '',
      courseCode: str('KCH'),
      credit: num_('XF'),
      planCredit: num_('JHXF'),
      courseType: str('KCXZMC'),
      category: str('KCLBMC'),
      status: str('XDZT'),
      score: num_('CJ'),
      scoreText: str('CJ'),
      semesterName: sem,
      suggestedSemester: suggested,
      inPlan: str('SFJHKC') == '是',
    );
  }

  /// 解析 (xnm, xqm)。
  Future<(String, String)> _resolveTerm(
    FetchContext ctx,
    String base,
    Semester? semester,
  ) async {
    if (semester != null) {
      final m = RegExp(r'(\d{4})-(\d{4})-(\d)').firstMatch(semester.id);
      if (m != null) {
        final year = int.parse(m.group(1)!);
        final idx = int.parse(m.group(3)!);
        return ('$year', '${_semesterIndexToXqm(idx)}');
      }
    }

    final res = await ctx.session.get(
      Uri.parse('$base/kbcx/xskbcx_cxXsKb.html?gnmkdm=$_modTimetable'),
    );
    final term = _extractTerm(res.body);
    if (term != null) return term;

    // 兜底：按当前日期推断。
    final now = DateTime.now();
    // 8 月之后算秋季学期。
    final year = now.month >= 8 ? now.year : now.year - 1;
    final xqm = now.month >= 8 ? '3' : '12';
    return ('$year', xqm);
  }

  /// 枚举要抓取的学年学期。
  ///
  /// 课表接口返回 JSON，页面里没有学年/学期下拉可读，所以自己算：
  /// 从入学年份（学号前两位推断，失败则用当前学年往前 4 年）
  /// 到当前学年，每年两个学期（xqm=3 秋、12 春）。
  ///
  /// 只抓「已经结束或正在进行」的学期，未来的学期抓了也是空。
  List<(String, String)> _enumerateTerms(
    (String, String) current,
    FetchContext ctx,
    DateTime now,
  ) {
    final currentYear = int.tryParse(current.$1) ?? now.year;
    final currentXqm = int.tryParse(current.$2) ?? 3;

    // 入学年份：从学号推断（西科大学号前 4 位是入学年）
    var startYear = currentYear - 3;
    final sid = ctx.account.id;
    final m = RegExp(r'^(\d{4})').firstMatch(sid);
    if (m != null) {
      final y = int.tryParse(m.group(1)!);
      if (y != null && y >= 2015 && y <= currentYear) startYear = y;
    }

    final out = <(String, String)>[];
    for (var y = currentYear; y >= startYear; y--) {
      // 秋季学期 xqm=3，春季学期 xqm=12
      if (y < currentYear) {
        out.add(('$y', '3'));
        out.add(('$y', '12'));
      } else {
        // 当前学年：先加已经开始的学期
        if (currentXqm == 12) out.add(('$y', '3'));
        out.add(('$y', '$currentXqm'));
      }
    }
    return out;
  }

  /// 读取页面上所有可选的学年学期组合。
  ///
  /// 正方课表页的 `xnm`（学年）与 `xqm`（学期）是两个 select，
  /// 各自列出全部选项。把它们做笛卡尔积就能得到所有可查学期，
  /// 从而一次同步把历史课表也抓回来。
  ///
  /// 返回按「学年降序、学期升序」排好，最近的学期排在最前。
  (String, String)? _extractTerm(String html) {
    final doc = parseHtml(html);
    final xnm = _selectedOption(doc, 'xnm');
    final xqm = _selectedOption(doc, 'xqm');
    if (xnm != null && xqm != null) return (xnm, xqm);

    // 有些版本把学期写在 hidden input 里。
    final hxnm = doc.querySelector('input#xnm')?.attributes['value'];
    final hxqm = doc.querySelector('input#xqm')?.attributes['value'];
    if (hxnm != null && hxqm != null && hxnm.isNotEmpty) return (hxnm, hxqm);
    return null;
  }

  String? _selectedOption(dom.Document doc, String selectId) {
    final select =
        doc.querySelector('select#$selectId') ??
        doc.querySelector('select[name="$selectId"]');
    if (select == null) return null;
    for (final opt in select.querySelectorAll('option')) {
      if (opt.attributes.containsKey('selected')) {
        return opt.attributes['value'];
      }
    }
    // 没有 selected 时取第一项。
    final first = select.querySelector('option');
    return first?.attributes['value'];
  }

  int _xqmToSemesterIndex(int xqm) {
    if (xqm == 3) return 1;
    if (xqm == 12) return 2;
    if (xqm == 16) return 3;
    return xqm <= 3 ? 1 : 2;
  }

  int _semesterIndexToXqm(int idx) {
    if (idx == 1) return 3;
    if (idx == 2) return 12;
    return 16;
  }

  Future<StudentProfile?> _fetchProfile(
    FetchContext ctx,
    String base,
    DateTime now,
  ) async {
    final res = await ctx.session.get(
      Uri.parse('$base/xsxxxggl/xsgrxxwh_cxXsgrxx.html?gnmkdm=$_modProfile'),
    );
    if (!res.isOk) return null;
    final doc = parseHtml(res.body);

    String? pick(List<String> names) {
      for (final n in names) {
        final el =
            doc.querySelector('#$n') ?? doc.querySelector('input[name="$n"]');
        if (el != null) {
          final v = el.attributes['value'] ?? el.text.trim();
          if (v.isNotEmpty && v != 'null') return normalizeText(v);
        }
      }
      return null;
    }

    final profile = StudentProfile(
      studentNo: pick(['xh_id', 'xh']),
      name: pick(['xm']),
      college: pick(['dwmc', 'jg_id']),
      major: pick(['zymc', 'zy_id']),
      className: pick(['bjmc', 'bj_id']),
      grade: pick(['nj', 'dqxnd']),
      education: pick(['pycc', 'xz']),
      updatedAt: now,
      sourceId: ctx.account.id,
    );
    return profile.isEmpty ? null : profile;
  }

  Future<FetchBundle> _fetchTimetable(
    FetchContext ctx,
    String base,
    (String, String) term,
    DateTime now,
    Semester? semester,
  ) async {
    final uri = Uri.parse(
      '$base/kbcx/xskbcx_cxXsKb.html?gnmkdm=$_modTimetable',
    );
    final res = await ctx.session.postForm(
      uri,
      {'xnm': term.$1, 'xqm': term.$2, 'kzlx': 'ck'},
      headers: {'Referer': uri.toString()},
    );

    if (!res.isOk) {
      throw FetchException(
        '课表接口返回 HTTP ${res.statusCode}',
        kind: FetchErrorKind.server,
      );
    }

    final semId =
        semester?.id ??
        '${term.$1}-${int.parse(term.$1) + 1}-${_xqmToSemesterIndex(int.parse(term.$2))}';
    final province = Provenance(sourceId: ctx.account.id, fetchedAt: now);

    // 优先按 JSON 解析（部分部署返回结构化数据）。
    final json = res.json;
    if (json is Map && json['kbList'] is List) {
      return _timetableFromJson(
        Map<String, dynamic>.from(json),
        semId,
        province,
        now,
      );
    }
    return _timetableFromHtml(res.body, semId, province);
  }

  /// JSON 结构：{"kbList":[{"kcmc":"课程","xm":"教师","xqjmc":"地点","jc":"1-2","zcd":"1-16周","xqj":"1"}], ...}
  FetchBundle _timetableFromJson(
    Map<String, dynamic> json,
    String semesterId,
    Provenance province,
    DateTime now,
  ) {
    final courses = <String, Course>{};
    final sessions = <CourseSession>[];

    for (final item in (json['kbList'] as List)) {
      if (item is! Map) continue;
      final name = normalizeText((item['kcmc'] ?? '').toString());
      if (name.isEmpty) continue;
      final teacher = normalizeText((item['xm'] ?? '').toString());
      // cdmc 才是场地名称（如「东2406」）；xqjmc 是「星期一」这种星期名，容易取错。
      final location = normalizeText(
        (item['cdmc'] ?? item['cdmc_id'] ?? '').toString(),
      );
      final slotText = (item['jc'] ?? item['jcs'] ?? '').toString();
      final weekText = (item['zcd'] ?? '').toString();
      final weekdayRaw = (item['xqj'] ?? '').toString();

      final weekday = int.tryParse(
        weekdayRaw.replaceAll(RegExp(r'[^0-9]'), ''),
      );
      final slots = parseSlots(slotText);
      if (weekday == null || weekday < 1 || weekday > 7 || slots == null) {
        continue;
      }

      final weeks = parseWeeks(weekText);
      final courseId = 'jw-${stableId([semesterId, name, teacher])}';
      courses[courseId] = Course(
        id: courseId,
        semesterId: semesterId,
        name: name,
        teacher: teacher.isEmpty ? null : teacher,
        credit: parseDouble(item['xf']),
        hours: parseInt(item['zhxs']),
        courseType: (item['kcxzmc'] ?? '').toString().isEmpty
            ? null
            : item['kcxzmc'].toString(),
        provenance: province,
      );

      sessions.add(
        CourseSession(
          id: 'jws-${stableId([courseId, '$weekday', '${slots.$1}', '${slots.$2}', WeekCodec.encode(weeks)])}',
          courseId: courseId,
          semesterId: semesterId,
          weekday: weekday,
          startSlot: slots.$1,
          endSlot: slots.$2,
          weeks: weeks.isEmpty ? {1} : weeks,
          location: location.isEmpty ? null : location,
          teacher: teacher.isEmpty ? null : teacher,
          provenance: province,
        ),
      );
    }

    if (sessions.isEmpty) {
      throw FetchException('课表数据为空，可能是新学期尚未排课', kind: FetchErrorKind.layout);
    }

    // 课表 JSON 顶层的 xsxx 就是学籍信息，顺手回填，省得再单独请求一次。
    StudentProfile? profile;
    final xsxx = json['xsxx'];
    if (xsxx is Map) {
      String? pick(String key) {
        final v = xsxx[key]?.toString().trim();
        return (v == null || v.isEmpty || v == 'null') ? null : v;
      }

      final p = StudentProfile(
        studentNo: pick('XH'),
        name: pick('XM'),
        className: pick('BJMC'),
        major: pick('ZYMC'),
        grade: pick('NJDM_ID'),
        updatedAt: now,
        sourceId: province.sourceId,
      );
      if (!p.isEmpty) profile = p;
    }

    // 只有真的抓到课表数据时才登记这个学期。
    //
    // 否则枚举出来的「入学前学年」也会凭空出现在学期下拉里，
    // 点进去是空的——学生根本没入学，不该有那个学期。
    final hasData = courses.isNotEmpty || sessions.isNotEmpty;
    return FetchBundle(
      semesters: hasData ? [_guessSemester(semesterId, now)] : const [],
      courses: courses.values.toList(),
      sessions: sessions,
      profile: profile,
    );
  }

  /// 从 `#kbtable` 网格解析。
  FetchBundle _timetableFromHtml(
    String html,
    String semesterId,
    Provenance province,
  ) {
    final doc = parseHtml(html);
    final kbtable =
        doc.querySelector('#kbtable') ??
        doc.querySelector('.Nsb_r_list') ??
        doc.querySelector('table#kbtable');

    if (kbtable == null) {
      // 有些版本返回 #kblist 列表而非网格。
      final list = doc.querySelector('#kblist');
      if (list != null) {
        return _timetableFromList(doc, semesterId, province);
      }
      throw FetchException(
        '未找到课表表格（#kbtable），页面结构可能已变化',
        kind: FetchErrorKind.layout,
      );
    }

    final courses = <String, Course>{};
    final sessions = <CourseSession>[];

    final rows = kbtable.querySelectorAll('tr');
    // 记录每列被 rowspan 占用的剩余行数。
    final pending = <int, int>{};
    // 记录列对应的星期：表头第 2 列起依次为 周一..周日。
    var weekdayColumns = <int, int>{};

    for (var r = 0; r < rows.length; r++) {
      final tr = rows[r];
      final cells = tr.children
          .where((e) => e.localName == 'td' || e.localName == 'th')
          .toList();
      if (cells.isEmpty) continue;

      // 表头行：识别"星期一"等。
      final joined = normalizeText(tr.text);
      if (joined.contains('星期一') || joined.contains('周一')) {
        var col = 0;
        for (final c in cells) {
          final t = normalizeText(c.text);
          final wd = _weekdayFromText(t);
          if (wd != null) weekdayColumns[col] = wd;
          col += (int.tryParse(c.attributes['colspan'] ?? '1') ?? 1);
        }
        continue;
      }
      if (weekdayColumns.isEmpty) {
        // 默认：第 1 列是节次，第 2..8 列是周一到周日。
        for (var i = 0; i < 7; i++) {
          weekdayColumns[i + 1] = i + 1;
        }
      }

      var col = 0;
      String? slotLabel;
      var rowStartSlot = 0;

      for (final cell in cells) {
        // 跳过被上方 rowspan 占据的列。
        while (pending.containsKey(col) && pending[col]! > 0) {
          col++;
        }

        final text = normalizeText(cell.text);
        final isFirstColumn = col == 0;

        if (isFirstColumn) {
          slotLabel = text;
          final parsed = parseSlots(text);
          rowStartSlot = parsed?.$1 ?? (r + 1);
          col += int.tryParse(cell.attributes['colspan'] ?? '1') ?? 1;
          continue;
        }

        final rowspan = int.tryParse(cell.attributes['rowspan'] ?? '1') ?? 1;
        final colspan = int.tryParse(cell.attributes['colspan'] ?? '1') ?? 1;

        // 该格占用的节次范围：从当前行起始节次，跨 rowspan 行。
        int startSlot;
        int endSlot;
        final slotSpan = parseSlots(slotLabel ?? '');
        if (rowspan <= 1) {
          startSlot = rowStartSlot;
          endSlot = slotSpan?.$2 ?? rowStartSlot;
        } else {
          startSlot = rowStartSlot;
          // 取下一行（第 r+rowspan 行）的起始节次 - 1 作为结束。
          endSlot = startSlot + rowspan - 1;
          final nextRowStart = _rowStartSlot(rows, r + rowspan);
          if (nextRowStart != null && nextRowStart > startSlot) {
            endSlot = nextRowStart - 1;
          } else if (slotSpan != null && slotSpan.$2 > slotSpan.$1) {
            endSlot = math.max(endSlot, slotSpan.$2 + rowspan - 1);
          }
        }

        final weekday = weekdayColumns[col];
        if (weekday != null && text.isNotEmpty) {
          _harvestCell(
            cell,
            text,
            weekday,
            startSlot,
            endSlot,
            semesterId,
            province,
            courses,
            sessions,
          );
        }

        for (var i = 0; i < colspan; i++) {
          if (rowspan > 1) pending[col + i] = rowspan - 1;
        }
        col += colspan;
      }

      // 递减 pending。
      for (final k in pending.keys.toList()) {
        final v = pending[k]! - 1;
        if (v <= 0) {
          pending.remove(k);
        } else {
          pending[k] = v;
        }
      }
    }

    if (sessions.isEmpty) {
      throw FetchException('课表为空或全部解析失败', kind: FetchErrorKind.layout);
    }

    return FetchBundle(
      semesters: [_guessSemester(semesterId, DateTime.now())],
      courses: courses.values.toList(),
      sessions: sessions,
    );
  }

  int? _rowStartSlot(List<dom.Element> rows, int index) {
    if (index < 0 || index >= rows.length) return null;
    final cells = rows[index].children
        .where((e) => e.localName == 'td' || e.localName == 'th')
        .toList();
    if (cells.isEmpty) return null;
    return parseSlots(normalizeText(cells.first.text))?.$1;
  }

  void _harvestCell(
    dom.Element cell,
    String text,
    int weekday,
    int startSlot,
    int endSlot,
    String semesterId,
    Provenance province,
    Map<String, Course> courses,
    List<CourseSession> sessions,
  ) {
    // 一个格子里可能塞了多门课（同一时段不同周次）。
    final blocks = cell.querySelectorAll('.kbcontent, .kbcontent1, div');
    final targets = blocks.isNotEmpty ? blocks : [cell];

    for (final block in targets) {
      final parsed = parseCourseCell(block);
      if (parsed == null) continue;
      // 跳过明显是容器的父节点重复内容。
      if (block != cell && parsed.courseName == normalizeText(cell.text)) {
        continue;
      }

      final courseId =
          'jw-${stableId([semesterId, parsed.courseName, parsed.teacher ?? ''])}';
      courses.putIfAbsent(
        courseId,
        () => Course(
          id: courseId,
          semesterId: semesterId,
          name: parsed.courseName,
          teacher: parsed.teacher,
          provenance: province,
        ),
      );

      final weeks = parsed.weeks ?? <int>{};
      sessions.add(
        CourseSession(
          id: 'jws-${stableId([courseId, '$weekday', '$startSlot', '$endSlot', WeekCodec.encode(weeks)])}',
          courseId: courseId,
          semesterId: semesterId,
          weekday: weekday,
          startSlot: startSlot,
          endSlot: endSlot,
          weeks: weeks.isEmpty ? {1} : weeks,
          location: parsed.location,
          teacher: parsed.teacher,
          provenance: province,
        ),
      );
    }
  }

  FetchBundle _timetableFromList(
    dom.Document doc,
    String semesterId,
    Provenance province,
  ) {
    final courses = <String, Course>{};
    final sessions = <CourseSession>[];

    for (final table in HtmlTable.parseAll(doc)) {
      final headIdx = table.indexOfRowContaining('课程');
      if (headIdx < 0) continue;
      final head = table.rows[headIdx].map((e) => e ?? '').toList();

      int colOf(String key) => head.indexWhere((h) => h.contains(key));

      final cName = colOf('课程');
      final cTeacher = colOf('教师');
      final cLoc = colOf('地点');
      final cSlot = colOf('节次');
      final cWeek = colOf('周次');
      final cDay = colOf('星期');
      if (cName < 0 || cDay < 0) continue;

      for (var r = headIdx + 1; r < table.rowCount; r++) {
        final row = table.rows[r];
        String? cell(int i) => (i >= 0 && i < row.length) ? row[i] : null;

        final name = normalizeText(cell(cName) ?? '');
        if (name.isEmpty || name == '课程名称') continue;
        final weekday = _weekdayFromText(cell(cDay) ?? '');
        final slots = parseSlots(cell(cSlot) ?? '');
        if (weekday == null || slots == null) continue;

        final teacher = cell(cTeacher);
        final courseId = 'jw-${stableId([semesterId, name, teacher ?? ''])}';
        courses.putIfAbsent(
          courseId,
          () => Course(
            id: courseId,
            semesterId: semesterId,
            name: name,
            teacher: teacher,
            provenance: province,
          ),
        );
        final weeks = parseWeeks(cell(cWeek) ?? '');
        sessions.add(
          CourseSession(
            id: 'jws-${stableId([courseId, '$weekday', '${slots.$1}', '${slots.$2}', WeekCodec.encode(weeks)])}',
            courseId: courseId,
            semesterId: semesterId,
            weekday: weekday,
            startSlot: slots.$1,
            endSlot: slots.$2,
            weeks: weeks.isEmpty ? {1} : weeks,
            location: cell(cLoc),
            teacher: teacher,
            provenance: province,
          ),
        );
      }
    }

    if (sessions.isEmpty) {
      throw FetchException('课表列表为空', kind: FetchErrorKind.layout);
    }
    return FetchBundle(
      semesters: [_guessSemester(semesterId, DateTime.now())],
      courses: courses.values.toList(),
      sessions: sessions,
    );
  }

  int? _weekdayFromText(String text) {
    final t = text.replaceAll(' ', '');
    const map = {
      '一': 1,
      '二': 2,
      '三': 3,
      '四': 4,
      '五': 5,
      '六': 6,
      '日': 7,
      '天': 7,
    };
    for (final e in map.entries) {
      if (t.contains('星期${e.key}') || t.contains('周${e.key}')) return e.value;
    }
    for (final e in map.entries) {
      if (t == e.key) return e.value;
    }
    return null;
  }

  /// 成绩查询。
  ///
  /// **每次都查全量历史**（`xnm`/`xqm` 留空），不按学期筛：
  ///
  /// * 新学期刚开始时按学期查必然是空列表，会把历史成绩整个漏掉；
  /// * 成绩可能被老师改动，每次全量覆盖才能和服务端保持一致；
  /// * 一次请求就能拿回全部记录，代价只有几 KB。
  ///
  /// 接口要点（实测）：必须带 `doType=query`，否则请求落到不存在的静态页返回 404。
  Future<FetchBundle> _fetchGrades(
    FetchContext ctx,
    String base,
    (String, String) term,
    DateTime now,
    Semester? semester,
  ) async {
    final fallbackSemId =
        semester?.id ??
        '${term.$1}-${int.parse(term.$1) + 1}-${_xqmToSemesterIndex(int.parse(term.$2))}';
    final province = Provenance(sourceId: ctx.account.id, fetchedAt: now);

    final uri = Uri.parse(
      '$base/cjcx/cjcx_cxXsgrcj.html?doType=query&gnmkdm=N305005',
    );
    final res = await ctx.session.postForm(
      uri,
      {
        'xnm': '',
        'xqm': '',
        'kcbj': '0',
        '_search': 'false',
        'nd': '${DateTime.now().millisecondsSinceEpoch}',
        'queryModel.showCount': '300',
        'queryModel.currentPage': '1',
        'queryModel.sortName': '',
        'queryModel.sortOrder': 'asc',
      },
      headers: {
        'Referer': '$base/cjcx/cjcx_cxXsgrcj.html?gnmkdm=N305005',
        'X-Requested-With': 'XMLHttpRequest',
        'Accept': 'application/json, text/javascript, */*; q=0.01',
      },
    );

    if (!res.isOk) {
      final expired = res.statusCode == 302;
      await DebugRecorder.recordJson('grade-probe', {
        'url': uri.toString(),
        'status': res.statusCode,
        'location': res.headers['location'],
        'note': expired ? '会话已失效（被跳转到登录页）' : '非 2xx',
      });
      throw FetchException(
        expired ? '成绩查询被跳转到登录页，登录状态已失效' : '成绩接口返回 HTTP ${res.statusCode}',
        kind: expired ? FetchErrorKind.auth : FetchErrorKind.server,
      );
    }

    final grades = <GradeRecord>[];
    final rawCount = <String, Object?>{};
    final json = res.json;

    if (json is Map && json['items'] is List) {
      rawCount['totalResult'] = json['totalResult'];
      rawCount['itemCount'] = (json['items'] as List).length;
      for (final item in json['items'] as List) {
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        // 每条成绩自带学年学期，按它归到对应学期；缺字段时退回当前学期。
        final itemSem = _semesterIdFromGrade(m) ?? fallbackSemId;
        final g = _gradeFromMap(m, itemSem, province);
        if (g != null) grades.add(g);
      }
    } else {
      rawCount['note'] = '返回不是预期 JSON';
      rawCount['head'] = res.body.length > 400
          ? res.body.substring(0, 400)
          : res.body;
    }

    // 兜底：老版 HTML 表格。
    if (grades.isEmpty) {
      final doc = parseHtml(res.body);
      for (final table in HtmlTable.parseAll(doc)) {
        final headIdx = table.indexOfRowContaining('课程名称');
        if (headIdx < 0) continue;
        final head = table.rows[headIdx].map((e) => e ?? '').toList();
        int colOf(List<String> keys) {
          for (final k in keys) {
            final i = head.indexWhere((h) => h.contains(k));
            if (i >= 0) return i;
          }
          return -1;
        }

        final cName = colOf(['课程名称', '课程名']);
        final cScore = colOf(['成绩', '总成绩']);
        final cCredit = colOf(['学分']);
        final cPoint = colOf(['绩点']);
        final cCode = colOf(['课程代码', '课程号', '课程编号']);
        final cType = colOf(['课程性质', '课程属性']);
        final cTerm = colOf(['学期', '学年学期']);
        if (cName < 0) continue;

        for (var r = headIdx + 1; r < table.rows.length; r++) {
          final row = table.rows[r];
          final name = normalizeText((row[cName] ?? '').toString());
          if (name.isEmpty || name.contains('合计')) continue;
          final scoreText = normalizeText(
            (cScore >= 0 ? row[cScore] : '') ?? '',
          );
          final termText = cTerm >= 0
              ? normalizeText((row[cTerm] ?? '').toString())
              : '';
          final semId = _semesterIdFromText(termText) ?? fallbackSemId;
          grades.add(
            GradeRecord(
              id: 'jg-${stableId([semId, name])}',
              semesterId: semId,
              courseName: name,
              courseCode: cCode >= 0
                  ? normalizeText((row[cCode] ?? '').toString())
                  : '',
              credit: cCredit >= 0
                  ? parseDouble(normalizeText((row[cCredit] ?? '').toString()))
                  : null,
              score: parseDouble(scoreText),
              scoreText: scoreText,
              gradePoint: cPoint >= 0
                  ? parseDouble(normalizeText((row[cPoint] ?? '').toString()))
                  : null,
              courseType: cType >= 0
                  ? normalizeText((row[cType] ?? '').toString())
                  : '',
              provenance: province,
            ),
          );
        }
      }
    }

    rawCount['parsed'] = grades.length;
    await DebugRecorder.recordJson('grade-probe', {
      'url': uri.toString(),
      'status': res.statusCode,
      'contentType': res.headers['content-type'],
      ...rawCount,
      'semesters': grades.map((g) => g.semesterId).toSet().toList(),
    });

    if (grades.isEmpty) {
      if (json is Map &&
          json['items'] is List &&
          (json['items'] as List).isEmpty) {
        return FetchBundle(confirmedEmpty: true);
      }
      throw FetchException('未识别成绩数据', kind: FetchErrorKind.layout);
    }

    final semIds = grades.map((g) => g.semesterId).toSet();
    return FetchBundle(
      semesters: semIds.map((id) => _guessSemester(id, now)).toList(),
      grades: grades,
    );
  }

  /// 从一条成绩记录里反推学年学期，拼成内部的 semesterId。
  String? _semesterIdFromGrade(Map<String, dynamic> m) {
    final xnm = (m['xnm'] ?? '').toString().trim();
    final xqm = (m['xqm'] ?? '').toString().trim();
    final year = int.tryParse(xnm);
    if (year == null) return null;
    final q = int.tryParse(xqm);
    return '$year-${year + 1}-${_xqmToSemesterIndex(q ?? 3)}';
  }

  /// 从「2025-2026学年第一学期」这类文本反推 semesterId。
  String? _semesterIdFromText(String text) {
    if (text.isEmpty) return null;
    final m = RegExp(r'(20\d{2})').firstMatch(text);
    if (m == null) return null;
    final year = int.parse(m.group(1)!);
    final idx = text.contains('第一') || text.contains('秋')
        ? 1
        : (text.contains('第二') || text.contains('春') ? 2 : 1);
    return '$year-${year + 1}-$idx';
  }

  GradeRecord? _gradeFromMap(
    Map<String, dynamic> m,
    String semId,
    Provenance province,
  ) {
    final name = normalizeText((m['kcmc'] ?? m['courseName'] ?? '').toString());
    if (name.isEmpty) return null;
    final scoreText = normalizeText((m['cj'] ?? m['score'] ?? '').toString());
    return GradeRecord(
      id: 'jg-${stableId([semId, name])}',
      semesterId: semId,
      courseName: name,
      courseCode: (m['kch'] ?? m['kch_id'] ?? '').toString(),
      credit: parseDouble(m['xf'] ?? m['credit']),
      score: parseDouble(scoreText),
      scoreText: scoreText,
      gradePoint: parseDouble(m['jd'] ?? m['gradePoint']),
      courseType: (m['kcxzmc'] ?? m['courseType'] ?? '').toString(),
      nature: (m['kcbj'] ?? '').toString(),
      examType: (m['khfsmc'] ?? '').toString(),
      provenance: province,
    );
  }

  /// 考试查询。
  ///
  /// 和成绩接口同一套路：**必须带 `doType=query`**，否则落到不存在的静态页。
  /// 同样是全量查询（`xnm`/`xqm` 留空），一次拿回所有学期的考试安排。
  Future<FetchBundle> _fetchExams(
    FetchContext ctx,
    String base,
    (String, String) term,
    DateTime now,
    Semester? semester, {
    required bool currentOnly,
  }) async {
    final fallbackSemId =
        semester?.id ??
        '${term.$1}-${int.parse(term.$1) + 1}-${_xqmToSemesterIndex(int.parse(term.$2))}';
    final province = Provenance(sourceId: ctx.account.id, fetchedAt: now);

    // 考试接口不接受空学年学期（会返回 901 空响应），所以先按当前学期查；
    // 拿不到再退到「上学期」——开学初的考试安排常常挂在上一个学期。
    //
    // 模块号在不同部署下不一致（N358105 / N105515），两个都试一遍。
    final attempts = <(String, String)>[
      (term.$1, term.$2),
      if (!currentOnly) (term.$1, term.$2 == '3' ? '12' : '3'),
    ];
    final mods = [_modExams, _modExamsAlt];

    HttpResult? res;
    final tried = <String>[];
    for (final mod in mods) {
      final uri = Uri.parse(
        '$base/kwgl/kscx_cxXsksxxIndex.html?doType=query&gnmkdm=$mod',
      );
      for (final t in attempts) {
        final r = await ctx.session.postForm(
          uri,
          {
            'xnm': t.$1,
            'xqm': t.$2,
            '_search': 'false',
            'nd': '${DateTime.now().millisecondsSinceEpoch}',
            'queryModel.showCount': '300',
            'queryModel.currentPage': '1',
            'queryModel.sortName': '',
            'queryModel.sortOrder': 'asc',
          },
          headers: {
            'Referer': '$base/kwgl/kscx_cxXsksxxIndex.html?gnmkdm=$mod',
            'X-Requested-With': 'XMLHttpRequest',
            'Accept': 'application/json, text/javascript, */*; q=0.01',
          },
        );
        tried.add('$mod ${t.$1}/${t.$2} → HTTP ${r.statusCode}');
        if (r.isOk) {
          res = r;
          break;
        }
      }
      if (res != null) break;
    }
    final uri = Uri.parse(
      '$base/kwgl/kscx_cxXsksxxIndex.html?doctype=query&gnmkdm=$_modExams',
    );

    if (res == null) {
      final last = tried.isEmpty ? '' : tried.last;
      await DebugRecorder.recordJson('exam-probe', {
        'url': uri.toString(),
        'attempts': tried,
        'note': '全部学期组合都失败（901 通常表示参数不被接受或需重新认证）',
      });
      throw FetchException('考试查询失败（$last）', kind: FetchErrorKind.server);
    }
    if (!res.isOk) {
      final expired = res.statusCode == 302;
      await DebugRecorder.recordJson('exam-probe', {
        'url': uri.toString(),
        'status': res.statusCode,
        'location': res.headers['location'],
        'note': expired ? '会话已失效' : '非 2xx',
      });
      throw FetchException(
        expired ? '考试查询被跳转到登录页，登录状态已失效' : '考试接口返回 HTTP ${res.statusCode}',
        kind: expired ? FetchErrorKind.auth : FetchErrorKind.server,
      );
    }

    final exams = <ExamRecord>[];
    final report = <String, Object?>{};
    final json = res.json;

    // 优先 JSON（正方新版接口）。
    if (json is Map && json['items'] is List) {
      report['totalResult'] = json['totalResult'];
      report['itemCount'] = (json['items'] as List).length;
      for (final item in json['items'] as List) {
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        final name = normalizeText(
          (m['kcmc'] ?? m['courseName'] ?? '').toString(),
        );
        if (name.isEmpty) continue;

        final itemSem = _semesterIdFromGrade(m) ?? fallbackSemId;
        // 考试时间可能是分开的字段，也可能拼在一个字段里（本校是
        // 「第14周周7(2026-12-06) 16:00-17:40」这种混合格式）。
        final dateText = _pickText(m, ['kssj', 'ksrq', 'examTime']) ?? '';
        final combined = dateText;
        final parsed = _splitExamTime(combined);

        exams.add(
          ExamRecord(
            id: 'je-${stableId([itemSem, name, combined])}',
            semesterId: itemSem,
            courseName: name,
            examDate: parsed.$1,
            startTime: parsed.$2,
            endTime: parsed.$3,
            location: _pickText(m, ['cdmc', 'ksdd', 'kscd', 'examPlace']),
            seatNo: _pickText(m, ['zwh', 'seatNo', 'seat']),
            examType: _pickText(m, ['ksfsmc', 'ksfs', 'examType', 'khfsmc']),
            provenance: province,
          ),
        );
      }
    }

    // 兜底：老版 HTML 表格。
    if (exams.isEmpty) {
      final doc = parseHtml(res.body);
      for (final table in HtmlTable.parseAll(doc)) {
        final headIdx = table.indexOfRowContaining('课程');
        if (headIdx < 0) continue;
        final head = table.rows[headIdx].map((e) => e ?? '').toList();
        int colOf(List<String> keys) {
          for (final k in keys) {
            final i = head.indexWhere((h) => h.contains(k));
            if (i >= 0) return i;
          }
          return -1;
        }

        final cName = colOf(['课程名称', '课程']);
        final cTime = colOf(['考试时间', '时间']);
        final cLoc = colOf(['考试地点', '地点', '考场']);
        final cSeat = colOf(['座位号', '座位']);
        final cType = colOf(['考试形式', '考核方式', '考试方式']);
        final cTerm = colOf(['学期', '学年学期']);
        if (cName < 0) continue;

        for (var r = headIdx + 1; r < table.rowCount; r++) {
          final row = table.rows[r];
          String? cell(int i) => (i >= 0 && i < row.length) ? row[i] : null;
          final name = normalizeText(cell(cName) ?? '');
          if (name.isEmpty || name.contains('课程')) continue;

          final timeText = normalizeText(cell(cTime) ?? '');
          final parsed = _splitExamTime(timeText);
          final semId =
              _semesterIdFromText(normalizeText(cell(cTerm) ?? '')) ??
              fallbackSemId;
          exams.add(
            ExamRecord(
              id: 'je-${stableId([semId, name, timeText])}',
              semesterId: semId,
              courseName: name,
              examDate: parsed.$1,
              startTime: parsed.$2,
              endTime: parsed.$3,
              location: cell(cLoc),
              seatNo: cell(cSeat),
              examType: cell(cType),
              provenance: province,
            ),
          );
        }
        if (exams.isNotEmpty) break;
      }
    }

    report['parsed'] = exams.length;
    if (exams.isEmpty) {
      report['head'] = res.body.length > 400
          ? res.body.substring(0, 400)
          : res.body;
    }
    await DebugRecorder.recordJson('exam-probe', {
      'url': uri.toString(),
      'status': res.statusCode,
      'contentType': res.headers['content-type'],
      ...report,
    });

    if (exams.isEmpty) {
      if (json is Map &&
          json['items'] is List &&
          (json['items'] as List).isEmpty) {
        return FetchBundle(confirmedEmpty: true);
      }
      throw FetchException('未识别考试数据', kind: FetchErrorKind.layout);
    }

    final semIds = exams.map((e) => e.semesterId).toSet();
    return FetchBundle(
      semesters: semIds.map((id) => _guessSemester(id, now)).toList(),
      exams: exams,
    );
  }

  /// 从一组候选键里取第一个非空文本。
  /// 教务系统用这些字面量表示「还没公布」，要当成空值处理。
  static const Set<String> _placeholderTexts = {
    '未放开不可查',
    '未安排',
    '暂无',
    '待定',
    '时间待定',
    'null',
    '-',
  };

  String? _pickText(Map<String, dynamic> m, List<String> keys) {
    for (final k in keys) {
      final raw = m[k]?.toString().trim();
      if (raw == null || raw.isEmpty) continue;
      final v = normalizeText(raw);
      if (_placeholderTexts.contains(v)) continue;
      return v;
    }
    return null;
  }

  /// 解析 "2026-01-12 08:00~09:40" / "2026/1/12 14:00-15:40"。
  (DateTime?, String?, String?) _splitExamTime(String text) {
    if (text.isEmpty) return (null, null, null);
    final t = text
        .replaceAll('年', '-')
        .replaceAll('月', '-')
        .replaceAll('日', ' ')
        .trim();
    final m = RegExp(r'(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})').firstMatch(t);
    DateTime? date;
    if (m != null) {
      date = DateTime(
        int.parse(m.group(1)!),
        int.parse(m.group(2)!),
        int.parse(m.group(3)!),
      );
    }
    final tm = RegExp(
      r'(\d{1,2}:\d{2})\s*[-~至到]\s*(\d{1,2}:\d{2})',
    ).firstMatch(t);
    return (date, tm?.group(1), tm?.group(2));
  }

  /// 从教务系统读取校历，拿到各学期的真实起止日期。
  ///
  /// 正方有 `xqlb`（学期列表）接口，返回每个学期的开学日与结束日。
  /// 拿不到时返回空表，调用方退回 _guessSemester 的推算值。
  ///
  /// 这一步很重要：`_guessSemester` 把秋季开学日硬编码成 9 月 1 日，
  /// 但实际开学日每年都不同（2026 年是 9 月 7 日），
  /// 差一周就会让「第 14 周」错位成第 13 或 15 周。
  Future<Map<String, Semester>> _fetchCalendar(
    FetchContext ctx,
    String base,
    DateTime now,
  ) async {
    final out = <String, Semester>{};

    // 正方不同版本路径与模块号差异很大，逐个尝试。
    // 实测 SWUST：/xqlb 与 /jcxx 都 404，只有 /xtgl/index_cxXqlb.html 存在，
    // 但带 gnmkdm=N2151 会返回「警告提示」错误页，所以先试无参数版本。
    const candidates = [
      ('/xtgl/index_cxXqlb.html', ''),
      ('/xtgl/index_cxXqlb.html', '?gnmkdm=N2151'),
      ('/xqlb/xqlb_cxXqlb.html', ''),
      ('/jcxx/xqlb_cxXqlb.html', ''),
    ];

    for (final (path, query) in candidates) {
      try {
        final uri = Uri.parse('$base$path$query');
        final res = await ctx.session.postForm(
          uri,
          {'xnm': '', 'xqm': ''},
          headers: {'Referer': uri.toString()},
        );
        if (!res.isOk) continue;

        final json = res.json;
        if (json is! Map) continue;

        // 常见结构：{"xqlbList":[{"xnm":"2026","xqm":"3","xqkssj":"2026-09-07",...}]}
        final list = json['xqlbList'] ?? json['items'] ?? json['rows'];
        if (list is! List) continue;

        for (final item in list) {
          if (item is! Map) continue;
          final xnm = (item['xnm'] ?? '').toString();
          final xqm = (item['xqm'] ?? '').toString();
          final startText =
              (item['xqkssj'] ?? item['qsrq'] ?? item['startDate'] ?? '')
                  .toString();
          final endText =
              (item['xqjssj'] ?? item['jsrq'] ?? item['endDate'] ?? '')
                  .toString();
          if (xnm.isEmpty || xqm.isEmpty) continue;

          final start = _parseDate(startText);
          if (start == null) continue;
          final end = _parseDate(endText);

          final idx = _xqmToSemesterIndex(int.tryParse(xqm) ?? 3);
          final id = '$xnm-${int.parse(xnm) + 1}-$idx';
          // 周数：结束日到开学日之间有多少整周
          final weeks = end == null
              ? 20
              : ((end.difference(start).inDays) / 7).ceil().clamp(16, 26);

          out[id] = Semester(
            id: id,
            name:
                '$xnm-${int.parse(xnm) + 1}学年'
                '${idx == 1
                    ? '第一'
                    : idx == 2
                    ? '第二'
                    : '第三'}学期',
            startDate: DateTime(start.year, start.month, start.day),
            totalWeeks: weeks,
          );
        }
        if (out.isNotEmpty) return out;
      } catch (_) {
        // 换下一个路径
      }
    }
    return out;
  }

  /// 解析 `2026-09-07` / `2026/9/7` / `2026年9月7日` 这几种日期格式。
  DateTime? _parseDate(String text) {
    if (text.trim().isEmpty) return null;
    final m = RegExp(
      r'(\d{4})\D{1,2}(\d{1,2})\D{1,2}(\d{1,2})',
    ).firstMatch(text);
    if (m == null) return null;
    final y = int.tryParse(m.group(1)!);
    final mo = int.tryParse(m.group(2)!);
    final d = int.tryParse(m.group(3)!);
    if (y == null || mo == null || d == null) return null;
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    return DateTime(y, mo, d);
  }

  /// 从教务读到的校历（semesterId → 学期元数据）。
  Map<String, Semester> _calendar = const {};

  /// 学期元数据。
  ///
  /// 优先用校历里的真实开学日；读不到才走下面的硬编码推算。
  /// 硬编码的近似值（秋 9/1、春 2/23）与实际开学日可能差一周，
  /// 会让「第 14 周」错位成第 13 或 15 周。
  /// 学期元数据。
  ///
  /// 优先级：
  ///   1. 运行时从教务读到的校历（`_calendar`）
  ///   2. 内置的官方校历表 `swustCalendar`（已核实的学期）
  ///   3. 硬编码推算（秋 9/1、春 2/23）
  ///
  /// 第 3 条只是兜底，实际开学日每年不同（2026 秋是 8/31，不是 9/1），
  /// 差一周就会让「第 14 周」错位。
  Semester _guessSemester(String semesterId, DateTime now) {
    final known = _calendar[semesterId];
    if (known != null) return known;

    final m = RegExp(r'(\d{4})-(\d{4})-(\d)').firstMatch(semesterId);
    final year = m != null ? int.parse(m.group(1)!) : now.year;
    final idx = m != null ? int.parse(m.group(3)!) : (now.month >= 8 ? 1 : 2);
    final name =
        '$year-${year + 1}学年'
        '${idx == 1
            ? '第一'
            : idx == 2
            ? '第二'
            : '第三'}学期';

    // 内置校历：官方公布的开学日与周数（经 campus_time 统一入口）
    final official = builtinTermOf(semesterId);
    if (official != null) {
      return Semester(
        id: semesterId,
        name: name,
        startDate: DateTime(official.year, official.month, official.day),
        totalWeeks: official.weeks,
      );
    }

    // 兜底推算
    final start = idx == 1 ? DateTime(year, 9, 1) : DateTime(year + 1, 2, 23);
    return Semester(
      id: semesterId,
      name: name,
      startDate: start,
      totalWeeks: 20,
    );
  }
}
