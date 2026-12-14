import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/ui/ai_engine.dart';

void main() {
  test('正式构建中旧的模型偏好仍可使用规则解析', () async {
    expect(AiEngines.byName('local'), same(AiEngines.rules));
    expect(AiEngines.resolve('local'), same(AiEngines.rules));
    expect(await AiEngines.local.refreshAndCheck(), isFalse);
  });
}
