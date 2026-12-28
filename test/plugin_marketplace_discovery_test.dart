import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/marketplace/marketplace_discovery.dart';

void main() {
  test('旧设置缺 pluginMarketConfig 时默认市场为空并保持自动检查设置', () {
    final old = AppSettings.fromJson(const {'manualWeek': 3});
    expect(old.pluginMarketConfig, '{}');
    final config = PluginMarketplaceConfig.decode(old.pluginMarketConfig);
    expect(config.repositories, isEmpty);
    expect(PluginMarketplaceConfig.defaults.repositories, isEmpty);
    expect(config.autoCheckEnabled, isTrue);
    expect(config.intervalMinutes, 1440);
    expect(config.lastCheckedAt, isNull);
    expect(config.isDue(DateTime(2026, 12, 22)), isFalse);
  });

  test('新增发现仓库接受 raw 清单与 GitHub/AtomGit 仓库链接，去重、启停、移除并持久编码往返', () {
    var c = PluginMarketplaceConfig.defaults;
    c = c.add(
      '社区扩展源',
      'https://raw.githubusercontent.com/example/plugins/main/catalog.json',
    );
    expect(c.repositories, hasLength(1));
    expect(c.repositories.single.name, '社区扩展源');
    expect(
      () => c.add(
        '重复',
        'https://raw.githubusercontent.com/example/plugins/main/catalog.json',
      ),
      throwsFormatException,
    );
    for (final bad in [
      'http://raw.githubusercontent.com/a/b/catalog.json',
      'https://evil.example/catalog.json',
      'https://user:pass@raw.githubusercontent.com/a/b/catalog.json',
      'https://raw.githubusercontent.com/a/b/catalog.json#x',
      'https://api.atomgit.com/a?x=1#frag',
      'https://raw.githubusercontent.com/a/b/main/other.json',
      'https://api.atomgit.com/api/v5/repos/a/b/raw/other.json',
      'https://api.atomgit.com/api/v5/repos/a/b/raw/catalog.json?ref=',
      'https://github.com/a/b/issues',
      'https://atomgit.com/a/b/pulls',
    ]) {
      expect(() => c.add('非法', bad), throwsFormatException, reason: bad);
    }
    final namedByLink = c.add('', 'https://github.com/example/new');
    expect(namedByLink.repositories.last.name, 'example/new');
    expect(
      namedByLink.repositories.last.catalogUrl,
      'https://raw.githubusercontent.com/example/new/HEAD/catalog.json',
    );
    final custom = c.repositories.last.id;
    c = c.setEnabled(custom, false);
    expect(c.repositories.last.enabled, isFalse);
    final round = PluginMarketplaceConfig.decode(c.encode());
    expect(round.repositories.length, 1);
    expect(round.repositories.last.enabled, isFalse);
    expect(round.repositories.last.catalogUrl, c.repositories.last.catalogUrl);
    c = c.remove(custom);
    expect(c.repositories, isEmpty);
    expect(PluginMarketplaceConfig.decode(c.encode()).repositories, isEmpty);
  });

  test('仓库根、tree 分支与子目录链接都转换为对应 catalog.json 地址', () {
    var c = PluginMarketplaceConfig.defaults;
    c = c.add('GitHub 根', 'https://github.com/example/plugins.git');
    expect(
      c.repositories.last.catalogUrl,
      'https://raw.githubusercontent.com/example/plugins/HEAD/catalog.json',
    );
    c = c.add('GitHub 分支', 'https://github.com/example/plugins/tree/dev/tools');
    expect(
      c.repositories.last.catalogUrl,
      'https://raw.githubusercontent.com/example/plugins/dev/tools/catalog.json',
    );
    c = c.add('AtomGit 根', 'https://atomgit.com/example/plugins');
    expect(
      c.repositories.last.catalogUrl,
      'https://api.atomgit.com/api/v5/repos/example/plugins/raw/catalog.json',
    );
    c = c.add('AtomGit 分支', 'https://atomgit.com/example/plugins/tree/main');
    expect(
      c.repositories.last.catalogUrl,
      'https://api.atomgit.com/api/v5/repos/example/plugins/raw/catalog.json?ref=main',
    );
  });

  test('仓库链接与等价的 raw 清单地址按规范化结果去重', () {
    final c = PluginMarketplaceConfig.defaults.add(
      'GitHub 仓库',
      'https://github.com/example/plugins',
    );
    expect(
      () => c.add(
        '重复',
        'https://raw.githubusercontent.com/example/plugins/HEAD/catalog.json',
      ),
      throwsFormatException,
    );
  });

  test('发现仓库名称可用市场声明名回写', () {
    final c = PluginMarketplaceConfig.defaults.add(
      '',
      'https://github.com/example/plugins',
    );
    final renamed = c.rename(c.repositories.single.id, '示例插件市场');
    expect(renamed.repositories.single.name, '示例插件市场');
    expect(
      renamed.repositories.single.catalogUrl,
      c.repositories.single.catalogUrl,
    );
  });

  test('旧版已保存的官方与自定义来源全部保留，不按 id 丢弃用户源', () {
    final legacy = jsonEncode({
      'repositories': [
        {
          'id': 'official-github',
          'name': '旧版校本市场（GitHub）',
          'catalogUrl':
              'https://raw.githubusercontent.com/legacy-org/campus-plugins/main/catalog.json',
          'enabled': true,
        },
        {
          'id': 'official-atomgit',
          'name': '旧版校本市场（AtomGit）',
          'catalogUrl':
              'https://api.atomgit.com/api/v5/repos/legacy-org/campus-plugins/raw/catalog.json?ref=main',
          'enabled': true,
        },
        {
          'id': 'custom-1',
          'name': '社区扩展源',
          'catalogUrl':
              'https://raw.githubusercontent.com/example/plugins/main/catalog.json',
          'enabled': true,
        },
      ],
      'autoCheckEnabled': true,
      'intervalMinutes': 1440,
    });
    final config = PluginMarketplaceConfig.decode(legacy);
    expect(config.repositories.map((r) => r.id), [
      'official-github',
      'official-atomgit',
      'custom-1',
    ]);
    expect(config.repositories[0].name, '旧版校本市场（GitHub）');
    expect(config.repositories[1].name, '旧版校本市场（AtomGit）');
    expect(config.repositories[1].catalogUrl, contains('api.atomgit.com'));
    expect(config.repositories.first.enabled, isTrue);
    expect(config.repositories.last.name, '社区扩展源');
    final round = PluginMarketplaceConfig.decode(config.encode());
    expect(round.repositories.map((r) => r.id), [
      'official-github',
      'official-atomgit',
      'custom-1',
    ]);
  });

  test('仅保存 GitHub 来源时保留原来源，清空仓库后不会回填默认源', () {
    final legacy = jsonEncode({
      'repositories': [
        {
          'id': 'official-github',
          'name': '已保存的发现源',
          'catalogUrl':
              'https://raw.githubusercontent.com/legacy-org/campus-plugins/main/catalog.json',
          'enabled': true,
        },
      ],
      'autoCheckEnabled': true,
      'intervalMinutes': 1440,
    });
    final config = PluginMarketplaceConfig.decode(legacy);
    expect(config.repositories, hasLength(1));
    expect(
      config.repositories.single.catalogUrl,
      contains('raw.githubusercontent.com/legacy-org/campus-plugins'),
    );
    final removed = config.remove(config.repositories.single.id);
    final decoded = PluginMarketplaceConfig.decode(removed.encode());
    expect(decoded.repositories, isEmpty);
    expect(decoded.autoCheckEnabled, isTrue);
  });

  test('损坏配置回退为空市场，非法仓库条目被忽略且合法条目保留', () {
    expect(PluginMarketplaceConfig.decode('not-json').repositories, isEmpty);
    expect(PluginMarketplaceConfig.decode('[]').repositories, isEmpty);
    final mixed = jsonEncode({
      'repositories': [
        {
          'id': 'bad',
          'name': '非法源',
          'catalogUrl': 'http://evil.example/catalog.json',
          'enabled': true,
        },
        {
          'id': 'ok',
          'name': '社区源',
          'catalogUrl':
              'https://raw.githubusercontent.com/example/plugins/main/catalog.json',
          'enabled': true,
        },
      ],
      'intervalMinutes': 999999,
    });
    final decoded = PluginMarketplaceConfig.decode(mixed);
    expect(decoded.repositories.map((r) => r.id), ['ok']);
    expect(decoded.intervalMinutes, 1440);
  });

  test('自动检查受开关、启用仓库、检查间隔与上次检查时间约束', () {
    final now = DateTime(2026, 12, 22, 12);
    final base = PluginMarketplaceConfig.defaults.add(
      '社区扩展源',
      'https://raw.githubusercontent.com/example/plugins/main/catalog.json',
    );
    final config = base.copyWith(
      intervalMinutes: 360,
      lastCheckedAt: now.subtract(const Duration(hours: 5)),
    );
    expect(config.isDue(now), isFalse);
    expect(
      config
          .copyWith(lastCheckedAt: now.subtract(const Duration(hours: 6)))
          .isDue(now),
      isTrue,
    );
    expect(config.copyWith(autoCheckEnabled: false).isDue(now), isFalse);
    final noneEnabled = config.copyWith(
      repositories: [
        for (final r in config.repositories)
          PluginDiscoveryRepository(
            id: r.id,
            name: r.name,
            catalogUrl: r.catalogUrl,
            enabled: false,
          ),
      ],
    );
    expect(noneEnabled.isDue(now), isFalse);
    expect(PluginMarketplaceConfig.defaults.isDue(now), isFalse);
    final decoded = PluginMarketplaceConfig.decode(
      config.copyWith(intervalMinutes: 10080).encode(),
    );
    expect(decoded.intervalMinutes, 10080);
    expect(decoded.lastCheckedAt, isNotNull);
  });
}
