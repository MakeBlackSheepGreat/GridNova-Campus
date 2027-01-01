import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 图标与其标签之间的水平间距必须引用常量。
///
/// 之前各处手写 4/6/7/8/9/10/11/12/13/14，同一列相邻两行会差 2px，看起来就是
/// 「图标和文字没对齐」。这条用例按「Icon( 之后紧跟 SizedBox(width: 数字)」
/// 的形态扫描，命中即失败，并要求间距取自 `kIconTextGap` / `kIconTextGapTight`。
void main() {
  test('图标与文字之间的 SizedBox 不得再写数字字面量', () {
    final offenders = <String>[];
    final dir = Directory('lib');
    for (final entity in dir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final match = RegExp(r'SizedBox\(width: \d+\)').firstMatch(lines[i]);
        if (match == null) continue;
        final before = lines.sublist(i < 6 ? 0 : i - 6, i).join('\n');
        final after = lines.sublist(i, i + 4 > lines.length ? lines.length : i + 4).join('\n');
        if (!before.contains('Icon(')) continue;
        if (!after.contains('Text(') && !after.contains('Expanded(')) continue;
        offenders.add('${entity.path}:${i + 1}  ${match.group(0)}');
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: '图标与文字的间距请改用 kIconTextGap / kIconTextGapTight',
    );
  });
}
