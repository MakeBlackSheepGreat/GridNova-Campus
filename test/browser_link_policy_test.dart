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
