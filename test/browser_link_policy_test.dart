import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/crypto.dart';
import 'package:gridnova_campus/data/device_key_store.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/app_plugins.dart';
import 'package:gridnova_campus/plugins/browser/in_app_browser_page.dart';
import 'package:gridnova_campus/plugins/browser/link_opener.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';

class _FakeBrowserEngine implements InAppBrowserEngine {
  InAppBrowserEvents? events;
  final List<Uri> loaded = [];
  int backCount = 0;
  int forwardCount = 0;
  int reloadCount = 0;
  bool canBack = false;
  bool canForward = false;

  @override
  Future<void> start(Uri initialUri, InAppBrowserEvents events) async {
    this.events = events;
  }

  @override
  Future<void> load(Uri uri) async {
    loaded.add(uri);
  }

  @override
  Future<bool> canGoBack() async => canBack;

  @override
  Future<bool> canGoForward() async => canForward;

  @override
  Future<void> goBack() async {
    backCount++;
  }

  @override
  Future<void> goForward() async {
    forwardCount++;
  }

  @override
  Future<void> reload() async {
    reloadCount++;
  }

  @override
  Widget buildView(BuildContext context) =>
      const Center(child: Text('FAKE_WEBVIEW'));

  @override
  Future<void> dispose() async {}
}

