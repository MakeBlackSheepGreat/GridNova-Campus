import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

/// 交互态与节点契约分属两个变化轴：这个类应当能脱离页面 State 单独构造与重置。
void main() {
  test('交互态可独立构造、清空与释放', () {
    final ui = V2InteractionState();
    ui.queries['q'] = '搜索词';
    ui.toggles['t'] = true;
    ui.collectionFilters['c'] = 2;
    ui.localVarOverrides['v'] = 1;
    ui.groupedExpanded['g'] = true;
    ui.routeScrollOffsets['r'] = 12.5;

    ui.clearSelections();
    expect(ui.queries, isEmpty);
    expect(ui.toggles, isEmpty);
    expect(ui.collectionFilters, isEmpty);
    expect(ui.localVarOverrides, isEmpty);
    expect(ui.groupedExpanded, isEmpty);
    // 滚动位置不在「选择态」里，清空时保留。
    expect(ui.routeScrollOffsets['r'], 12.5);

    ui.queryControllers['q'] = TextEditingController(text: 'x');
    ui.dispose();
    expect(ui.queryControllers, isEmpty);
    expect(ui.controlDebounceTimers, isEmpty);
  });
}
