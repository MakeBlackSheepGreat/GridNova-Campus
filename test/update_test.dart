import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/update/region_resolver.dart';
import 'package:gridnova_campus/update/update_client.dart';
import 'package:gridnova_campus/update/update_controller.dart';
import 'package:gridnova_campus/update/update_models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _shaA =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _shaB =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const _androidAssets = [
  'gridnova-campus-v5.1.0-android-arm64-v8a.apk',
  'gridnova-campus-v5.1.0-android-armeabi-v7a.apk',
  'gridnova-campus-v5.1.0-android-x86_64.apk',
  'gridnova-campus-v5.1.0-android-universal.apk',
];

UpdateDevice _device({
  UpdatePlatform platform = UpdatePlatform.android,
  String locale = 'zh-CN',
  String zone = 'Asia/Shanghai',
  int offset = 480,
  List<String> abis = const ['arm64-v8a'],
  bool debug = false,
  String version = '5.0.3',
}) => UpdateDevice(
  platform: platform,
  localeTags: [locale],
  timeZoneName: zone,
  utcOffsetMinutes: offset,
  isDebug: debug,
  currentVersion: version,
  currentBuild: '100',
  androidAbis: abis,
);

Map<String, Object?> _ghJson({
  String tag = 'v5.1.0',
  List<Map<String, Object?>>? assets,
}) => {
  'tag_name': tag,
  'name': '格新校园 $tag',
  'body': '## 本次更新\n\n- 新增自动更新\n- 修复若干问题',
  'html_url':
      'https://github.com/MakeBlackSheepGreat/GridNova-Campus/releases/tag/$tag',
  'published_at': '2026-12-21T08:00:00Z',
  'prerelease': false,
  'draft': false,
  'assets':
      assets ??
      [
        {
          'name': _androidAssets[0],
          'browser_download_url':
              'https://github.com/MakeBlackSheepGreat/GridNova-Campus/releases/download/$tag/arm64.apk',
          'size': 4,
          'digest': 'sha256:$_shaA',
        },
      ],
};

Map<String, Object?> _atomJson({String tag = 'v5.1.0', int status = 2}) => {
  'page_num': 1,
  'page_size': 20,
  'total': 1,
  'page_count': 1,
  'content': [
    {
      'tag_name': tag,
      'name': '格新校园 $tag',
      'description': '## 本次更新\n\n- 新增自动更新',
      'created_at': '2026-12-21T16:00:00+08:00',
      'release_status': status,
      'assets': {
        'links': [
          {
            'name': _androidAssets[0],
            'url':
                'https://gitcode.com/MakeBlackSheepGreat/GridNova-Campus/releases/download/$tag/arm64.apk',
            // AtomGit v2 的 size 是取整后的 KB；没有精确的 size_bytes。
            'size': 28341,
            'size_bytes': null,
            'sha256': _shaA,
          },
        ],
        'assets': [],
      },
    },
  ],
};

