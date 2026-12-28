import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

Map<String, Object?> _viewsDoc(Map<String, Object?> root) => {
  'schemaVersion': 2,
  'pages': {
    'main': {'title': '宿主能力', 'root': root},
  },
};

PageDefinition _page(Map<String, Object?> root) =>
    DeclarativeViews.parse(_viewsDoc(root)).page('main')!;

Map<String, Object?> _column(List<Map<String, Object?>> children) => {
  'type': 'column',
  'children': children,
};

Map<String, Object?> _button({String? tooltip}) => {
  'type': 'button',
  'label': '删除复习任务',
  'action': 'deleteTask',
  'tooltip': ?tooltip,
};

/// 未做类型收窄的原始节点：用于断言解析期对非文本 tooltip 的拒绝。
Map<String, Object?> _rawButton(Object? tooltip) => {
  'type': 'button',
  'label': '删除复习任务',
  'action': 'deleteTask',
  'tooltip': tooltip,
};

Map<String, Object?> _rawActionRow(Object? tooltip) => {
  'type': 'actionRow',
  'label': '教务系统',
  'action': 'openJwglxt',
  'tooltip': tooltip,
};

Map<String, Object?> _actionRow({String? tooltip}) => {
  'type': 'actionRow',
  'label': '教务系统',
  'action': 'openJwglxt',
  'tooltip': ?tooltip,
};

Map<String, Object?> _dialog({String? icon, String? iconTone}) => {
  'type': 'dialog',
  'label': '删除复习任务',
  'title': '确认删除',
  'action': 'deleteTask',
  'closeOnConfirm': true,
  'icon': ?icon,
  'iconTone': ?iconTone,
};

Future<void> _pump(WidgetTester tester, Map<String, Object?> root) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2F5DA8)),
      ),
      home: DeclarativePage(
        definition: _page(root),
        data: const {},
        onActionWithSource: (_, _) {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('button/actionRow 可选 tooltip', () {
    test('解析期：tooltip 缺省为 null，声明后逐字保留', () {
      final plain = _page(_column([_button(), _actionRow()]));
      final plainChildren = (plain.root as V2ColumnSpec).children;
      expect((plainChildren[0] as V2ButtonSpec).tooltip, isNull);
      expect((plainChildren[1] as V2ActionRowSpec).tooltip, isNull);

      final declared = _page(
        _column([_button(tooltip: '删除后不可恢复'), _actionRow(tooltip: '需要校园网')]),
      );
      final children = (declared.root as V2ColumnSpec).children;
      expect((children[0] as V2ButtonSpec).tooltip, '删除后不可恢复');
      expect((children[1] as V2ActionRowSpec).tooltip, '需要校园网');
    });

    test('解析期：空串、超长与非文本 tooltip 被拒绝', () {
      for (final bad in <Object>[
        '',
        'x' * 81,
        12,
        true,
        ['提示'],
      ]) {
        expect(
          () => _page(_column([_rawButton(bad)])),
          throwsA(
            isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
          ),
          reason: 'button.tooltip=$bad 应被拒绝',
        );
        expect(
          () => _page(_column([_rawActionRow(bad)])),
          throwsA(
            isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
          ),
          reason: 'actionRow.tooltip=$bad 应被拒绝',
        );
      }
      expect(_page(_column([_button(tooltip: 'x' * 80)])), isNotNull);
    });

    testWidgets('未声明 tooltip 时不包 Tooltip', (tester) async {
      await _pump(tester, _column([_button(), _actionRow()]));
      expect(find.text('删除复习任务'), findsOneWidget);
      expect(
        find.ancestor(of: find.text('删除复习任务'), matching: find.byType(Tooltip)),
        findsNothing,
      );
      expect(
        find.ancestor(of: find.text('教务系统'), matching: find.byType(Tooltip)),
        findsNothing,
      );
    });

    testWidgets('声明 tooltip 后按钮与行都包上对应提示', (tester) async {
      await _pump(
        tester,
        _column([_button(tooltip: '删除后不可恢复'), _actionRow(tooltip: '需要校园网')]),
      );
      final buttonTip = tester.widget<Tooltip>(
        find.ancestor(of: find.text('删除复习任务'), matching: find.byType(Tooltip)),
      );
      expect(buttonTip.message, '删除后不可恢复');
      final rowTip = tester.widget<Tooltip>(
        find.ancestor(of: find.text('教务系统'), matching: find.byType(Tooltip)),
      );
      expect(rowTip.message, '需要校园网');
    });
  });

  group('dialog 可选头部图标', () {
    test('解析期：icon 走图标白名单，iconTone 走色调白名单', () {
      final plain = _page(_column([_dialog()]));
      final plainSpec =
          (plain.root as V2ColumnSpec).children.single as V2DialogSpec;
      expect(plainSpec.icon, isNull);
      expect(plainSpec.iconTone, 'accent');

      final declared = _page(
        _column([_dialog(icon: 'eventBusy', iconTone: 'danger')]),
      );
      final spec =
          (declared.root as V2ColumnSpec).children.single as V2DialogSpec;
      expect(spec.icon, 'eventBusy');
      expect(spec.iconTone, 'danger');

      expect(
        () => _page(_column([_dialog(icon: 'notAnIcon')])),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
        ),
      );
      expect(
        () => _page(_column([_dialog(icon: 'eventBusy', iconTone: 'sparkle')])),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
        ),
      );
    });

    testWidgets('声明 icon 时对话框头部渲染图标与标题', (tester) async {
      await _pump(
        tester,
        _column([_dialog(icon: 'eventBusy', iconTone: 'danger')]),
      );
      await tester.tap(find.text('删除复习任务'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      final icon = tester.widget<Icon>(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(Icon),
        ),
      );
      expect(icon.icon, Icons.event_busy_outlined);
      expect(
        icon.color,
        Theme.of(tester.element(find.byType(AlertDialog))).colorScheme.error,
      );
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('确认删除'),
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('未声明 icon 时对话框头部仍是纯标题', (tester) async {
      await _pump(tester, _column([_dialog()]));
      await tester.tap(find.text('删除复习任务'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(Icon),
        ),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox());
    });
  });
}
