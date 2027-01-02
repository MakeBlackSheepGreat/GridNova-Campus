import 'dart:convert';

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

/// 内置素质选修课数据（美育标识只在选课期可见，抓下来随包内置）。
void main() {
  test('解析内置数据集并挑出美育课', () async {
    final dataset = await SwustElectives.load(
      bundle: _FakeBundle(
        jsonEncode({
          'schemaVersion': 1,
          'source': {
            'term': '2026-2027 学年 2 学期',
            'round': '第 1 轮',
            'capturedAt': '2027-01-02T22:20:00+08:00',
            'note': '美育属性只在选课期可见',
          },
          'courses': [
            {
              'code': 'GFT2609W',
              'name': '自然美育(网-美育)',
              'credit': 1.0,
              'attribute': '美育课程',
              'isAesthetic': true,
            },
            {
              'code': 'MYT26020',
              'name': '艺术思政与AI领导力',
              'credit': 1.0,
              'attribute': '',
              'isAesthetic': false,
            },
          ],
        }),
      ),
    );
    expect(dataset, isNotNull);
    expect(dataset!.term, '2026-2027 学年 2 学期');
    expect(dataset.courses, hasLength(2));
    expect(dataset.aestheticCourses, hasLength(1));
    expect(dataset.aestheticCourses.single.code, 'GFT2609W');
  });

  test('读不到资源时返回 null，不抛异常', () async {
    final dataset = await SwustElectives.load(bundle: _FakeBundle('not json'));
    expect(dataset, isNull);
  });
}