void main() {
  test('普通链接默认内置，用户可改外部，单链接可优先内置', () {
    expect(
      resolveLinkOpenTarget(userPreference: 'builtIn'),
      LinkOpenTarget.builtIn,
    );
    expect(
      resolveLinkOpenTarget(userPreference: 'external'),
      LinkOpenTarget.external,
    );
    expect(
      resolveLinkOpenTarget(userPreference: 'external', preferBuiltIn: true),
      LinkOpenTarget.builtIn,
    );
    expect(
      resolveLinkOpenTarget(userPreference: 'builtIn', preferBuiltIn: true),
      LinkOpenTarget.builtIn,
    );
  });

  testWidgets('内置浏览器页面渲染 WebView 并在右上角提供外部浏览器按钮', (tester) async {
    Uri? external;
    await tester.pumpWidget(
      MaterialApp(
        home: InAppBrowserPage(
          initialUri: Uri.parse(
            'https://github.com/MakeBlackSheepGreat/GridNova-Campus',
          ),
          embeddedBuilder: (_) =>
              const Center(child: Text('EMBEDDED_BROWSER_CONTENT')),
          externalLauncher: (uri) async {
            external = uri;
            return true;
          },
        ),
      ),
    );
    expect(find.text('github.com'), findsOneWidget);
    expect(find.text('EMBEDDED_BROWSER_CONTENT'), findsOneWidget);
    expect(find.byTooltip('用外部浏览器打开'), findsOneWidget);
    await tester.tap(find.byTooltip('用外部浏览器打开'));
    await tester.pump();
    expect(
      external.toString(),
      'https://github.com/MakeBlackSheepGreat/GridNova-Campus',
    );
  });

  testWidgets('当前测试平台无 WebView 时显示清晰降级页并可外部打开', (tester) async {
    Uri? external;
    await tester.pumpWidget(
      MaterialApp(
        home: InAppBrowserPage(
          initialUri: Uri.parse('https://github.com/example/project'),
          embeddedSupportedOverride: false,
          externalLauncher: (uri) async {
            external = uri;
            return true;
          },
        ),
      ),
    );
    expect(find.text('当前平台尚未接入嵌入式 WebView'), findsOneWidget);
    expect(find.byTooltip('用外部浏览器打开'), findsOneWidget);
    await tester.tap(find.text('用外部浏览器打开'));
    await tester.pump();
    expect(external.toString(), 'https://github.com/example/project');
  });

  testWidgets('内置浏览器显示紧凑标题/域名、加载状态与导航工具栏', (tester) async {
    final engine = _FakeBrowserEngine();
    final uri = Uri.parse('https://cas.example.edu.cn/authserver/login');
    await tester.pumpWidget(
      MaterialApp(
        home: InAppBrowserPage(initialUri: uri, engine: engine),
      ),
    );
    await tester.pump();

    expect(find.text('cas.example.edu.cn'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('FAKE_WEBVIEW'), findsOneWidget);
    expect(find.byTooltip('关闭'), findsOneWidget);
    expect(find.byTooltip('后退'), findsOneWidget);
    expect(find.byTooltip('前进'), findsOneWidget);
    expect(find.byTooltip('刷新'), findsOneWidget);

    engine.events!.onProgress(40);
    await tester.pump();
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.4,
    );

    engine.events!.onTitleChanged('统一身份认证');
    engine.events!.onPageFinished(uri);
    await tester.pump();
    expect(find.text('统一身份认证'), findsOneWidget);
    expect(find.text('cas.example.edu.cn'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    engine.canBack = true;
    engine.canForward = true;
    engine.events!.onHistoryChanged(true, true);
    await tester.pump();
    await tester.tap(find.byTooltip('后退'));
    await tester.pump();
    expect(engine.backCount, 1);
    await tester.tap(find.byTooltip('前进'));
    await tester.pump();
    expect(engine.forwardCount, 1);
    await tester.tap(find.byTooltip('刷新'));
    await tester.pump();
    expect(engine.reloadCount, 1);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('内置浏览器加载失败后可重试，并保留外部打开入口', (tester) async {
    final engine = _FakeBrowserEngine();
    Uri? external;
    final uri = Uri.parse('https://example.com/login');
    await tester.pumpWidget(
      MaterialApp(
        home: InAppBrowserPage(
          initialUri: uri,
          engine: engine,
          externalLauncher: (value) async {
            external = value;
            return true;
          },
        ),
      ),
    );
    await tester.pump();
    engine.events!.onPageStarted(uri);
    engine.events!.onError('net::ERR_NAME_NOT_RESOLVED');
    await tester.pump();

    expect(find.text('页面加载失败'), findsOneWidget);
    expect(find.text('net::ERR_NAME_NOT_RESOLVED'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('重试'), findsOneWidget);

    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(engine.loaded, [uri]);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    engine.events!.onPageStarted(uri);
    engine.events!.onPageFinished(uri);
    await tester.pump();
    expect(find.text('页面加载失败'), findsNothing);
    expect(find.text('FAKE_WEBVIEW'), findsOneWidget);

    await tester.tap(find.byTooltip('用外部浏览器打开'));
    await tester.pump();
    expect(external, uri);
    expect(tester.takeException(), isNull);
  });

  testWidgets('内置浏览器关闭按钮强制退出，系统返回优先网页后退', (tester) async {
    final engine = _FakeBrowserEngine();
    final uri = Uri.parse('https://example.com/');
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          InAppBrowserPage(initialUri: uri, engine: engine),
                    ),
                  );
                },
                child: const Text('打开内置浏览器'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开内置浏览器'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(InAppBrowserPage), findsOneWidget);
    engine.events!.onPageFinished(uri);
    await tester.pump();
    engine.canBack = true;
    engine.events!.onHistoryChanged(true, false);
    await tester.pump();

    final handled = await tester.binding.handlePopRoute();
    await tester.pump();
    expect(handled, isTrue);
    expect(find.byType(InAppBrowserPage), findsOneWidget);
    expect(engine.backCount, 1);

    await tester.tap(find.byTooltip('关闭'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(engine.backCount, 1);
    expect(find.byType(InAppBrowserPage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('浏览器默认方式持久化：系统默认内置，可切换为外部', () async {
    final dir = await Directory.systemTemp.createTemp('browser_policy_');
    final keys = InMemoryKeyStore();
    await appPlugins.detachStore();
    final state = AppState(
      vault: Vault(directory: dir, keyStore: keys, crypto: CryptoService()),
    );
    await state.init();
    expect(await state.createVault(), isTrue);
    expect(state.browserOpenMode, 'builtIn');
    expect(await state.setBrowserOpenMode('external'), isTrue);
    expect(state.browserOpenMode, 'external');
    expect(await state.setBrowserOpenMode('bad-mode'), isFalse);
    expect(state.browserOpenMode, 'external');
    state.dispose();
    final reopened = AppState(
      vault: Vault(directory: dir, keyStore: keys, crypto: CryptoService()),
    );
    await reopened.init();
    expect(reopened.browserOpenMode, 'external');
    reopened.dispose();
    await appPlugins.detachStore();
    if (await dir.exists()) await dir.delete(recursive: true);
  });
}
