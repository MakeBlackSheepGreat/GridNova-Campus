import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 渲染表覆盖门禁：declarative_views_v2.dart 里每个 V2…Spec 都必须在
/// declarative_page.dart 的 _v2Renderers 里登记。漏登记会让节点落到
/// 「Unsupported view node」，而这类回归只有真跑到那个节点才会暴露。
void main() {
  test('每个 V2 节点都在渲染表里登记（无遗漏）', () {
    final views = File(
      'lib/plugins/runtime/declarative_views_v2.dart',
    ).readAsStringSync();
    final page = File(
      'lib/plugins/runtime/declarative_page.dart',
    ).readAsStringSync();

    final specs = RegExp(
      r'^class (V2\w+Spec) extends ViewNode',
      multiLine: true,
    ).allMatches(views).map((m) => m.group(1)!).toSet();
    final registered = RegExp(
      r'(V2\w+Spec): \(env, node',
    ).allMatches(page).map((m) => m.group(1)!).toSet();

    expect(specs, isNotEmpty);
    expect(
      specs.difference(registered),
      isEmpty,
      reason: '这些节点没在 _v2Renderers 登记，会退化成 Unsupported view node',
    );
  });

  test('渲染分派里不再有按节点类型分支（if 链已搬空）', () {
    final page = File(
      'lib/plugins/runtime/declarative_page.dart',
    ).readAsStringSync();
    final lines = page.split('\n');
    final start = lines.indexWhere((l) => l.startsWith('  Widget _build('));
    expect(start, greaterThanOrEqualTo(0), reason: '_build 应当仍在');
    var end = lines.length;
    for (var i = start + 1; i < lines.length; i++) {
      if (lines[i].startsWith('  Widget _') ||
          lines[i].startsWith('  Future<')) {
        end = i;
        break;
      }
    }
    final branches = lines
        .sublist(start, end)
        .where((l) => RegExp(r'^    if \(node is V2?\w+Spec\)').hasMatch(l))
        .toList();
    expect(branches, isEmpty, reason: '应全部走渲染表，残留分支：$branches');
  });
}
