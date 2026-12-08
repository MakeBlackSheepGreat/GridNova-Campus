/// 实践教学综合管理系统适配器（正方 AEXP / 中新天达）。
///
/// 对应：西南科技大学「实验教务系统」
/// 入口：`https://sjjx.dean.swust.edu.cn/swust/`（CAS 票据入口）
///       换票据后落到 `/aexp/stuIndex.jsp`（frameset 外壳）
///
/// ## 认证
///
/// 走统一身份认证：CAS 的 service 是 `/swust/`，票据换完即进入 `/aexp/`。
/// 注意 `/aexp/` 自己也有一张 `whichLogin.jsp` 表单，那是给校外/独立账号用的，
/// 正常情况用不到，别被它误导。
///
/// ## 课表在哪（HAR 实测）
///
/// 课表**不在** `timetable.action`（那个路径返回「越权访问」），而在：
///
/// ```
/// GET /teachn/teachnAction/index.action?currYearterm=2026-2027-1
/// ```
///
/// `currYearterm` 必须给，缺参数时返回 200 但页面为空。
/// 返回的是 `text/html`，表格 `class="tablelist"`，列顺序固定：
///
/// | 课程名称 | 项目名称 | 上课时间 | 上课地点 | 指导老师 | 类型 | 座位号 | 状态 | … |
///
/// 「上课时间」形如 `3周星期三7-8节`，是**单周单次**（不是区间）。
library;

import '../auth/unified_auth.dart';
import '../core/campus_time.dart';
import '../data/models.dart';
import '../debug/debug_recorder.dart';
import '../net/session.dart';
import 'adapter.dart';
import 'parsers.dart';

class AexpAdapter implements AcademicAdapter {
  @override
  SourceKind get kind => SourceKind.aexp;

  @override
  Set<FetchCapability> get capabilities => {
    // 实验课只在这套系统里，新教务不返回实验安排。
    FetchCapability.timetable,
  };

  /// 学生课表页（需带 `currYearterm`）。
  static const String _timetablePath = '/teachn/teachnAction/index.action';

  /// 登录后的外壳页。
  static const String _shellPath = '/aexp/stuIndex.jsp';

  String _origin(Object baseUrl) {
    final u = baseUrl is Uri ? baseUrl : Uri.parse(baseUrl.toString());
    return '${u.scheme}://${u.authority}';
  }

  @override
  String get casService => CasServices.aexp;

  @override
  Future<DetectResult> detect(AcademicSession session, Uri baseUrl) async {
    final evidence = <String>[];
    try {
      final res = await session.get(
        Uri.parse('${_origin(baseUrl)}$_shellPath'),
        followRedirects: true,
      );
      final body = res.body;
      if (body.contains('aexp')) evidence.add('aexp');
      if (body.contains('实践教学')) evidence.add('实践教学');
      if (body.contains('stuIndex')) evidence.add('stuIndex');
      return DetectResult(
        matched: evidence.isNotEmpty,
        kind: SourceKind.aexp,
        version: 'AEXP',
        evidence: evidence,
      );
    } catch (_) {
      return DetectResult.none(SourceKind.aexp);
    }
  }

  @override
  Future<String?> currentTermLabel(
    AcademicSession session,
    Uri baseUrl,
  ) async => null;

  @override
  Future<bool> isSessionAlive(AcademicSession session, Uri baseUrl) async {
    try {
      final res = await session.get(
        Uri.parse('${_origin(baseUrl)}$_shellPath'),
        followRedirects: true,
      );
      if (res.body.contains('login.jsp') || res.body.contains('请输入用户名')) {
        return false;
      }
      return res.isOk;
    } catch (_) {
      return false;
    }
  }

