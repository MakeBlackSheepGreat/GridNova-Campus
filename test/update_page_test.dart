import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/ui/state/app_state.dart';
import 'package:gridnova_campus/ui/update_page.dart';
import 'package:gridnova_campus/update/update_client.dart';
import 'package:gridnova_campus/update/update_controller.dart';
import 'package:gridnova_campus/update/update_models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

http.Response _json(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  testWidgets('更新页可以手动检查、展示新版本、判定依据与更新说明', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final client = UpdateClient(
      client: MockClient((request) async {
        if (request.url.host == 'web-api.atomgit.com') {
          return _json({
            'content': [
              {
                'tag_name': 'v9.9.0',
                'name': '格新校园 v9.9.0',
                'description': '## 更新内容\n\n- 更新页测试条目',
                'created_at': '2026-12-21T16:00:00+08:00',
                'release_status': 2,
                'assets': {'links': []},
              },
            ],
          });
        }
        if (request.url.host == 'api.github.com') {
          return _json({
            'tag_name': 'v9.9.0',
            'name': '格新校园 v9.9.0',
            'body': 'GitHub notes',
            'html_url':
                'https://github.com/MakeBlackSheepGreat/GridNova-Campus/releases/tag/v9.9.0',
            'prerelease': false,
            'assets': [],
          });
        }
        return http.Response('not found', 404);
      }),
    );
    final updates = AppUpdateController(
      client: client,
      loadDevice: () async => const UpdateDevice(
        platform: UpdatePlatform.windows,
        localeTags: ['zh-CN'],
        timeZoneName: '中国标准时间',
        utcOffsetMinutes: 480,
        isDebug: false,
        currentVersion: '5.0.3',
        currentBuild: '100',
      ),
    );
    addTearDown(updates.dispose);
    final state = AppState(updates: updates);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: UpdatePage()),
      ),
    );
    await tester.pump();

    expect(find.text('检查更新'), findsOneWidget);
    expect(find.text('启动时自动检查更新'), findsOneWidget);
    expect(find.text('检查新版本'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('检查新版本'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(updates.phase, UpdatePhase.available);
    expect(find.textContaining('发现新版本 v9.9.0'), findsOneWidget);
    expect(find.text('前往 AtomGit 下载'), findsOneWidget);
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.byWidgetPredicate(
        (widget) =>
            widget is SelectableText && (widget.data ?? '').contains('更新页测试条目'),
      ),
      200,
      scrollable: scrollable,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is SelectableText && (widget.data ?? '').contains('更新页测试条目'),
      ),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.text('本次更新源判定'),
      250,
      scrollable: scrollable,
    );
    expect(find.text('本次更新源判定'), findsOneWidget);
    expect(find.textContaining('自动判定：AtomGit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
