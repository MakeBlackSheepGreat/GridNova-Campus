import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/vault.dart';

void main() {
  test('个人课程简称随设置序列化往返，旧设置默认无简称', () {
    const settings = AppSettings(courseAliases: {'stable-course-id': '离散'});
    final restored = AppSettings.fromJson(settings.toJson());
    expect(restored.courseAliases, {'stable-course-id': '离散'});
    expect(AppSettings.fromJson({}).courseAliases, isEmpty);
    expect(restored.copyWith(courseAliases: const {}).courseAliases, isEmpty);
  });
}
