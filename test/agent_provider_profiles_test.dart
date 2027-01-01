import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/agent/agent_key_vault.dart';
import 'package:gridnova_campus/plugins/agent/agent_provider_settings.dart';
import 'package:gridnova_campus/plugins/agent/agent_types.dart';
import 'package:gridnova_campus/ui/agent_workbench_page.dart';

class _NoopModelClient implements AgentModelClient {
  @override
  Future<AgentModelResponse> complete(AgentModelRequest request) async =>
      const AgentModelResponse(text: 'ok');
}

/// 展开「API 配置」卡片：列表与表单都只在展开后挂载。
Future<void> _expandApiConfig(WidgetTester tester) async {
  if (find.byKey(const ValueKey('agentFieldModel')).evaluate().isNotEmpty) {
    return;
  }
  await tester.ensureVisible(find.text('API 配置'));
  await tester.tap(find.text('API 配置'));
  await tester.pumpAndSettle();
}

const _modelField = ValueKey('agentFieldModel');

String _fieldValue(WidgetTester tester, Key key) =>
    tester.widget<TextField>(find.byKey(key)).controller?.text ?? '';

File _providersFile(Directory dir) => File(
  '${dir.path}${Platform.pathSeparator}agent_chats'
  '${Platform.pathSeparator}providers.json',
);

Future<Directory> _tempDir() async {
  final dir = await Directory.systemTemp.createTemp('agent_profiles_');
  addTearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });
  return dir;
}