  @override
  @override
  Future<FetchBundle> fetchAll(
    FetchContext ctx, {
    Semester? semester,
    bool full = true,
  }) async {
    final bundle = FetchBundle();
    final origin = _origin(ctx.account.baseUrl);
    final province = Provenance(
      sourceId: ctx.account.id,
      fetchedAt: DateTime.now(),
    );
    final baseSemId = semester?.id ?? _guessSemesterId();
    // 轻量同步只抓当前学期。
    final terms = full ? _enumerateTerms(baseSemId) : [baseSemId];

    // 建立 AEXP 会话需要走完整的一串，缺一步 /teachn/ 就报「越权访问」：
    //
    //   1. /swust/          → CAS 换票据（未登录时 302 到 authserver）
    //   2. /aexp/stuIndex.jsp → frameset 外壳，服务端在这里写入学生身份
    //   3. /aexp/stuLeft.jsp  → 左侧菜单，浏览器就是这么加载的（HAR 里的 Referer）
    //
    // 只做第 1 步是不够的：票据换了，但 session 里没有学生身份，
    // 业务接口仍然判定为越权。
    ctx.report(0.05, '建立实验教务会话');
    for (final path in const [
      '/swust/',
      '/aexp/stuIndex.jsp',
      '/aexp/stuLeft.jsp',
    ]) {
      try {
        await ctx.session.get(
          Uri.parse('$origin$path'),
          followRedirects: true,
          headers: {'Referer': '$origin/aexp/stuIndex.jsp'},
        );
      } catch (_) {
        // 最佳努力：预热请求失败不影响后续正常请求，忽略。
      }
    }

    // 分页抓取。
    //
    // HAR 实测出一个很反直觉的规律：
    //   * 第 1 页必须**完全不带参数**（`index.action` 裸请求）→ 15155 字节、有表格；
    //   * 只要带上 `page.pageNum=0` 就立刻返回「越权访问」（77 字节）；
    //   * 第 2 页起才带 `page.pageNum=N`，此时服务端已认可会话。
    //
    // 所以第一页单独发裸请求，之后按 HAR 的参数格式翻页。
    final courses = <String, Course>{};
    final sessions = <CourseSession>[];
    final seen = <String>{};
    final pages = <Map<String, Object?>>[];

    // 分页编号很反直觉，照 HAR 实测：
    //   第 1 页 → 裸请求（无任何参数）
    //   第 2 页 → page.pageNum=2
    //   第 3 页 → page.pageNum=3
    // 也就是说 `pageNum=1` 是无效值（会返回第 1 页的内容）。
    // 所以页码从 2 开始递增。
    // 第 1 页也必须带 currYearterm。
    //
    // 之前的写法是「第 1 页发裸请求」，理由是 HAR 里第一页确实没有参数。
    // 但那样做的后果是：每个学期的第 1 页拿到的都是**当前学期**的数据
    //（实测各学期第 1 页长度全是 15155，完全相同），
    // 于是当前学期的实验课被复制到了每一个历史学期里——就是「串学期」。
    //
    // 带上 currYearterm 后，各学期的第 1 页才会返回各自的真实数据。
    // pageNum 仍从 2 开始（pageNum=1 是无效值，会返回第 1 页内容）。
    String urlFor(int pageIndex, String term) => pageIndex == 0
        ? '$origin$_timetablePath'
              '?currTeachCourseCode=%25&currWeek=%25&currYearterm=$term'
        : '$origin$_timetablePath'
              '?page.pageNum=${pageIndex + 1}&currTeachCourseCode=%25&currWeek=%25&currYearterm=$term';

    for (final term in terms) {
      var totalPages = 1;
      const maxPages = 20;

      for (var page = 0; page < totalPages && page < maxPages; page++) {
        ctx.report(0.15 + 0.75 * (page / maxPages), '读取实验课表 第${page + 1}页');
        final uri = Uri.parse(urlFor(page, term));

        HttpResult res;
        try {
          res = await ctx.session.get(
            uri,
            followRedirects: true,
            headers: {
              'Referer': page == 0
                  ? '$origin/aexp/stuLeft.jsp'
                  : urlFor(page - 1, term),
            },
          );
        } catch (e) {
          throw FetchException('读取实验课表失败：$e', kind: FetchErrorKind.network);
        }

        final body = res.body;
        if (body.contains('登录超时')) {
          throw FetchException('实验教务会话已失效（登录超时）', kind: FetchErrorKind.auth);
        }
        if (body.contains('越权访问')) {
          // 越权通常是初始化没做好；把上下文写进报告便于定位。
          pages.add({
            'page': page,
            'url': uri.toString(),
            'status': res.statusCode,
            'length': body.length,
            'error': '越权访问',
          });
          break;
        }
        if (!res.isOk) {
          pages.add({
            'page': page,
            'url': uri.toString(),
            'status': res.statusCode,
            'error': '非 2xx',
          });
          break;
        }

        if (page == 0) {
          totalPages = _readTotalPages(body);
        }

        final parsed = _parseTimetable(body, term, province);
        var added = 0;
        for (final co in parsed.$1) {
          if (courses.putIfAbsent(co.id, () => co) == co) added++;
        }
        for (final s in parsed.$2) {
          if (seen.add(s.id)) sessions.add(s);
        }

        pages.add({
          'page': page,
          'url': uri.toString(),
          'status': res.statusCode,
          'length': body.length,
          'hasTablelist': body.contains('tablelist'),
          'pageSessions': parsed.$2.length,
          'totalSessions': sessions.length,
        });

        // 这一页没有新条目说明到底了。
        if (added == 0 && page > 0) break;
      }
    }
    bundle.courses.addAll(courses.values);
    bundle.sessions.addAll(sessions);

    await DebugRecorder.recordJson('aexp-probe', {
      'terms': terms,
      'pages': pages,
      'result': {
        'courses': bundle.courses.length,
        'sessions': bundle.sessions.length,
      },
    });

    if (bundle.sessions.isEmpty) {
      bundle.addWarning('本学期暂无实验安排（教务系统未排实验课）');
    }

    // 只登记**真的抓到数据**的学期。
    //
    // 之前是把枚举出来的所有学期都登记一遍，于是入学之前的学年
    // （比如 2023-2024）也会凭空出现在学期下拉里，点进去是空的。
    // 现在按实际有 session 的学期反推。
    final hitTerms = <String>{};
    for (final s in bundle.sessions) {
      hitTerms.add(s.semesterId);
    }
    for (final t in hitTerms) {
      bundle.semesters.add(_guessSemester(t));
    }
    ctx.report(1.0, '完成，共 ${bundle.sessions.length} 条实验安排');
    return bundle;
  }

