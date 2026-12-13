import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/ui/widgets/course_detail_sheet.dart';

void main() {
  test('campus map search keeps the original classroom text in the query', () {
    final uri = campusMapUri('东八教学楼 3-208');
    expect(uri.host, 'uri.amap.com');
    expect(uri.queryParameters['keyword'], '西南科技大学 东八教学楼 3-208');
    expect(uri.queryParameters['city'], '绵阳');
  });
}
