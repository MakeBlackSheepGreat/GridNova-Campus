/// 实验课地点的清洗行为。
///
/// 钉的是群反馈 #21：「工程实训地点不对，并且没有精确到教室」。
/// 之前数据层把地点压成「楼栋 + 房间号」，房间名全丢，
/// 楼栋还会认错——用户点开详情也看不回原文。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:gridnova_campus/ui/timetable_cards.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gridnova_campus/data/course_location.dart';
import 'package:gridnova_campus/data/models.dart';

void main() {
  CourseSession lab(
    String location, {
    String id = 'aes-1',
    Provenance? provenance,
    String? adjustedFrom,
  }) => CourseSession(
    id: id,
    courseId: 'c',
    semesterId: 'fall',
    weekday: 1,
    startSlot: 1,
    endSlot: 2,
    weeks: {1},
    location: location,
    provenance: provenance,
    adjustedFrom: adjustedFrom,
  );
  testWidgets('窄课表中的精简房号不省略末位', (tester) async {
    final session = lab('东区东9综合实验楼东区综合实验楼3-48微机原理及单片机技术实验室');
    const course = Course(id: 'c', semesterId: 'fall', name: '实验');
    for (final card in [
      CourseBlock(session: session, course: course, dense: true, onTap: () {}),
      MiniBlock(
        session: session,
        course: course,
        showDivider: false,
        nameFontSize: 9,
        locationFontSize: 9,
      ),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SizedBox(width: 38, height: 84, child: card)),
        ),
      );
      final room = find.text('@东9 3-48');
      final paragraph = tester.renderObject<RenderParagraph>(room);
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(tester.getTopRight(room).dx, lessThanOrEqualTo(38));
    }
  });
  test('新旧实验课按楼栋和房号精简，详情保留实验室名称', () {
    final cases = {
      '东区东6教学楼C东6C座302光学实验室2': '东6C 302',
      '东6C东6C座302光学实验室2': '东6C 302',
      '东区东9综合实验楼东区综合实验楼3-48微机原理及单片机技术实验室': '东9 3-48',
      '西区西九综合楼西九3-10激光加工工坊（二）': '西九 3-10',
    };
    for (final entry in cases.entries) {
      final item = lab(entry.key);
      expect(item.compactLocation, entry.value);
      expect(
        item.displayLocation,
        endsWith(entry.key.substring(entry.key.length - 4)),
      );
      expect(cleanLabPlace(item.displayLocation), item.displayLocation);
      expect(lab(entry.key, id: 'custom').compactLocation, entry.key);
    }
  });
  test('不拆分含糊数字或压缩重复数字房号', () {
    for (final value in ['东3312', '东9-348', '东11A区东11栋3D打印实训室A3-04', '东2020']) {
      expect(lab(value).compactLocation, value);
    }
  });
  test('旧库与插件同步实验课按地点形态清洗，不依赖特定学校来源标识', () {
    final legacy = lab('东区东九综合楼东九3-10', id: 'old-synced-1');
    expect(legacy.displayLocation, '东九3-10');
    expect(legacy.compactLocation, '东九 3-10');

    final plugin = lab(
      '西区西九综合楼西九3-10激光加工工坊（二）',
      id: 'plugin-session-1',
      provenance: Provenance(
        sourceId: 'org.example.campus:aexp',
        fetchedAt: DateTime(2026, 12, 24),
      ),
    );
    expect(plugin.displayLocation, contains('激光加工工坊'));
    expect(plugin.compactLocation, '西九 3-10');

    final source = File('lib/data/course_location.dart').readAsStringSync();
    for (final marker in ['aexp', 'aes-', 'jwxt', 'matrix']) {
      expect(
        source.contains(marker),
        isFalse,
        reason: '地点展示规则不应包含特定来源标记 $marker',
      );
    }
  });
  test('通用同步地点与手填地点保持原样', () {
    final synced = lab(
      '东区教学楼 203',
      id: 'plugin-session-2',
      provenance: Provenance(
        sourceId: 'org.example.general-sync',
        fetchedAt: DateTime(2026, 12, 24),
      ),
    );
    expect(synced.displayLocation, '东区教学楼 203');
    expect(synced.compactLocation, '东区教学楼 203');

    final custom = lab(
      '东区东九综合楼东九3-10',
      id: 'custom-s-1',
      provenance: Provenance(
        sourceId: 'custom',
        fetchedAt: DateTime(2026, 12, 24),
      ),
    );
    expect(custom.displayLocation, '东区东九综合楼东九3-10');
    expect(custom.compactLocation, '东区东九综合楼东九3-10');

    final adjusted = lab(
      '西区西九综合楼西九3-10激光加工工坊（二）',
      id: 'adj-1',
      adjustedFrom: 'c|1|1|2#1',
      provenance: Provenance(
        sourceId: 'local-adjust',
        fetchedAt: DateTime(2026, 12, 24),
      ),
    );
    expect(adjusted.displayLocation, '西区西九综合楼西九3-10激光加工工坊（二）');
    expect(adjusted.compactLocation, '西区西九综合楼西九3-10激光加工工坊（二）');

    final generic = lab('主楼 302', id: 'custom');
    expect(generic.displayLocation, '主楼 302');
    expect(generic.compactLocation, '主楼 302');
  });
  group('实验课地点清洗', () {
    // 用反射拿不到私有函数，这里通过公开入口间接验证；
    // 但清洗逻辑足够独立，直接测文本来钉住行为更稳。
    test('房间名必须保留——这是「精确到教室」的关键', () {
      const cases = {
        '西区西九综合楼西九3-10激光加工工坊（二）': '激光加工工坊',
        '西区西九201车间铁艺实训区': '铁艺实训区',
        '西区西九综合楼西九3-2电子工艺实训室': '电子工艺实训室',
        '东区东11A区东11栋3D打印实训室A3-04': '3D打印实训室',
      };
      for (final e in cases.entries) {
        final out = cleanLabPlace(e.key)!;
        expect(out, contains(e.value), reason: '${e.key} → $out 丢了房间名');
      }
    });

    test('楼栋和房间号不能丢', () {
      expect(cleanLabPlace('东9-348'), contains('9-348'));
      expect(cleanLabPlace('西区西九综合楼西九3-10激光加工工坊'), contains('3-10'));
    });

    test('方位前缀可以去掉——楼栋名本身已带方位', () {
      final out = cleanLabPlace('西区西九3-10激光加工工坊')!;
      expect(out.startsWith('西区'), isFalse, reason: '「西区」是冗余的：$out');
    });

    test('重复片段被折叠', () {
      final out = cleanLabPlace('西区西九201车间201车间铁艺实训区铁艺实训区')!;
      expect(
        RegExp('201车间201车间').hasMatch(out),
        isFalse,
        reason: '拼接重复没有折叠：$out',
      );
    });

    test('空值与空白', () {
      expect(cleanLabPlace(null), isNull);
      expect(cleanLabPlace(''), isNull);
      expect(cleanLabPlace('   '), isNull);
    });
  });
}