  /// 枚举要抓取的学年学期。
  ///
  /// 实验课和理论课一样能查历史学期。从当前学期往前推 4 个学年，
  /// 每个学年两个学期（-1 秋、-2 春）。
  List<String> _enumerateTerms(String baseSemId) {
    final m = RegExp(r'(\d{4})-(\d{4})-(\d)').firstMatch(baseSemId);
    if (m == null) return [baseSemId];

    final year = int.parse(m.group(1)!);
    final idx = int.parse(m.group(3)!);

    final out = <String>[];
    for (var y = year; y >= year - 3; y--) {
      if (y == year) {
        // 当前学年：先加已开始的学期
        if (idx >= 2) out.add('$y-${y + 1}-1');
        out.add('$y-${y + 1}-$idx');
      } else {
        out.add('$y-${y + 1}-1');
        out.add('$y-${y + 1}-2');
      }
    }
    return out;
  }

  /// 从「第 1 页 / 共 2 页」里读出总页数。读不到时按 1 页处理。
  int _readTotalPages(String html) {
    final m = RegExp(r'共\s*(\d+)\s*页').firstMatch(html);
    if (m != null) {
      final n = int.tryParse(m.group(1)!);
      if (n != null && n > 0) return n;
    }
    // 兜底：从末页链接的 page.pageNum 推。
    final last = RegExp(r'page\.pageNum=(\d+)[^>]*>\s*末页').firstMatch(html);
    if (last != null) {
      final n = int.tryParse(last.group(1)!);
      if (n != null) return n + 1;
    }
    return 1;
  }

