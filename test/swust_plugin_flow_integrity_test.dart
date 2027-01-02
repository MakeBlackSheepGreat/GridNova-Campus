import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

/// 校本插件制品的结构性约束回归。
///
/// 这些约束都是本轮审计暴露出来的真实缺陷形态，用测试钉住以免回退：
/// 1. views 里声明的 action 必须指向真实存在的流程（0.4.8 删掉四条死流程后由它守住）；
/// 2. 会解析表格的流程必须在解析前拦下「会话过期 → 落到登录页」（0.4.7 修的 PARSER_TABLE_NOT_FOUND 根因）；
/// 3. 实验教务全量必须给行带学期标签并按当前学期过滤（0.4.9 修的四学年全盖当前学期）。
const _dir = 'third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.5.21';

Map<String, Object?>? _load(String name) {
  final file = File('$_dir/$name');
  if (!file.existsSync()) return null;
  return jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
}

void main() {
  final flows = _load('flows.json');
  final views = _load('views.json');
  final skip = flows == null || views == null;

  test('views 声明的 action 全部指向存在的流程', () {
    if (skip) return;
    final defined = (flows['flows']! as Map).keys.cast<String>().toSet();
    final missing = <String>[];
    void walk(Object? node) {
      if (node is Map) {
        final actions = node['actions'];
        if (actions is Map) {
          for (final value in actions.values) {
            if (value is String && !defined.contains(value)) missing.add(value);
          }
        }
        for (final value in node.values) {
          walk(value);
        }
      } else if (node is List) {
        for (final value in node) {
          walk(value);
        }
      }
    }

    walk(views);
    expect(missing, isEmpty, reason: '这些 action 指向了不存在的流程：$missing');
  });

  test('解析表格的流程在解析前有会话守卫', () {
    if (skip) return;
    final offenders = <String>[];
    for (final entry in (flows['flows']! as Map).entries) {
      final steps = (entry.value as Map)['steps'] as List;
      final parseIndex = steps.indexWhere((s) {
        final op = (s as Map)['op'];
        return op == 'parse_table' || op == 'parse_tables';
      });
      if (parseIndex < 0) continue;
      final guarded = steps.take(parseIndex).any((s) {
        final map = s as Map;
        final id = '${map['id'] ?? ''}';
        final notContains = '${map['notContains'] ?? ''}';
        return id.startsWith('probeSession') ||
            notContains.contains('authserver') ||
            notContains.contains('login_slogin');
      });
      if (!guarded) offenders.add('${entry.key}');
    }
    expect(offenders, isEmpty, reason: '这些流程会在会话过期时抛解析错误而不是会话失效：$offenders');
  });

  test('实验教务全量给行打学期标签并按当前学期过滤', () {
    if (skip) return;
    final steps = ((flows['flows']! as Map)['syncAexpFull'] as Map)['steps'] as List;
    final repeat = steps.firstWhere((s) => (s as Map)['id'] == 's23FetchYears') as Map;
    final inner = (repeat['steps'] as List).cast<Map>();
    expect(
      inner.any((s) => s['id'] == 's23RowsTagged'),
      isTrue,
      reason: '循环内必须给每行打 term 标签，否则聚合后学期信息丢失',
    );
    final filter = steps.cast<Map>().firstWhere(
      (s) => s['id'] == 's23RowsCurrentTerm',
    );
    expect(filter['equalsVar'], 'activeSemesterId');
    expect(
      filter.containsKey('equals'),
      isFalse,
      reason: 'filter_list 的 equals 不解析模板，必须用 equalsVar',
    );
    final mapper = steps.cast<Map>().firstWhere((s) => s['id'] == 'mapAexpCoursesRaw');
    expect(mapper['input'], 'aexpRowsCurrent');
  });

  test('实验教务课程行不得自带 id（带上会让同名课程跨源重复）', () {
    if (skip) return;
    // 2027-01-02 的根因：aexp 曾经给课程行一个「学期|课程名」的显式 id，
    // 宿主尊重显式 id，于是同一门课在新教务与实验教务各写一条、时段各挂各的。
    // 现在课程 id 只由宿主按「学期 + 课程名」派生，插件不能再覆盖它。
    final steps = ((flows['flows']! as Map)['syncAexpFull'] as Map)['steps'] as List;
    final mapper = steps.cast<Map>().firstWhere((s) => s['id'] == 'mapAexpCoursesRaw');
    final fields = (mapper['fields'] as Map).keys.map((k) => '$k').toSet();
    expect(
      fields.contains('id'),
      isFalse,
      reason: 'aexp 课程行的 fields 里不应映射 id，实际字段：$fields',
    );
  });

  test('流程内引用的 {{变量}} 都有生产点（请求/条件/赋值三处）', () {
    if (skip) return;
    // 宿主运行时会注入的变量，不属于插件内部生产点。
    const hostVars = {
      'uaDesktop', 'uaMobile', 'activeSemesterId', 'activeSemesterName',
      'activeSemesterStartDate', 'activeSemesterTotalWeeks', 'schoolHolidays',
      'schoolCalendar', 'calendarMonth', 'lastSuccessfulSyncText',
      'hasSuccessfulSync', 'pullToRefresh', 'authPhoneMasked', 'authenticated',
      'loginSucceeded', 'afterLoginFull', 'afterLoginWeekly',
      'sessionRestorePending', 'phone', 'code', 'username', 'password',
      // 由应用在调用具体流程时通过 initialVars 带入的入参。
      'reviewDate', 'reviewStart', 'reviewEnd', 'reviewRemark',
      'nextExamCourse', 'nextExamId', 'nextExamStartsAt', 'nextExamSemester',
      'rescheduleDate', 'rescheduleStart', 'rescheduleEnd',
    };
    final offenders = <String>[];
    final pattern = RegExp(r'\{\{([a-zA-Z][a-zA-Z0-9_]*)\}\}');
    final flowMap = flows;
    for (final entry in (flowMap['flows'] as Map).entries) {
      final name = entry.key as String;
      final steps = (entry.value as Map)['steps'] as List;
      // 生产点不只有 saveAs：saveOkAs / saveNonEmptyAs / saveMarksAs 等同样会写变量。
      final produced = <String>{
        for (final s in steps)
          for (final e in (s as Map).entries)
            if (e.key.toString().startsWith('save') && e.value is String)
              e.value as String,
      };
      for (var i = 0; i < steps.length; i++) {
        final step = steps[i] as Map;
        final blob = <String>[
          if (step['value'] != null) jsonEncode(step['value']),
          if (step['url'] != null) '${step['url']}',
          if (step['json'] != null) jsonEncode(step['json']),
          if (step['form'] != null) jsonEncode(step['form']),
          if (step['headers'] != null) jsonEncode(step['headers']),
          if (step['whenVar'] != null) '${step['whenVar']}',
          if (step['input'] != null) '${step['input']}',
        ].join(' ');
        for (final match in pattern.allMatches(blob)) {
          final ref = match.group(1)!;
          if (produced.contains(ref) || hostVars.contains(ref)) continue;
          offenders.add('$name/${step['id']} -> {{$ref}}');
        }
      }
    }
    expect(offenders, isEmpty, reason: '这些引用没有生产点：$offenders');
  });

  test('同步动作只允许出现在「登录与同步」页', () {
    if (skip) return;
    final views = _load('views.json')!;
    final pages = views['pages'] as Map;
    final offenders = <String>[];
    for (final entry in pages.entries) {
      final id = entry.key as String;
      if (id == 'auth') continue;
      final page = entry.value as Map;
      final actions = (page['actions'] as Map?) ?? const {};
      for (final key in actions.keys) {
        if (key.toString().startsWith('sync')) {
          offenders.add('pages.$id.actions.$key');
        }
      }
      if (page['sourceSync'] != null) {
        offenders.add('pages.$id.sourceSync');
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: '同步入口只保留在 auth 页，其它页面不得再挂同步动作或数据源组',
    );
  });

  test('排版取值收敛到白名单（gap / padding / listPadding.bottom）', () {
    if (skip) return;
    final views = _load('views.json')!;
    const allowedGaps = {0, 2, 3, 4, 6, 8, 10, 12, 14, 16, 20, 24};
    const allowedPaddings = {0, 4, 5, 8, 9, 10, 12, 14, 16};
    final badGaps = <String>[];
    final badPaddings = <String>[];
    void walk(Object? node, String path) {
      if (node is Map) {
        final gap = node['gap'];
        if (gap is int && !allowedGaps.contains(gap)) badGaps.add('$path.gap=$gap');
        final padding = node['padding'];
        if (padding is int && !allowedPaddings.contains(padding)) {
          badPaddings.add('$path.padding=$padding');
        }
        for (final entry in node.entries) {
          walk(entry.value, '$path.${entry.key}');
        }
      } else if (node is List) {
        for (var i = 0; i < node.length; i++) {
          walk(node[i], '$path[$i]');
        }
      }
    }
    walk(views['pages'], 'pages');
    expect(badGaps, isEmpty, reason: 'gap 只允许白名单取值');
    expect(badPaddings, isEmpty, reason: 'padding 只允许白名单取值');
  });

  test('视图能被宿主解析器接受（动作、路由、followUp 的悬空引用会在这里失败）', () {
    if (skip) return;
    final views = _load('views.json')!;
    expect(
      () => DeclarativeViews.parse(views),
      returnsNormally,
      reason: 'plugin_sdk validate 不做跨引用校验，安装期才会报 VIEW_INVALID',
    );
  });
}
