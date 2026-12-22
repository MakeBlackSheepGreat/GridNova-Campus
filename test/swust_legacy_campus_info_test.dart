import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/modules/swust_legacy/swust_campus_info.dart';

void main() {
  test('归档校园服务信息恢复后入口、联系方式、校车与设施完整', () {
    expect(swustCampusLinks.map((l) => l.title), [
      '校历',
      '新教务系统',
      '老教务系统',
      '图书馆',
    ]);
    expect(swustCampusLinks.every((l) => l.url.startsWith('https://')), isTrue);
    expect(swustContacts.firstWhere((c) => c.emergency).phone, '0816-2419120');
    expect(swustShuttles, hasLength(2));
    expect(swustShuttles.first.times, contains('7:20'));
    expect(swustFacilities.map((f) => f.name), contains('图书馆'));
  });
}