http.Response _jsonResponse(Object body, [int status = 200]) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  group('版本号与发行包选择', () {
    test('按数字比较版本并标记预发布', () {
      final current = AppReleaseVersion.tryParse('5.0.3')!;
      expect(
        AppReleaseVersion.tryParse('v5.1.0')!.isNewerThan(current),
        isTrue,
      );
      expect(AppReleaseVersion.tryParse('v5.0.3+120')!.compareTo(current), 0);
      expect(
        AppReleaseVersion.tryParse(
          'v10.0.0',
        )!.isNewerThan(AppReleaseVersion.tryParse('v9.9.9')!),
        isTrue,
      );
      expect(AppReleaseVersion.tryParse('v5.1.0-rc.1')!.isPrerelease, isTrue);
      expect(AppReleaseVersion.tryParse('5.0.3-debug')!.isPrerelease, isTrue);
      expect(AppReleaseVersion.tryParse('not-a-version'), isNull);
      expect(AppReleaseVersion.tryParse('v5.1')!.toString(), '5.1.0');
    });

    test('Android 按 ABI 选包，缺失时回退 universal', () {
      final assets = [
        for (var i = 0; i < _androidAssets.length; i++)
          ReleaseAsset(
            name: _androidAssets[i],
            url: Uri.parse('https://example.test/$i.apk'),
          ),
        ReleaseAsset(
          name: 'gridnova-campus-v5.1.0-windows-x64.zip',
          url: Uri.parse('https://example.test/win.zip'),
        ),
      ];
      expect(
        selectReleaseAsset(
          assets,
          UpdatePlatform.android,
          androidAbis: const ['arm64-v8a'],
        )!.name,
        _androidAssets[0],
      );
      expect(
        selectReleaseAsset(
          assets,
          UpdatePlatform.android,
          androidAbis: const ['armeabi-v7a'],
        )!.name,
        _androidAssets[1],
      );
      expect(
        selectReleaseAsset(
          assets,
          UpdatePlatform.android,
          androidAbis: const ['x86_64'],
        )!.name,
        _androidAssets[2],
      );
      expect(
        selectReleaseAsset(
          assets,
          UpdatePlatform.android,
          androidAbis: const ['mips'],
        )!.name,
        _androidAssets[3],
      );
      expect(
        selectReleaseAsset(assets, UpdatePlatform.windows)!.name,
        contains('windows-x64.zip'),
      );
      final noUniversal = assets.where(
        (a) => !a.name.endsWith('universal.apk'),
      );
      expect(
        selectReleaseAsset(
          noUniversal,
          UpdatePlatform.android,
          androidAbis: const ['arm64-v8a'],
        )!.name,
        _androidAssets[0],
      );
      expect(
        selectReleaseAsset(
          noUniversal,
          UpdatePlatform.android,
          androidAbis: const ['x86_64'],
        )!.name,
        _androidAssets[2],
      );
    });
  });

  group('更新源综合判定', () {
    Map<UpdateSource, NetworkObservation> both({int a = 120, int g = 150}) => {
      UpdateSource.atomgit: NetworkObservation(
        reachable: true,
        latency: Duration(milliseconds: a),
      ),
      UpdateSource.github: NetworkObservation(
        reachable: true,
        latency: Duration(milliseconds: g),
      ),
    };

    test('简体中文 + 中国大陆时区选 AtomGit', () {
      final d = UpdateRegionResolver.decide(
        device: _device(),
        preference: UpdateSourcePreference.auto,
        network: both(),
      );
      expect(d.source, UpdateSource.atomgit);
      expect(
        d.score,
        greaterThanOrEqualTo(UpdateRegionResolver.atomgitThreshold),
      );
      expect(d.reasons.join(' '), contains('AtomGit'));
    });

    test('英文 + 美国时区与网络选 GitHub', () {
      final d = UpdateRegionResolver.decide(
        device: _device(
          locale: 'en-US',
          zone: 'America/New_York',
          offset: -300,
        ),
        preference: UpdateSourcePreference.auto,
        network: both(),
      );
      expect(d.source, UpdateSource.github);
    });

    test('只显示 CST 且 UTC+8 时按中国时区处理', () {
      final d = UpdateRegionResolver.decide(
        device: _device(locale: 'en-US', zone: 'CST', offset: 480),
        preference: UpdateSourcePreference.auto,
        network: both(),
      );
      expect(d.source, UpdateSource.atomgit);
    });

    test('中文用户在国外且两个源都快时默认 GitHub', () {
      final d = UpdateRegionResolver.decide(
        device: _device(
          locale: 'zh-CN',
          zone: 'America/Los_Angeles',
          offset: -480,
        ),
        preference: UpdateSourcePreference.auto,
        network: both(),
      );
      expect(d.source, UpdateSource.github);
    });

    test('中文用户在国外但 AtomGit 明显更快时选 AtomGit', () {
      final d = UpdateRegionResolver.decide(
        device: _device(
          locale: 'zh-CN',
          zone: 'America/Los_Angeles',
          offset: -480,
        ),
        preference: UpdateSourcePreference.auto,
        network: both(a: 80, g: 780),
      );
      expect(d.source, UpdateSource.atomgit);
    });

    test('网络可达性优先于语言：GitHub 被阻断时选 AtomGit', () {
      final d = UpdateRegionResolver.decide(
        device: _device(
          locale: 'en-US',
          zone: 'America/New_York',
          offset: -300,
        ),
        preference: UpdateSourcePreference.auto,
        network: {
          UpdateSource.atomgit: const NetworkObservation(
            reachable: true,
            latency: Duration(milliseconds: 180),
          ),
          UpdateSource.github: const NetworkObservation(reachable: false),
        },
      );
      expect(d.source, UpdateSource.atomgit);
      expect(d.reasons.join(' '), contains('不可达'));
    });

    test('网络可达性优先于语言：AtomGit 被阻断时选 GitHub', () {
      final d = UpdateRegionResolver.decide(
        device: _device(),
        preference: UpdateSourcePreference.auto,
        network: {
          UpdateSource.atomgit: const NetworkObservation(reachable: false),
          UpdateSource.github: const NetworkObservation(
            reachable: true,
            latency: Duration(milliseconds: 260),
          ),
        },
      );
      expect(d.source, UpdateSource.github);
    });

    test('英文环境在 GitHub 响应更快时选 GitHub', () {
      final d = UpdateRegionResolver.decide(
        device: _device(
          locale: 'en-US',
          zone: 'America/New_York',
          offset: -300,
        ),
        preference: UpdateSourcePreference.auto,
        network: both(a: 700, g: 100),
      );
      expect(d.source, UpdateSource.github);
    });

    test('新加坡中文环境使用 UTC+8 但时区名称不属中国大陆，默认 GitHub', () {
      final d = UpdateRegionResolver.decide(
        device: _device(locale: 'zh-SG', zone: 'Asia/Singapore', offset: 480),
        preference: UpdateSourcePreference.auto,
        network: both(),
      );
      expect(d.source, UpdateSource.github);
    });

    test('手动选择压倒语言时区网络', () {
      final d = UpdateRegionResolver.decide(
        device: _device(),
        preference: UpdateSourcePreference.github,
      );
      expect(d.source, UpdateSource.github);
      expect(d.manual, isTrue);
      expect(d.reasons.single, contains('手动'));
    });
  });

  group('Release 解析', () {
    test('GitHub 字段、摘要与附件', () {
      final r = parseGithubRelease(_ghJson())!;
      expect(r.source, UpdateSource.github);
      expect(r.version.toString(), '5.1.0');
      expect(r.notes, contains('新增自动更新'));
      expect(r.assets.single.sha256, _shaA);
      expect(r.assets.single.size, 4);
      expect(r.assetFor(_device())!.name, _androidAssets[0]);
    });

    test('AtomGit v2 字段、links 附件与稳定版挑选', () {
      final r = parseAtomgitLatestRelease({
        'content': [
          {
            'tag_name': 'v5.2.0',
            'name': 'v5.2.0',
            'description': '预发布',
            'created_at': '2026-12-22T00:00:00+08:00',
            'release_status': 1,
            'assets': {'links': []},
          },
          {
            'tag_name': 'v5.3.0-rc.1',
            'name': 'v5.3.0-rc.1',
            'description': 'RC',
            'release_status': 2,
            'assets': {'links': []},
          },
          (_atomJson(tag: 'v5.1.0')['content']! as List).first,
        ],
      })!;
      expect(r.source, UpdateSource.atomgit);
      expect(r.tagName, 'v5.1.0');
      expect(r.assets.single.url.host, 'gitcode.com');
      expect(r.assets.single.sha256, _shaA);
      expect(r.assets.single.size, isNull);
      expect(r.notes, contains('新增自动更新'));
      expect(r.assetFor(_device())!.name, _androidAssets[0]);
      expect(r.publishedAt?.toUtc().year, 2026);
    });

    test('AtomGit 空发行版列表返回 null，格式异常抛出', () {
      expect(parseAtomgitLatestRelease({'content': []}), isNull);
      expect(() => parseAtomgitLatestRelease('oops'), throwsFormatException);
    });
  });

  group('更新客户端网络行为', () {
    test('GitHub 与 AtomGit 均能获取到发行版', () async {
      final client = UpdateClient(
        client: MockClient((request) async {
          if (request.url.host == 'api.github.com') {
            return _jsonResponse(_ghJson());
          }
          if (request.url.host == 'web-api.atomgit.com') {
            return _jsonResponse(_atomJson());
          }
          return http.Response('not found', 404);
        }),
      );
      final gh = await client.fetchLatest(UpdateSource.github);
      final atom = await client.fetchLatest(UpdateSource.atomgit);
      expect(gh.release!.tagName, 'v5.1.0');
      expect(gh.reachable, isTrue);
      expect(gh.error, isNull);
      expect(atom.release!.tagName, 'v5.1.0');
      expect(atom.reachable, isTrue);
      expect(
        client.endpointFor(UpdateSource.atomgit).host,
        'web-api.atomgit.com',
      );
    });

    test('HTTP 429 属于服务可达但本次无数据', () async {
      final client = UpdateClient(
        client: MockClient(
          (request) async => _jsonResponse({'error': 'rate limited'}, 429),
        ),
      );
      final attempt = await client.fetchLatest(UpdateSource.atomgit);
      expect(attempt.reachable, isTrue);
      expect(attempt.release, isNull);
      expect(attempt.error, contains('频繁'));
    });

    test('网络异常记为不可达', () async {
      final client = UpdateClient(
        client: MockClient(
          (request) async => throw const SocketException('offline'),
        ),
      );
      final attempt = await client.fetchLatest(UpdateSource.github);
      expect(attempt.reachable, isFalse);
      expect(attempt.release, isNull);
      expect(attempt.error, isNotNull);
    });
  });

  group('控制器：检查、回退与自动提示', () {
    MockClient feedClient({
      int ghStatus = 200,
      int atomStatus = 200,
      String tag = 'v5.1.0',
    }) => MockClient((request) async {
      if (request.url.host == 'api.github.com') {
        return _jsonResponse(_ghJson(tag: tag), ghStatus);
      }
      if (request.url.host == 'web-api.atomgit.com') {
        return _jsonResponse(_atomJson(tag: tag), atomStatus);
      }
      return http.Response('not found', 404);
    });

    test('中国环境自动选择 AtomGit 并发现新版本', () async {
      final c = AppUpdateController(
        client: UpdateClient(client: feedClient()),
        loadDevice: () async => _device(),
      );
      await c.check(preference: UpdateSourcePreference.auto);
      expect(c.phase, UpdatePhase.available);
      expect(c.decision!.source, UpdateSource.atomgit);
      expect(c.latestRelease!.source, UpdateSource.atomgit);
      expect(c.isUpdateAvailable, isTrue);
      expect(c.asset!.name, _androidAssets[0]);
      expect(c.shouldPromptUpdate, isFalse);
      c.dispose();
    });

    test('国际环境自动选择 GitHub', () async {
      final c = AppUpdateController(
        client: UpdateClient(client: feedClient()),
        loadDevice: () async =>
            _device(locale: 'en-US', zone: 'America/New_York', offset: -300),
      );
      await c.check(preference: UpdateSourcePreference.auto);
      expect(c.decision!.source, UpdateSource.github);
      expect(c.latestRelease!.source, UpdateSource.github);
      expect(c.phase, UpdatePhase.available);
      c.dispose();
    });

    test('AtomGit 暂无发行版时自动回退 GitHub 并说明原因', () async {
      final c = AppUpdateController(
        client: UpdateClient(client: feedClient(atomStatus: 429)),
        loadDevice: () async => _device(),
      );
      await c.check(preference: UpdateSourcePreference.auto);
      expect(c.phase, UpdatePhase.available);
      expect(c.latestRelease!.source, UpdateSource.github);
      expect(c.decision!.source, UpdateSource.github);
      expect(c.decision!.reasons.join(' '), contains('回退'));
      c.dispose();
    });

    test('手动指定 AtomGit 失败时不悄悄换源', () async {
      var requests = 0;
      final c = AppUpdateController(
        client: UpdateClient(
          client: MockClient((request) async {
            requests++;
            return _jsonResponse({'error': 'rate limited'}, 429);
          }),
        ),
        loadDevice: () async => _device(),
      );
      await c.check(preference: UpdateSourcePreference.atomgit);
      expect(requests, 1);
      expect(c.phase, UpdatePhase.error);
      expect(c.errorMessage, contains('AtomGit'));
      c.dispose();
    });

    test('最新版本等于当前版本时显示已是最新', () async {
      final c = AppUpdateController(
        client: UpdateClient(client: feedClient(tag: 'v5.0.3')),
        loadDevice: () async => _device(),
      );
      await c.check(preference: UpdateSourcePreference.auto);
      expect(c.phase, UpdatePhase.upToDate);
      expect(c.isUpdateAvailable, isFalse);
      c.dispose();
    });

    test('自动检查发现更新时只弹一次提示', () async {
      final c = AppUpdateController(
        client: UpdateClient(client: feedClient()),
        loadDevice: () async => _device(),
      );
      await c.check(preference: UpdateSourcePreference.auto, automatic: true);
      expect(c.shouldPromptUpdate, isTrue);
      final prompt = c.takePrompt();
      expect(prompt?.release.version.toString(), '5.1.0');
      expect(c.shouldPromptUpdate, isFalse);
      expect(c.takePrompt(), isNull);
      c.dispose();
    });

    test('调试构建自动检查直接跳过，不发出请求', () async {
      var requests = 0;
      final c = AppUpdateController(
        client: UpdateClient(
          client: MockClient((request) async {
            requests++;
            return _jsonResponse(_ghJson());
          }),
        ),
        loadDevice: () async => _device(debug: true),
      );
      await c.check(preference: UpdateSourcePreference.auto, automatic: true);
      expect(requests, 0);
      expect(c.phase, UpdatePhase.idle);
      c.dispose();
    });
  });

  group('控制器：下载校验与安装', () {
    late Directory tempDir;
    final apkBytes = List<int>.generate(4096, (i) => i % 251);
    final apkSha = sha256.convert(apkBytes).toString();

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('gridnova_update_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    AppUpdateController build({
      String? sha,
      int? declaredSize,
      UpdateInstallOutcome installResult = UpdateInstallOutcome.started,
      List<String>? calls,
    }) {
      final assets = [
        {
          'name': _androidAssets[0],
          'browser_download_url': 'https://downloads.example.test/app.apk',
          'size': declaredSize ?? apkBytes.length,
          'digest': 'sha256:${sha ?? apkSha}',
        },
      ];
      return AppUpdateController(
        client: UpdateClient(
          client: MockClient((request) async {
            if (request.url.host == 'api.github.com') {
              return _jsonResponse(_ghJson(assets: assets));
            }
            if (request.url.host == 'web-api.atomgit.com') {
              return _jsonResponse(_atomJson());
            }
            if (request.url.host == 'downloads.example.test') {
              return http.Response.bytes(
                apkBytes,
                200,
                headers: {'content-length': '${apkBytes.length}'},
              );
            }
            return http.Response('not found', 404);
          }),
        ),
        loadDevice: () async =>
            _device(locale: 'en-US', zone: 'America/New_York', offset: -300),
        loadDirectory: () async => tempDir,
        installApk: (path) async {
          calls?.add(path);
          return installResult;
        },
      );
    }

    test('下载 APK，校验 SHA-256 后调起系统安装', () async {
      final calls = <String>[];
      final c = build(calls: calls);
      await c.check(preference: UpdateSourcePreference.auto);
      expect(c.canInstallInApp, isTrue);
      await c.downloadUpdate();
      expect(c.phase, UpdatePhase.readyToInstall);
      expect(c.errorMessage, isNull);
      expect(c.needsInstallPermission, isFalse);
      expect(calls, hasLength(1));
      expect(
        calls.single.replaceAll('\\', '/'),
        contains('/updates/${_androidAssets[0]}'),
      );
      expect(await File(calls.single).readAsBytes(), apkBytes);
      expect(c.message, contains('系统安装'));
      c.dispose();
    });

    test('摘要不符时拒绝安装并清理下载文件', () async {
      final calls = <String>[];
      final c = build(sha: _shaB, calls: calls);
      await c.check(preference: UpdateSourcePreference.auto);
      await c.downloadUpdate();
      expect(c.phase, UpdatePhase.error);
      expect(c.errorMessage, contains('校验失败'));
      expect(calls, isEmpty);
      final dir = Directory('${tempDir.path}${Platform.pathSeparator}updates');
      final files = await dir.list().where((e) => e is File).toList();
      expect(files, isEmpty);
      c.dispose();
    });

    test('下载大小不符时拒绝安装', () async {
      final calls = <String>[];
      final c = build(declaredSize: apkBytes.length + 1, calls: calls);
      await c.check(preference: UpdateSourcePreference.auto);
      await c.downloadUpdate();
      expect(c.phase, UpdatePhase.error);
      expect(c.errorMessage, contains('大小不符'));
      expect(calls, isEmpty);
      c.dispose();
    });

    test('缺少未知来源权限时提示用户授权并可继续安装', () async {
      final calls = <String>[];
      final c = build(
        installResult: UpdateInstallOutcome.permissionRequired,
        calls: calls,
      );
      await c.check(preference: UpdateSourcePreference.auto);
      await c.downloadUpdate();
      expect(c.phase, UpdatePhase.readyToInstall);
      expect(c.needsInstallPermission, isTrue);
      expect(c.message, contains('允许本应用安装未知来源应用'));
      expect(calls, hasLength(1));
      await c.installDownloaded();
      expect(calls, hasLength(2));
      c.dispose();
    });

    test('调试构建允许检查但不允许应用内覆盖安装', () async {
      final c = AppUpdateController(
        client: UpdateClient(
          client: MockClient((request) async {
            if (request.url.host == 'api.github.com') {
              return _jsonResponse(_ghJson());
            }
            if (request.url.host == 'web-api.atomgit.com') {
              return _jsonResponse(_atomJson());
            }
            return http.Response('not found', 404);
          }),
        ),
        loadDevice: () async => _device(debug: true),
        loadDirectory: () async => tempDir,
        installApk: (_) async => UpdateInstallOutcome.started,
      );
      await c.check(preference: UpdateSourcePreference.auto);
      expect(c.phase, UpdatePhase.available);
      expect(c.canInstallInApp, isFalse);
      c.dispose();
    });
  });

  group('更新偏好持久化', () {
    test('旧版设置缺字段时使用默认开启自动检查与自动更新源', () {
      final s = AppSettings.fromJson(const {});
      expect(s.autoCheckUpdates, isTrue);
      expect(s.updateSource, 'auto');
    });

    test('更新偏好可往返序列化并拒绝未知更新源', () {
      const s = AppSettings(autoCheckUpdates: false, updateSource: 'atomgit');
      final restored = AppSettings.fromJson(s.toJson());
      expect(restored.autoCheckUpdates, isFalse);
      expect(restored.updateSource, 'atomgit');
      expect(
        AppSettings.fromJson({'updateSource': 'evil'}).updateSource,
        'auto',
      );
      expect(
        UpdateSourcePreference.fromStorage('github'),
        UpdateSourcePreference.github,
      );
    });
  });
}