  /// 解析 `class="tablelist"` 的课表。
  ///
  /// 用 DOM 而不是正则：这个表格里 `<td>` 内部有嵌套标签和大量空白，
  /// 正则很容易跨行错位。
  (List<Course>, List<CourseSession>) _parseTimetable(
    String html,
    String semesterId,
    Provenance province,
  ) {
    final courses = <String, Course>{};
    final sessions = <CourseSession>[];
    final doc = parseHtml(html);

    for (final table in doc.querySelectorAll('table')) {
      final rows = table.querySelectorAll('tr');
      if (rows.isEmpty) continue;

      // 定位表头行。
      var headIdx = -1;
      for (var i = 0; i < rows.length; i++) {
        final cells = rows[i].querySelectorAll('th');
        if (cells.length >= 5 &&
            normalizeText(cells.first.text).contains('课程')) {
          headIdx = i;
          break;
        }
      }
      if (headIdx < 0) continue;

      final head = rows[headIdx]
          .querySelectorAll('th')
          .map((e) => normalizeText(e.text))
          .toList();
      int colOf(List<String> keys) {
        for (final k in keys) {
          final i = head.indexWhere((h) => h.contains(k));
          if (i >= 0) return i;
        }
        return -1;
      }

      final cCourse = colOf(['课程名称', '课程']);
      final cProject = colOf(['项目名称', '项目']);
      final cTime = colOf(['上课时间', '时间']);
      final cPlace = colOf(['上课地点', '地点']);
      final cTeacher = colOf(['指导老师', '教师']);
      if (cCourse < 0 || cTime < 0) continue;

      for (var r = headIdx + 1; r < rows.length; r++) {
        final tds = rows[r].querySelectorAll('td');
        if (tds.isEmpty) continue;
        String cell(int i) =>
            (i >= 0 && i < tds.length) ? normalizeText(tds[i].text) : '';

        final courseName = cell(cCourse);
        if (courseName.isEmpty) continue;
        final project = cell(cProject);
        final timeText = cell(cTime);
        final place = cell(cPlace);
        final teacher = cell(cTeacher);

        final slot = _parseLabTime(timeText);
        if (slot == null) continue;

        final courseId = 'ae-${stableId([semesterId, courseName])}';
        courses.putIfAbsent(
          courseId,
          () => Course(
            id: courseId,
            semesterId: semesterId,
            name: courseName,
            teacher: teacher.isEmpty ? null : teacher,
            // 实验项目名放进 note，课表格子里能看出具体做什么。
            remark: project.isEmpty ? null : project,
            provenance: province,
          ),
        );

        sessions.add(
          CourseSession(
            // 必须把周次也放进 id：同一门课每周的实验项目不同，
            // 少了周次就会被去重成一条（14 条实验只剩 7 条）。
            id: 'aes-${stableId([courseId, '${slot.$4}', '${slot.$1}', '${slot.$2}', '${slot.$3}', place])}',
            courseId: courseId,
            semesterId: semesterId,
            weekday: slot.$1,
            startSlot: slot.$2,
            endSlot: slot.$3,
            weeks: {slot.$4},
            location: _cleanLabPlace(place),
            teacher: teacher.isEmpty ? null : teacher,
            // 实验项目名就是这次课的具体内容，弹窗里要单独显示。
            topic: project.isEmpty ? null : project,
            provenance: province,
          ),
        );
      }
      if (sessions.isNotEmpty) break;
    }

    return (courses.values.toList(), sessions);
  }

