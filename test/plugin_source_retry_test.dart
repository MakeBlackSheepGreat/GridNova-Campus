import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_package.dart';
import 'package:gridnova_campus/plugins/sdk/plugin_source.dart';

class _Scripted implements PluginSourceTransport {
  _Scripted(this.outcomes);
  final List<Object> outcomes;
  int calls = 0;
  @override
  Future<PluginSourceDocument> get(Uri uri, {required int maxBytes}) async {
    calls++;
    final next = outcomes.removeAt(0);
    if (next is PluginSdkException) throw next;
    return next as PluginSourceDocument;
  }
}

void main() {
  final uri = Uri.parse(
    'https://raw.githubusercontent.com/demo/plugins/HEAD/gridnova-release.json',
  );
  final doc = PluginSourceDocument(bytes: Uint8List.fromList([123, 125]));
  test('临时网络错误与限流后指数退避重试成功', () async {
    final inner = _Scripted([
      const PluginSdkException('SOURCE_NETWORK_ERROR', 'synthetic'),
      const PluginSdkException('SOURCE_HTTP_429', 'synthetic'),
      doc,
    ]);
    final delays = <Duration>[];
    final transport = RetryingPluginSourceTransport(
      inner,
      baseDelay: const Duration(milliseconds: 100),
      sleep: (delay) async => delays.add(delay),
    );
    final result = await transport.get(uri, maxBytes: 100);
    expect(result, same(doc));
    expect(inner.calls, 3);
    expect(delays, [
      const Duration(milliseconds: 100),
      const Duration(milliseconds: 200),
    ]);
  });

  test('安全拒绝、重定向、超限与非法内容等确定性错误不重试', () async {
    for (final code in [
      'SOURCE_TRANSPORT_UNSAFE',
      'SOURCE_HTTP_302',
      'SOURCE_RESPONSE_TOO_LARGE',
      'SOURCE_HTTP_404',
      'SOURCE_HTTP_400',
    ]) {
      final inner = _Scripted([PluginSdkException(code, 'synthetic')]);
      final delays = <Duration>[];
      final transport = RetryingPluginSourceTransport(
        inner,
        sleep: (delay) async => delays.add(delay),
      );
      await expectLater(
        transport.get(uri, maxBytes: 100),
        throwsA(isA<PluginSdkException>().having((e) => e.code, 'code', code)),
      );
      expect(inner.calls, 1, reason: code);
      expect(delays, isEmpty, reason: code);
    }
  });

  test('可重试错误耗尽次数后返回最后一次错误，最多调用 maxAttempts 次', () async {
    final inner = _Scripted([
      for (var i = 0; i < 3; i++)
        const PluginSdkException('SOURCE_HTTP_503', 'synthetic'),
    ]);
    final delays = <Duration>[];
    final transport = RetryingPluginSourceTransport(
      inner,
      maxAttempts: 3,
      baseDelay: const Duration(milliseconds: 10),
      sleep: (delay) async => delays.add(delay),
    );
    await expectLater(
      transport.get(uri, maxBytes: 100),
      throwsA(
        isA<PluginSdkException>().having(
          (e) => e.code,
          'code',
          'SOURCE_HTTP_503',
        ),
      ),
    );
    expect(inner.calls, 3);
    expect(delays, [
      const Duration(milliseconds: 10),
      const Duration(milliseconds: 20),
    ]);
  });
}
