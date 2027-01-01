import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 校本插件制品的结构性约束回归。
///
/// 这些约束都是本轮审计暴露出来的真实缺陷形态，用测试钉住以免回退：
/// 1. views 里声明的 action 必须指向真实存在的流程（0.4.8 删掉四条死流程后由它守住）；
/// 2. 会解析表格的流程必须在解析前拦下「会话过期 → 落到登录页」（0.4.7 修的 PARSER_TABLE_NOT_FOUND 根因）；
/// 3. 实验教务全量必须给行带学期标签并按当前学期过滤（0.4.9 修的四学年全盖当前学期）。
const _dir = 'third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.4.9';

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
    final defined = (flows!['flows']! as Map).keys.cast<String>().toSet();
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
    for (final entry in (flows!['flows']! as Map).entries) {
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
    final steps = ((flows!['flows']! as Map)['syncAexpFull'] as Map)['steps'] as List;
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
}
