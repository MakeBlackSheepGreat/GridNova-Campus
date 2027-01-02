import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/plugin_chain.dart';

/// 重基线防丢守卫：插件链头必须保留历次修复的关键实现。
///
/// 背景：0.2.x 重基线至少丢过两处修复——A-31 的登录文案、以及实验教务课程行
/// 自带 id（会让同名课程跨源重复，2027-01-02 由 0.5.21 修回）。这类丢失不会让
/// 任何测试变红，只会在真机上表现为「以前修好的问题又出现」。
///
/// 这里把历次修复的特征点钉住：只要链头换版时把实现丢掉，这条测试就会失败。
/// 新增修复时把特征点加进来。
final _dir = currentChainHeadDir();

Map<String, Object?>? _load(String name) {
  final file = File('$_dir/$name');
  if (!file.existsSync()) return null;
  return jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
}

void main() {
  final manifest = _load('manifest.json');
  final flows = _load('flows.json');
  final views = _load('views.json');
  final skip = manifest == null || flows == null || views == null;
  final flowsText = flows == null ? '' : jsonEncode(flows);
  final viewsText = views == null ? '' : jsonEncode(views);

  test('0.4.5 考试轻量必须断言响应含 items', () {
    if (skip) return;
    expect(
      flowsText.contains('e70RequirePageShape'),
      isTrue,
      reason: '考试轻量若不断言响应形状，垃圾页/登录页会被当成「0 场考试」写成功',
    );
  });

  test('0.4.5 全量课表必须是硬断言，不能 onFail: continue', () {
    if (skip) return;
    expect(flowsText.contains('t95RequireTimetable'), isTrue);
  });

  test('0.5.12 实验教务表头行必须被过滤', () {
    if (skip) return;
    expect(
      flowsText.contains('课程名称'),
      isTrue,
      reason: '表头行会被当成课程写入，导致课表出现「课程名称」这种假课程',
    );
  });

  test('0.5.21 实验教务课程行不得自带 id', () {
    if (skip) return;
    final steps = ((flows['flows']! as Map)['syncAexpFull'] as Map)['steps'] as List;
    final mapper = steps.cast<Map>().firstWhere(
      (s) => s['id'] == 'mapAexpCoursesRaw',
    );
    final fields = (mapper['fields'] as Map).keys.map((k) => '$k').toSet();
    expect(
      fields.contains('id'),
      isFalse,
      reason: '课程行自带 id 会让同名课程在新教务/实验教务各写一条，课表重复',
    );
  });

  test('0.5.17 学分页分组默认展开', () {
    if (skip) return;
    final found = <String, Object?>{};
    void visit(Object? node) {
      if (node is Map) {
        if (node['id'] == 'creditGroups') found['node'] = node;
        for (final value in node.values) {
          visit(value);
        }
      } else if (node is List) {
        for (final item in node) {
          visit(item);
        }
      }
    }

    visit(views);
    final groups = found['node'] as Map<String, Object?>?;
    expect(groups, isNotNull, reason: '找不到 creditGroups');
    expect(
      groups!['expandAll'],
      isTrue,
      reason: '分组值来自数据，无法用 initialExpanded 枚举；默认折叠会让学分页看起来「没有课程」',
    );
  });

  test('0.5.20 校历按月持久化：种子换名 + 存储读写 + 自有视图变量', () {
    if (skip) return;
    expect(viewsText.contains('pickedMonthSeed'), isTrue, reason: '种子必须避开宿主默认 calendarMonth');
    expect(viewsText.contains('calendarMonthView'), isTrue, reason: '日历要绑插件自有变量');
    expect(
      flowsText.contains('calendar_month'),
      isTrue,
      reason: '选中月份要落盘，否则重载即回默认月',
    );
  });

  test('0.5.6/0.5.9 页面级自愈 autoRun 仍在', () {
    if (skip) return;
    final pages = views['pages']! as Map;
    final withAutoRun = pages.keys
        .where((id) => (pages[id] as Map)['autoRun'] != null)
        .toList();
    expect(
      withAutoRun.length,
      greaterThanOrEqualTo(3),
      reason: '登录与同步、学分、门户等页应声明 autoRun 以便重启后自动恢复登录，实际：$withAutoRun',
    );
  });

  test('0.5.13 同步入口只在登录与同步页', () {
    if (skip) return;
    final pages = views['pages']! as Map;
    final offenders = <String>[];
    for (final id in pages.keys) {
      if (id == 'auth') continue;
      final page = pages[id] as Map;
      final sourceSync = page['sourceSync'];
      if (sourceSync is Map && sourceSync.isNotEmpty) offenders.add('$id');
    }
    expect(offenders, isEmpty, reason: '这些页面还留着同步入口：$offenders');
  });

  test('A-17 源卡「上次成功 N 分钟前」独立行仍在（宿主 lastSuccess_<id> + 插件绑定）', () {
    if (skip) return;
    // 宿主在 pluginHostContext 里按源提供 lastSuccess_<id>（取 SourceAccount.lastSyncAt）；
    // 插件必须在 views 里绑定这些变量，否则源卡会丢掉「上次成功」这一行。
    for (final key in ['lastSuccess_jwglxt', 'lastSuccess_aexp']) {
      expect(
        viewsText.contains(key),
        isTrue,
        reason: '源卡没有绑定 $key，「上次成功 N 分钟前」会消失',
      );
    }
  });

  test('0.5.15 AI 工具贡献仍在（按授权暴露）', () {
    if (skip) return;
    final contributes = manifest['contributes'] as List;
    final tools = contributes
        .where((c) => (c as Map)['slot'] == 'ai.tool')
        .map((c) => '${(c as Map)['id']}')
        .toList();
    expect(tools, isNotEmpty, reason: 'ai.tool 贡献被删，AI 页的校园工具会消失');
  });
}

