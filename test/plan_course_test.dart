/// 培养方案课程解析的回归测试。
///
/// 数据全部来自真实接口响应（2026-12 抓的 HAR），不是编造的。
///
/// ## 为什么需要这个测试
///
/// 「建议修读学期」字段丢过一次：学分页把 85 门课全堆进「未安排」，
/// 而教务系统明明给每门计划内课程都排了学期。这类问题肉眼看不出来
/// （页面上只是分组少了几档），必须有测试兜住。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/fetch/jwglxt.dart';

void main() {
  group('培养方案课程解析', () {
    test('已修课程：带 C 后缀字段完整，取 JYXDXNMC + JYXDXQMC', () {
      // zx1wfx 节点第一条：军事技能训练
      final c = JwglxtAdapter.parsePlanCourse({
        'KCMC': '军事技能训练',
        'KCH': 'BW190010',
        'XF': '0.5',
        'JHXF': '0.5',
        'KCXZMC': '必修',
        'KCLBMC': '公共课',
        'XDZT': '4',
        'CJ': '85',
        'XNMC': '2025-2026',
        'XQMMC': '1',
        'JYXDXNMC': '2025-2026',
        'JYXDXQMC': '1',
        'JYXDXNM': '2025',
        'JYXDXQM': '3',
        'CJXNMC': '2025-2026',
        'CJXQMC': '1',
        'SFJHKC': '是',
      });

      expect(c.courseName, '军事技能训练');
      expect(c.suggestedSemester, '2025-2026-1');
      expect(c.semesterName, '2025-2026-1');
      expect(c.inPlan, isTrue);
      expect(c.credit, 0.5);
    });

    test('未修课程：无实际学期但有建议学期', () {
      // zx2wfx 节点：Python程序设计实践，XDZT=3（未修）
      //
      // 这条是「85 门未安排」问题的最小复现——它有 JYXDXNMC，
      // 但没有 XNMC，所以只能靠建议学期分组。
      final c = JwglxtAdapter.parsePlanCourse({
        'KCMC': 'Python程序设计实践',
        'KCH': 'XX190120',
        'XF': '1.5',
        'JHXF': '1.5',
        'KCXZMC': '限选',
        'KCLBMC': '实践课',
        'XDZT': '3',
        'CJ': null,
        'XNMC': null,
        'XQMMC': null,
        'JYXDXNMC': '2025-2026',
        'JYXDXQMC': '2',
        'JYXDXNM': '2025',
        'JYXDXQM': '12',
        'CJXNMC': null,
        'CJXQMC': null,
        'SFJHKC': '是',
      });

      expect(c.suggestedSemester, '2025-2026-2');
      expect(c.semesterName, isNull);
      expect(c.status, '3');
    });

    test('计划外课程：确实没有建议学期', () {
      // qtkcxfyq 节点：无机及分析化学，SFJHKC=否
      //
      // 这类是跨专业修读的课，不在本专业培养方案里，
      // 所以教务系统不给建议学期——这是正确的，不该硬造一个。
      final c = JwglxtAdapter.parsePlanCourse({
        'KCMC': '无机及分析化学',
        'KCH': 'CL161680',
        'XF': '3',
        'JHXF': '3',
        'KCXZMC': '必修',
        'KCLBMC': '公共课',
        'XDZT': '4',
        'CJ': '85.7',
        'XNMC': '2025-2026',
        'XQMMC': '1',
        'JYXDXNMC': null,
        'JYXDXQMC': null,
        'JYXDXNM': null,
        'JYXDXQM': null,
        'CJXNMC': '2025-2026',
        'CJXQMC': '1',
        'SFJHKC': '否',
      });

      expect(c.suggestedSemester, isNull);
      expect(c.inPlan, isFalse);
      // 但它已修，所以有实际学期
      expect(c.semesterName, '2025-2026-1');
    });

    test('兜底：只有 JYXDXNM（不带 C）时也能拼出学期', () {
      // 某些响应只给起始年 "2025"，要展开成 "2025-2026"。
      final c = JwglxtAdapter.parsePlanCourse({
        'KCMC': '某门课',
        'JYXDXNM': '2025',
        'JYXDXQMC': '1',
        'SFJHKC': '是',
      });

      expect(c.suggestedSemester, '2025-2026-1');
    });

    test('兜底：JYXDXQM 的 3/12/16 编码不会被当成学期后缀', () {
      // JYXDXQM 是 3(秋)/12(春)/16(夏)，和 JYXDXQMC 的 1/2/3 不是一回事。
      // 混用会拼出 "2025-2026-12" 这种非法学期。
      final c = JwglxtAdapter.parsePlanCourse({
        'KCMC': '某门课',
        'JYXDXNM': '2025',
        'JYXDXQM': '12',
        'SFJHKC': '是',
      });

      expect(c.suggestedSemester, isNull);
    });
  });
}
