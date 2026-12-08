import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/fetch/calendar_fetcher.dart';

void main() {
  group('校历 PDF 解析', () {
    test('能从真实校历 PDF 解析出两个学期', () {
      final file = File('test/fixtures/calendar.pdf');
      expect(file.existsSync(), isTrue, reason: '缺少测试夹具 calendar.pdf');

      final terms = parseCalendarPdf(file.readAsBytesSync());

      expect(terms, isNotEmpty, reason: '解析结果为空，说明 CID 映射或坐标逻辑失效');

      // 按学期 id 找
      final byId = {for (final t in terms) t.semesterId: t};

      // 2026-2027 第一学期：2026 年 8 月 31 日开学，20 周
      final autumn = byId['2026-2027-1'];
      expect(autumn, isNotNull, reason: '未解析出 2026-2027-1');
      expect(autumn!.startDate, DateTime(2026, 8, 31));
      expect(autumn.startDate.weekday, DateTime.monday);
      expect(autumn.weeks, 20);

      // 2025-2026 第二学期：2026 年 3 月 2 日开学，19 周
      final spring = byId['2025-2026-2'];
      expect(spring, isNotNull, reason: '未解析出 2025-2026-2');
      expect(spring!.startDate, DateTime(2026, 3, 2));
      expect(spring.startDate.weekday, DateTime.monday);
      expect(spring.weeks, 19);
    });

    test('解析出的开学日一定是周一', () {
      final file = File('test/fixtures/calendar.pdf');
      final terms = parseCalendarPdf(file.readAsBytesSync());
      for (final t in terms) {
        expect(
          t.startDate.weekday,
          DateTime.monday,
          reason: '${t.semesterId} 的开学日 ${t.startDate} 不是周一',
        );
      }
    });

    test('空字节不会抛异常', () {
      expect(
        parseCalendarPdf(
          File('test/fixtures/calendar.pdf').readAsBytesSync().sublist(0, 100),
        ),
        isEmpty,
      );
    });
  });

  group('CalendarTerm 序列化', () {
    test('往返一致', () {
      final t = CalendarTerm(
        semesterId: '2026-2027-1',
        startDate: DateTime(2026, 8, 31),
        weeks: 20,
      );
      final back = CalendarTerm.fromJson(t.toJson())!;
      expect(back.semesterId, t.semesterId);
      expect(back.startDate, t.startDate);
      expect(back.weeks, t.weeks);
    });
  });
}
