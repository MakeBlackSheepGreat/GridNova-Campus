import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/marketplace/plugin_store_service.dart';

/// `supportedAppVersions` 之前只做格式校验与界面展示，从不参与安装判定。
/// 这组用例锁住新的门禁口径：可解析范围就判定，历史自由文本放行。
void main() {
  test('空声明或空当前版本一律放行', () {
    expect(appVersionAllowed('', '5.1.1'), isTrue);
    expect(appVersionAllowed('^5.0.0', ''), isTrue);
  });

  test('单范围按 semver 判定', () {
    expect(appVersionAllowed('^5.1.0', '5.2.0'), isTrue);
    expect(appVersionAllowed('^5.1.0', '5.1.0'), isTrue);
    expect(appVersionAllowed('^5.1.0', '4.9.0'), isFalse);
    expect(appVersionAllowed('^5.1.0', '6.0.0'), isFalse);
  });

  test('复合范围与多候选任一命中即支持', () {
    expect(appVersionAllowed('>=5.0.0 <5.3.0', '5.1.2'), isTrue);
    expect(appVersionAllowed('>=5.0.0 <5.3.0', '5.3.0'), isFalse);
    expect(appVersionAllowed('^5.1.0,^6.0.0', '6.1.0'), isTrue);
    expect(appVersionAllowed('^5.1.0,^6.0.0', '4.0.0'), isFalse);
  });

  test('历史自由文本与读不到的版本号放行', () {
    expect(appVersionAllowed('v5.1.1 及以上', '5.1.1'), isTrue);
    expect(appVersionAllowed('^5.0.0', '—'), isTrue);
  });

  test('预发布/构建后缀按核心三段判定（AppVersion 实际取值形态）', () {
    expect(appVersionAllowed('^5.2.0', '5.2.0-pre.9-debug'), isTrue);
    expect(appVersionAllowed('^5.3.0', '5.2.0-pre.9-debug'), isFalse);
    expect(appVersionAllowed('>=5.0.0 <5.3.0', '5.2.0-pre.9-debug'), isTrue);
  });
}
