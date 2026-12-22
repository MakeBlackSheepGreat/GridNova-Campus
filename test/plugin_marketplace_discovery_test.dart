import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/plugins/marketplace/marketplace_discovery.dart';

void main() {
  test('旧设置缺 pluginMarketConfig 时回退官方双发现源、开启每日自动检查', () {
    final old = AppSettings.fromJson(const {'manualWeek': 3});
    expect(old.pluginMarketConfig, '{}');
    final config = PluginMarketplaceConfig.decode(old.pluginMarketConfig);
    expect(config.repositories.map((r) => r.id), [
      'official-github',
      'official-atomgit',
    ]);
    expect(config.repositories.every((r) => r.enabled), isTrue);
    expect(config.autoCheckEnabled, isTrue);
    expect(config.intervalMinutes, 1440);
    expect(config.lastCheckedAt, isNull);
    expect(config.isDue(DateTime(2026, 12, 22)), isTrue);
  });

  test('新增发现仓库仅接受 GitHub raw/AtomGit raw HTTPS，去重、启停、移除并持久编码往返', () {
    var c = PluginMarketplaceConfig.defaults;
    c = c.add(
      '社区扩展源',
      'https://raw.githubusercontent.com/example/plugins/main/catalog.json',
    );
    expect(c.repositories, hasLength(3));
    expect(c.repositories.last.name, '社区扩展源');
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
    ]) {
      expect(() => c.add('非法', bad), throwsFormatException, reason: bad);
    }
    expect(
      () => c.add(
        '',
        'https://raw.githubusercontent.com/example/new/main/catalog.json',
      ),
      throwsFormatException,
    );
    final custom = c.repositories.last.id;
    c = c.setEnabled(custom, false);
    expect(c.repositories.last.enabled, isFalse);
    final round = PluginMarketplaceConfig.decode(c.encode());
    expect(round.repositories.length, 3);
    expect(round.repositories.last.enabled, isFalse);
    expect(round.repositories.last.catalogUrl, c.repositories.last.catalogUrl);
    c = c.remove(custom);
    expect(c.repositories.map((r) => r.id), [
      'official-github',
      'official-atomgit',
    ]);
  });

  test('自动检查受开关、启用仓库、检查间隔与上次检查时间约束', () {
    final now = DateTime(2026, 12, 22, 12);
    final config = PluginMarketplaceConfig.defaults.copyWith(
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
    final decoded = PluginMarketplaceConfig.decode(
      config.copyWith(intervalMinutes: 10080).encode(),
    );
    expect(decoded.intervalMinutes, 10080);
    expect(decoded.lastCheckedAt, isNotNull);
  });
}
