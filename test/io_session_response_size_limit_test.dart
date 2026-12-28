import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/contracts/plugin_manifest.dart';
import 'package:gridnova_campus/plugins/runtime/host_broker.dart';
import 'package:gridnova_campus/plugins/runtime/io_session_network_transport.dart';

void main() {
  late HttpServer server;
  late Uint8List bigBody;

  setUp(() async {
    // 6 MiB：介于基准的 5..24 MB 区间，用于验证上限可调大。
    bigBody = Uint8List(6 * 1024 * 1024);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.statusCode = 200;
      request.response.contentLength = bigBody.length;
      request.response.add(bigBody);
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  TransportRequest requestFor(int port) => TransportRequest(
    method: 'GET',
    url: Uri.parse('http://127.0.0.1:$port/big'),
    jsonBody: null,
    sessionKey: 'org.demo.size#session',
  );

  test('maxResponseBytes 可配置到 8 MiB：6 MiB 响应完整读回', () async {
    final transport = IoSessionNetworkTransport(
      allowInsecureLoopback: true,
      timeout: const Duration(seconds: 8),
      maxResponseBytes: 8 * 1024 * 1024,
    );
    addTearDown(transport.close);

    final response = await transport.send(requestFor(server.port));
    expect(response.status, 200);
    expect(response.bodyBytes?.length ?? response.body.length, bigBody.length);
  });

  test('默认 2 MiB 上限：声明体积超限时抛 SESSION_RESPONSE_TOO_LARGE', () async {
    final transport = IoSessionNetworkTransport(
      allowInsecureLoopback: true,
      timeout: const Duration(seconds: 8),
    );
    addTearDown(transport.close);

    await expectLater(
      transport.send(requestFor(server.port)),
      throwsA(
        isA<PluginFailure>().having(
          (error) => error.code,
          'code',
          'SESSION_RESPONSE_TOO_LARGE',
        ),
      ),
    );
  });

  test('上限越界在构造期拒绝，24 MiB 的 PDF 档位可用', () {
    expect(
      () => IoSessionNetworkTransport(maxResponseBytes: 1024),
      throwsArgumentError,
    );
    expect(
      () => IoSessionNetworkTransport(
        maxResponseBytes: kHostHttpMaxResponseBytesLimit + 1,
      ),
      throwsArgumentError,
    );
    final pdfScale = IoSessionNetworkTransport(
      maxResponseBytes: kHostHttpPdfResponseBytes,
    );
    addTearDown(pdfScale.close);
    expect(pdfScale.maxResponseBytes, 24 * 1024 * 1024);
    expect(kHostHttpDefaultMaxResponseBytes, 2 * 1024 * 1024);
    expect(kHostHttpMinResponseBytes, 64 * 1024);
  });
}