  /// 清洗实验课地点。
  ///
  /// 教务系统返回的是层层拼接的全称：
  ///   `东区东9综合实验楼东区综合实验楼3-48微机原理及单片机技术实验室`
  /// 课表格子只有几十像素宽，必须压成能看的形式：
  ///   `东9 3-48`
  /// 清洗实验课地点。
  ///
  /// 教务系统返回的是层层拼接的全称，例如：
  ///   `东区东9综合实验楼东区综合实验楼3-48微机原理及单片机技术实验室`
  /// 课表格子只有几十像素宽，必须压成能看的形式：`东9 3-48`
  ///
  /// ## 设计原则：不写死学校专有词
  ///
  /// 这套清洗逻辑要能给别人用，所以**不能出现「东区」「西区」这类
  /// 只对某所学校成立的字符串**。改成三条通用规则：
  ///
  ///   1. **折叠重复片段**：教务系统普遍会把「XX楼」拼两次，
  ///      这条与学校无关，用正则可以稳定识别。
  ///   2. **提取结构化编号**：楼栋号（字母 + 数字）与房间号
  ///      （`3-48` / `302`），这是全国教务系统的通用格式。
  ///   3. **丢弃描述性后缀**：「XX实验室」「XX教室」对定位没有帮助，
  ///      用户看楼栋和房间号就够了。
  ///
  /// 如果一条都匹配不到，退化为「截断」而不是硬造一个错的短名——
  /// 宁可显示原文前 12 字，也不能把 `A楼` 错配成 `B楼`。
  String? _cleanLabPlace(String? raw) {
    if (raw == null) return null;
    var t = normalizeText(raw);
    if (t.isEmpty) return null;

    // ── 1. 折叠连续重复的片段 ────────────────────────────────
    // 教务系统拼接时常把「综合实验楼」写两次，这里只处理
    // 长度 ≥4 的完整重复，避免把「实实」这种正常叠字误折叠。
    final dup = RegExp(r'(.{4,}?)\1');
    for (var i = 0; i < 3; i++) {
      final next = t.replaceAllMapped(dup, (m) => m.group(1)!);
      if (next == t) break;
      t = next;
    }

    // ── 2. 提取楼栋与房间号 ─────────────────────────────────
    // 楼栋：一个大写字母 + 1~2 位数字，如 A3 / B12 / 东9 里的「9」
    // 中文方位词只在后面紧跟数字时才算楼栋，不硬编码具体字。
    // 楼栋：中文方位词 + 1~2 位数字 + 可选字母后缀。
    // 「东11C227」里 C 必须保留——东11C 和东11 是两栋不同的楼。
    final buildingCjk = RegExp(
      r'([\u4e00-\u9fa5])(\d{1,2})([A-Za-z])?',
    ).firstMatch(t);
    final buildingLatin = RegExp(
      r'\b([A-Za-z])(\d{1,2})([A-Za-z])?\b',
    ).firstMatch(t);

    String? buildingText;
    if (buildingLatin != null) {
      buildingText =
          '${buildingLatin.group(1)!.toUpperCase()}'
          '${buildingLatin.group(2)}${buildingLatin.group(3) ?? ''}';
    } else if (buildingCjk != null) {
      buildingText =
          '${buildingCjk.group(1)}'
          '${buildingCjk.group(2)}${buildingCjk.group(3) ?? ''}';
    }

    // 房间号从楼栋之后开始找，避免把楼栋里的数字当房间号
    final roomStart = (buildingCjk?.end ?? buildingLatin?.end ?? 0).clamp(
      0,
      t.length,
    );
    final rest = t.substring(roomStart);
    final room = RegExp(
      r'(\d{1,2}-\d{1,3}|\d{3,4})(?=[^\d]|$)',
    ).firstMatch(rest);

    final parts = <String>[];
    if (buildingText != null) parts.add(buildingText);
    if (room != null) parts.add(room.group(1)!);

    // 楼栋和房间号都拿到了，这就是最紧凑且不丢信息的写法
    if (parts.length == 2) return parts.join(' ');
    if (parts.length == 1) {
      // 只有一个：可能是「3-48」这种纯房间号，也可能只有楼栋。
      // 只有楼栋时补不上房间号，保持原样即可。
      return parts.first;
    }

    // ── 3. 兜底：截断而不是猜 ───────────────────────────────
    // 匹配不到结构化编号时，宁可显示原文前 12 字让人自己认，
    // 也不要硬拼一个可能错误的短名。
    return t.length <= 12 ? t : '${t.substring(0, 12)}…';
  }