void main() {
  test('旧版「每个提供商一份」的配置无损升级为列表，且升级-保存-再加载幂等', () async {
    final dir = await _tempDir();
    final file = _providersFile(dir);
    await file.parent.create(recursive: true);
    // 旧版本写出的文件：只有一个 profiles 映射，没有列表也没有选中项。
    await file.writeAsString(
      jsonEncode({
        'format': kAgentProviderSettingsFormat,
        'formatVersion': kAgentProviderSettingsVersion,
        'profiles': {
          'deepseek': {
            'protocol': 'anthropicMessages',
            'model': 'deepseek-v4-pro',
            'baseUrl': deepSeekAnthropicMessagesEndpoint,
            'deepThinking': true,
          },
          'anthropic': {
            'protocol': 'anthropicMessages',
            'model': 'claude-3-5-haiku-latest',
            'baseUrl': anthropicMessagesEndpoint,
          },
        },
      }),
    );

    final loaded = await FileAgentProviderSettingsStore(dir).load();
    expect(loaded.configs.map((config) => config.id), [
      'openai',
      'anthropic',
      'deepseek',
    ]);
    expect(loaded.activeProfileId, 'openai');
    expect(loaded.profileFor(AgentProvider.deepseek).model, 'deepseek-v4-pro');
    expect(
      loaded.profileFor(AgentProvider.deepseek).protocol,
      AgentProviderProtocol.anthropicMessages,
    );
    expect(loaded.profileFor(AgentProvider.deepseek).deepThinking, isTrue);
    // 旧文件里缺的提供商按内置默认补齐，不会丢失已有的那一份。
    expect(loaded.profileFor(AgentProvider.openai).baseUrl, openAiChatEndpoint);

    await FileAgentProviderSettingsStore(dir).save(loaded);
    final firstSave = await file.readAsString();
    expect(firstSave, contains(kAgentProviderSettingsFormat));
    expect(firstSave, contains('"profiles"'));
    expect(firstSave, contains('"apiProfiles"'));
    expect(firstSave, contains('"activeProfileId"'));
    expect(firstSave.toLowerCase(), isNot(contains('api_key')));
    expect(firstSave.toLowerCase(), isNot(contains('sk-')));

    // 再加载再保存必须逐字节一致：重复升级不会漂移。
    final reloaded = await FileAgentProviderSettingsStore(dir).load();
    expect(reloaded.configs.map((config) => config.id), [
      'openai',
      'anthropic',
      'deepseek',
    ]);
    expect(reloaded.activeProfileId, loaded.activeProfileId);
    await FileAgentProviderSettingsStore(dir).save(reloaded);
    expect(await file.readAsString(), firstSave);
  });

  test('同一提供商可存多条配置，当前选中项与旧版按提供商键一起落盘', () async {
    final dir = await _tempDir();
    final store = FileAgentProviderSettingsStore(dir);
    final base = AgentProviderSettings.defaults();
    const backup = AgentProviderProfile(
      provider: AgentProvider.deepseek,
      protocol: AgentProviderProtocol.openAiChat,
      model: 'deepseek-chat',
      baseUrl: deepSeekChatEndpoint,
    );
    final backupId = newAgentProviderConfigId(
      AgentProvider.deepseek,
      base.configs.map((config) => config.id),
    );
    expect(backupId, 'deepseek-2');
    final settings = base
        .withConfig(
          AgentProviderConfig(id: backupId, profile: backup, label: '备用 DeepSeek'),
        )
        .withActive(backupId);
    await store.save(settings);

    final reopened = await store.load();
    expect(reopened.configs, hasLength(4));
    expect(reopened.activeProfileId, 'deepseek-2');
    expect(reopened.activeConfig.label, '备用 DeepSeek');
    expect(reopened.activeConfig.model, 'deepseek-chat');
    expect(reopened.configById('deepseek')!.model, 'deepseek-flash');
    // 旧键仍按「提供商 → 当前那条」写出，旧读取路径拿到同一份端点。
    expect(reopened.profileFor(AgentProvider.deepseek).model, 'deepseek-chat');

    // 列表里的单条损坏只丢它自己，不影响其它配置。
    final raw =
        jsonDecode(await _providersFile(dir).readAsString()) as Map<String, Object?>;
    final list = (raw['apiProfiles']! as List).toList()
      ..add({'id': 'bad id!', 'provider': 'deepseek'})
      ..add({'id': 'no-provider', 'provider': 'nope'});
    raw['apiProfiles'] = list;
    await _providersFile(dir).writeAsString(jsonEncode(raw));
    final sanitized = await store.load();
    expect(sanitized.configs, hasLength(4));
    expect(sanitized.activeProfileId, 'deepseek-2');
  });

  test('配置列表至少保留一条，非法选中项与全损坏列表回退到内置默认', () {
    final single = AgentProviderSettings.fromJson({
      'apiProfiles': [
        {
          'id': 'deepseek',
          'label': '唯一配置',
          'provider': 'deepseek',
          'protocol': 'openAiChat',
          'model': 'deepseek-flash',
          'baseUrl': deepSeekChatEndpoint,
          'deepThinking': false,
        },
      ],
      'activeProfileId': 'missing-id',
    });
    expect(single.configs, hasLength(1));
    expect(single.activeProfileId, 'deepseek');
    expect(single.activeConfig.label, '唯一配置');
    expect(single.withoutConfig('deepseek').configs, hasLength(1));
    expect(single.withoutConfig('deepseek').activeProfileId, 'deepseek');

    final broken = AgentProviderSettings.fromJson({
      'apiProfiles': [
        {'id': 'x'},
        'not-a-map',
      ],
      'activeProfileId': 42,
    });
    expect(broken.configs, hasLength(3));
    expect(broken.activeProfileId, 'openai');
    expect(
      AgentProviderSettings.fromJson({'profiles': 'broken'}).configs,
      hasLength(3),
    );
    expect(AgentProviderSettings.fromJson(null).configs, hasLength(3));
    // 没有配置名时列表行回落到「提供商 · 模型」。
    expect(
      AgentProviderSettings.defaults().activeConfig.displayLabel,
      'OpenAI 兼容 · gpt-4o-mini',
    );
  });

  test('密钥按配置 id 保存，旧版按提供商的密钥在首条配置上兜底迁移', () async {
    final vault = MemoryAgentKeyVault();
    await vault.write(AgentProvider.openai, ' sk-legacy-openai ');
    final keys = AgentProfileKeyStore(vault);

    expect(await vault.readForProfile('openai'), isNull);
    expect(await keys.read('openai', AgentProvider.openai), 'sk-legacy-openai');
    // 首次读取后已迁移到配置名下，旧键位保留给仍按提供商取密钥的页面。
    expect(await vault.readForProfile('openai'), 'sk-legacy-openai');
    expect(await vault.read(AgentProvider.openai), 'sk-legacy-openai');

    await keys.write('openai-2', 'sk-second');
    expect(
      await keys.read('openai-2', AgentProvider.openai, allowProviderFallback: false),
      'sk-second',
    );
    // 同一提供商的第二条配置不承接旧键位，避免两条配置共用同一把密钥。
    expect(
      await keys.read('openai-2', AgentProvider.openai),
      'sk-second',
    );
    expect(
      await keys.read(
        'anthropic-9',
        AgentProvider.anthropic,
        allowProviderFallback: false,
      ),
      isNull,
    );

    await keys.write(
      'openai',
      'sk-updated',
      mirrorProvider: AgentProvider.openai,
    );
    expect(await vault.read(AgentProvider.openai), 'sk-updated');
    await keys.delete('openai', mirrorProvider: AgentProvider.openai);
    expect(await vault.readForProfile('openai'), isNull);
    expect(await vault.read(AgentProvider.openai), isNull);
  });

  testWidgets('工作台可把当前表单另存为新配置、切回旧配置并删除', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = MemoryAgentProviderSettingsStore();
    final vault = MemoryAgentKeyVault();
    await tester.pumpWidget(
      MaterialApp(
        home: AgentWorkbenchPage(
          client: _NoopModelClient(),
          keyVault: vault,
          providerSettingsStore: store,
          toolsOverride: AgentToolRegistry.empty,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _expandApiConfig(tester);
    expect(
      find.byKey(const ValueKey('agentProfileRow_openai')),
      findsOneWidget,
    );
    expect(_fieldValue(tester, _modelField), 'gpt-4o-mini');

    // 改模型名后另存为新配置：列表多一条，当前选中项换成新的那条。
    await tester.enterText(find.byKey(_modelField), 'gpt-4o');
    await tester.ensureVisible(find.byKey(const ValueKey('agentAddProfile')));
    await tester.tap(find.byKey(const ValueKey('agentAddProfile')));
    await tester.pumpAndSettle();
    var saved = await store.load();
    expect(saved.configs, hasLength(4));
    expect(saved.activeProfileId, 'openai-2');
    expect(saved.activeConfig.model, 'gpt-4o');
    expect(saved.activeConfig.label, 'OpenAI 兼容 · gpt-4o');
    // 另存为不改被复制的那条：原来的 openai 条目仍是它保存时的模型名。
    expect(saved.configById('openai')!.model, 'gpt-4o-mini');
    expect(find.text('OpenAI 兼容 · gpt-4o'), findsWidgets);

    // 点第一行切回原配置：表单与当前选中项都跟着换。
    await tester.ensureVisible(
      find.byKey(const ValueKey('agentProfileRow_openai')),
    );
    await tester.tap(find.byKey(const ValueKey('agentProfileRow_openai')));
    await tester.pumpAndSettle();
    saved = await store.load();
    expect(saved.activeProfileId, 'openai');
    expect(_fieldValue(tester, _modelField), 'gpt-4o-mini');

    // 删除刚建的那条：二次确认后才删。
    await tester.ensureVisible(
      find.byKey(const ValueKey('agentProfileDelete_openai-2')),
    );
    await tester.tap(find.byKey(const ValueKey('agentProfileDelete_openai-2')));
    await tester.pumpAndSettle();
    expect(find.text('删除这条 API 配置？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();
    saved = await store.load();
    expect(saved.configs, hasLength(3));
    expect(saved.configById('openai-2'), isNull);
  });

  testWidgets('只剩一条配置时拒绝删除，不弹确认框', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final single = AgentProviderSettings.fromJson({
      'apiProfiles': [
        {
          'id': 'deepseek',
          'label': '唯一配置',
          'provider': 'deepseek',
          'protocol': 'openAiChat',
          'model': 'deepseek-flash',
          'baseUrl': deepSeekChatEndpoint,
          'deepThinking': false,
        },
      ],
      'activeProfileId': 'deepseek',
    });
    final store = MemoryAgentProviderSettingsStore(single);
    await tester.pumpWidget(
      MaterialApp(
        home: AgentWorkbenchPage(
          client: _NoopModelClient(),
          keyVault: MemoryAgentKeyVault(),
          providerSettingsStore: store,
          toolsOverride: AgentToolRegistry.empty,
        ),
      ),
    );
    await tester.pumpAndSettle();
    // 副标题前面加了「Agent 工作台 · 」作用域说明，改用包含匹配。
    expect(find.textContaining('唯一配置'), findsWidgets);
    await _expandApiConfig(tester);
    await tester.ensureVisible(
      find.byKey(const ValueKey('agentProfileDelete_deepseek')),
    );
    await tester.tap(find.byKey(const ValueKey('agentProfileDelete_deepseek')));
    await tester.pumpAndSettle();
    expect(find.text('删除这条 API 配置？'), findsNothing);
    expect(find.text('至少保留一条 API 配置，无法删除最后一条'), findsOneWidget);
    expect((await store.load()).configs, hasLength(1));
  });
}
