import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/swust_electives.dart';

class _FakeBundle extends CachingAssetBundle {
  _FakeBundle(this.payload);
  final String payload;
  @override
  Future<ByteData> load(String key) async {
    final bytes = utf8.encode(payload);
    return ByteData.view(Uint8List.fromList(bytes).buffer);
  }
}

/// 内置选课数据（美育标识与教学班信息只在选课期可见，抓下来随包内置）。
void main() {
  test('解析素质选修 + 体育项目，并统计教学班', () async {
    final dataset = await SwustElectives.load(
      bundle: _FakeBundle(
        jsonEncode({
          'schemaVersion': 2,
          'source': {
            'term': '2026-2027 学年 2 学期',
            'round': '第 1 轮',
            'capturedAt': '2027-01-02T23:12:00+08:00',
            'note': '只在选课期可见',
          },
          'electiveCourses': [
            {
              'code': 'GFT2609W',
              'name': '自然美育(网-美育)',
              'credit': 1.0,
              'attribute': '美育课程',
              'isAesthetic': true,
              'classes': [
                {
                  'classCode': 'GFT2609W-001',
                  'teachers': '张老师',
                  'titles': '副教授',
                  'time': '星期二第5-6节{1周}',
                  'place': '东1301',
                  'college': '材料与化学学院',
                  'nature': '公共选修',
                  'capacity': '100/200',
                },
              ],
            },
          ],
          'peCourses': [
            {
              'code': 'TY241034',
              'name': '大学体育4-健美操',
              'credit': 1.0,
              'attribute': '',
              'isAesthetic': false,
              'classes': [
                {'classCode': 'TY241034-06', 'teachers': '李老师', 'titles': '副教授', 'time': '星期二第7-8节{2-15周}', 'place': '东区', 'college': '体育与健康学院', 'nature': '公共必修', 'capacity': '167/65'},
                {'classCode': 'TY241034-17', 'teachers': '王老师', 'titles': '教授', 'time': '星期二第1-2节{2-15周}', 'place': '东区', 'college': '体育与健康学院', 'nature': '公共必修', 'capacity': '212/66'},
              ],
            },
          ],
        }),
      ),
    );
    expect(dataset, isNotNull);
    expect(dataset!.electiveCourses, hasLength(1));
    expect(dataset.aestheticCourses, hasLength(1));
    expect(dataset.peCourses, hasLength(1));
    expect(dataset.classSectionCount, 3);
    final cls = dataset.peCourses.single.classes.first;
    expect(cls.teachers, '李老师');
    expect(cls.place, '东区');
    expect(cls.time, '星期二第7-8节{2-15周}');
  });

  test('读不到资源时返回 null，不抛异常', () async {
    final dataset = await SwustElectives.load(bundle: _FakeBundle('not json'));
    expect(dataset, isNull);
  });
}