  /// 解析 `3周星期三7-8节` → (星期, 起始节, 结束节, 周次)。
  ///
  /// 注意这里是**单周单次**：`3周` 表示只在第 3 周上课，不是 1-3 周。
  (int, int, int, int)? _parseLabTime(String text) {
    final t = text.replaceAll(' ', '');
    if (t.isEmpty) return null;

    final week = RegExp(r'第?(\d+)周').firstMatch(t);
    final day = RegExp(r'星期([一二三四五六日天])').firstMatch(t);
    final slots = RegExp(r'(\d+)-(\d+)节').firstMatch(t);
    if (week == null || day == null || slots == null) return null;

    const dayMap = {
      '一': 1,
      '二': 2,
      '三': 3,
      '四': 4,
      '五': 5,
      '六': 6,
      '日': 7,
      '天': 7,
    };
    final weekday = dayMap[day.group(1)!];
    if (weekday == null) return null;

    return (
      weekday,
      int.parse(slots.group(1)!),
      int.parse(slots.group(2)!),
      int.parse(week.group(1)!),
    );
  }

  // ───────────────────────────────────────────────────────────
  // 测试入口（仅 @visibleForTesting 用途，正式流程走 fetchAll）
  // ───────────────────────────────────────────────────────────

  /// 暴露给单元测试：直接解析一段课表 HTML。
  (List<Course>, List<CourseSession>) parseTimetableForTest(
    String html,
    String semesterId,
    Provenance province,
  ) => _parseTimetable(html, semesterId, province);

  /// 暴露给单元测试：读取总页数。
  /// 构造课表分页请求地址。
  ///
  /// **第 1 页也必须带 currYearterm**。之前第 1 页发裸请求，
  /// 结果每个学期拿到的都是当前学期的数据（各学期第 1 页长度全是 15155），
  /// 当前学期的实验课被复制进了每个历史学期——就是「串学期」。
  String timetableUrlForTest(String origin, int pageIndex, String term) =>
      pageIndex == 0
      ? '$origin$_timetablePath'
            '?currTeachCourseCode=%25&currWeek=%25&currYearterm=$term'
      : '$origin$_timetablePath'
            '?page.pageNum=${pageIndex + 1}'
            '&currTeachCourseCode=%25&currWeek=%25&currYearterm=$term';
  int readTotalPagesForTest(String html) => _readTotalPages(html);

  /// 暴露给单元测试：解析单条时间文本。
  (int, int, int, int)? parseLabTimeForTest(String text) => _parseLabTime(text);
  String _guessSemesterId() {
    final now = DateTime.now();
    final year = now.month >= 8 ? now.year : now.year - 1;
    final idx = now.month >= 8 ? 1 : 2;
    return '$year-${year + 1}-$idx';
  }

  /// 学期元数据。
  ///
  /// **必须优先用官方校历**。之前这里硬编码 9/1 / 2/23，
  /// 而实验教务是最后写入的，会把新教务用校历算好的正确开学日
  /// （8/31）覆盖回错误的 9/1——两个数据源打架，谁最后同步谁说了算，
  /// 界面上就一直是错的。
  Semester _guessSemester(String id) {
    final m = RegExp(r'(\d{4})-(\d{4})-(\d)').firstMatch(id);
    final year = m != null ? int.parse(m.group(1)!) : DateTime.now().year;
    final idx = m != null ? int.parse(m.group(3)!) : 1;
    final name =
        '$year-${year + 1}学年'
        '${idx == 1
            ? '第一'
            : idx == 2
            ? '第二'
            : '小学'}学期';

    // 内置官方校历（经 campus_time 统一入口）
    final official = builtinTermOf(id);
    if (official != null) {
      return Semester(
        id: id,
        name: name,
        startDate: DateTime(official.year, official.month, official.day),
        totalWeeks: official.weeks,
      );
    }

    // 兜底推算
    return Semester(
      id: id,
      name: name,
      startDate: idx == 1 ? DateTime(year, 9, 1) : DateTime(year + 1, 2, 23),
      totalWeeks: 20,
    );
  }
}
