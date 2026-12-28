import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_page.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_views.dart';

/// 本轮宿主能力三位一体：实心勾图标（E-14）、icon 尺寸上限 48（C-33）、
/// dialog 触发器前置图标（G-32）。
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

Map<String, Object?> _icon(Object? size, {String name = 'checkCircleFilled'}) =>
    {'type': 'icon', 'name': name, 'size': size};

Map<String, Object?> _dialog({String? triggerIcon, String? icon}) => {
  'type': 'dialog',
  'label': '重新同步',
  'title': '确认重新同步',
  'action': 'resync',
  'triggerIcon': ?triggerIcon,
  'icon': ?icon,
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
  group('checkCircleFilled（E-14）', () {
    test('新图标名进入唯一真源并可解析', () {
      expect(kV2IconData['checkCircleFilled'], Icons.check_circle);
      final page = _page(_column([_icon(20)]));
      final spec = (page.root as V2ColumnSpec).children.single as V2IconSpec;
      expect(spec.name, 'checkCircleFilled');
    });

    testWidgets('完成态实心勾渲染成 Icons.check_circle', (tester) async {
      await _pump(tester, _column([_icon(48)]));
      final icon = tester.widget<Icon>(find.byType(Icon));
      expect(icon.icon, Icons.check_circle);
      expect(icon.size, 48);
    });
  });

  group('icon.size 上限 48（C-33）', () {
    test('48 通过、49 拒绝，下限仍是 12', () {
      final page = _page(_column([_icon(48)]));
      final spec = (page.root as V2ColumnSpec).children.single as V2IconSpec;
      expect(spec.size, 48);
      expect(_page(_column([_icon(12)])), isNotNull);
      for (final bad in <Object>[49, 96, 11.5]) {
        expect(
          () => _page(_column([_icon(bad)])),
          throwsA(
            isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
          ),
          reason: 'size=$bad 应被拒绝',
        );
      }
    });

    test('未声明 size 时仍是 18 的缺省值', () {
      final page = _page(_column([_icon(null)]));
      final spec = (page.root as V2ColumnSpec).children.single as V2IconSpec;
      expect(spec.size, 18);
    });

    test('未登记的名字仍被拒绝', () {
      expect(
        () => _page(_column([_icon(20, name: 'checkCircleFilledOutlined')])),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
        ),
      );
    });
  });

  group('dialog.triggerIcon（G-32）', () {
    test('解析期：triggerIcon 走图标白名单，缺省为 null', () {
      final plain = _page(_column([_dialog()]));
      final plainSpec =
          (plain.root as V2ColumnSpec).children.single as V2DialogSpec;
      expect(plainSpec.triggerIcon, isNull);

      final declared = _page(_column([_dialog(triggerIcon: 'refresh')]));
      final spec =
          (declared.root as V2ColumnSpec).children.single as V2DialogSpec;
      expect(spec.triggerIcon, 'refresh');

      expect(
        () => _page(_column([_dialog(triggerIcon: 'notAnIcon')])),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
        ),
      );
      expect(
        () => _page(
          _column([
            {
              'type': 'dialog',
              'label': '重新同步',
              'action': 'resync',
              'triggerIcon': 7,
            },
          ]),
        ),
        throwsA(
          isA<PluginFailure>().having((e) => e.code, 'code', 'VIEW_INVALID'),
        ),
      );
    });

    testWidgets('声明 triggerIcon 时触发器是带前置图标的 OutlinedButton', (tester) async {
      await _pump(tester, _column([_dialog(triggerIcon: 'refresh')]));
      final trigger = tester.widget<OutlinedButton>(
        find.byType(OutlinedButton),
      );
      expect(trigger.child, isNot(isA<Text>()));
      final triggerIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byType(OutlinedButton),
          matching: find.byType(Icon),
        ),
      );
      expect(triggerIcon.icon, Icons.refresh_rounded);
      expect(triggerIcon.size, 17);
      expect(
        find.descendant(
          of: find.byType(OutlinedButton),
          matching: find.text('重新同步'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('未声明 triggerIcon 时触发器仍是纯文字按钮', (tester) async {
      await _pump(tester, _column([_dialog()]));
      final trigger = tester.widget<OutlinedButton>(
        find.byType(OutlinedButton),
      );
      expect(trigger.child, isA<Text>());
      expect(
        find.descendant(
          of: find.byType(OutlinedButton),
          matching: find.byType(Icon),
        ),
        findsNothing,
      );
    });

    testWidgets('触发器图标与对话框头部图标互不影响', (tester) async {
      await _pump(
        tester,
        _column([_dialog(triggerIcon: 'refresh', icon: 'eventBusy')]),
      );
      await tester.tap(find.text('重新同步'));
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      expect(dialog, findsOneWidget);
      final headIcon = tester.widget<Icon>(
        find.descendant(of: dialog, matching: find.byType(Icon)),
      );
      expect(headIcon.icon, Icons.event_busy_outlined);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
