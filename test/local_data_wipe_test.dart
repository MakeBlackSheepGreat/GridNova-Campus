import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/local_data_wipe.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('gridnova_wipe_test_');
  });

  tearDown(() async {
    if (await root.exists()) {
      try {
        await root.delete(recursive: true);
      } on FileSystemException {
        // 测试目录清理失败不影响断言结果。
      }
    }
  });

  Future<File> writeFile(String relative, String content) async {
    final file = File('${root.path}${Platform.pathSeparator}$relative');
    await file.parent.create(recursive: true);
    await file.writeAsString(content);
    return file;
  }

  test('清理白名单内的保险库、插件与 Agent 数据，保留未知文件', () async {
    await writeFile('vault.sbk', 'vault');
    await writeFile('vault.sbk.bak', 'backup');
    await writeFile('vault.sbk.tmp', 'tmp');
    await writeFile('plugin_sessions.sbk', 'sessions');
    await writeFile('plugin_sessions.sbk.bak', 'sessions-backup');
    await writeFile('open_count', '3');
    await writeFile('open_count.tmp', '4');
    await writeFile('device_key.b64', 'key');
    await writeFile('agent_api_key.deepseek.txt', 'secret');
    await writeFile('agent_api_key.openai.txt', 'secret');
    await writeFile(
      'plugin_state${Platform.pathSeparator}cn.swust.campus${Platform.pathSeparator}state.json',
      '{}',
    );
    await writeFile(
      'plugin_store${Platform.pathSeparator}marketplace${Platform.pathSeparator}registry.json',
      '{}',
    );
    await writeFile('plugin_tasks${Platform.pathSeparator}tasks.json', '{}');
    await writeFile('agent_chats${Platform.pathSeparator}chats.json', '[]');
    final unrelated = await writeFile('user_notes.txt', 'keep me');

    final result = await LocalDataWipe.wipe(root);

    expect(result.complete, isTrue, reason: result.failureSummary);
    expect(
      result.removed,
      containsAll(<String>[
        'vault.sbk',
        'vault.sbk.bak',
        'vault.sbk.tmp',
        'plugin_sessions.sbk',
        'plugin_sessions.sbk.bak',
        'open_count',
        'open_count.tmp',
        'device_key.b64',
        'agent_api_key.deepseek.txt',
        'agent_api_key.openai.txt',
        'plugin_state',
        'plugin_store',
        'plugin_tasks',
        'agent_chats',
      ]),
    );
    expect(await unrelated.exists(), isTrue);
    expect(
      Directory(
        '${root.path}${Platform.pathSeparator}plugin_state',
      ).existsSync(),
      isFalse,
    );
    expect(
      Directory(
        '${root.path}${Platform.pathSeparator}plugin_store',
      ).existsSync(),
      isFalse,
    );
  });

  test('不存在的根目录返回空清理结果', () async {
    final missing = Directory(
      '${root.path}${Platform.pathSeparator}not_created',
    );
    final result = await LocalDataWipe.wipe(missing);

    expect(result.complete, isTrue);
    expect(result.removed, isEmpty);
    expect(result.absent, contains('vault.sbk'));
  });

  test('根路径是普通文件时拒绝清理并报告失败', () async {
    final file = await writeFile('not_a_dir', 'x');
    final result = await LocalDataWipe.wipe(Directory(file.path));

    expect(result.complete, isFalse);
    expect(result.failures.single.name, '数据根目录');
    expect(await file.exists(), isTrue);
  });

  test('插件状态目录内的隔离暂存目录一并清理', () async {
    await writeFile(
      'plugin_state${Platform.pathSeparator}.plugin_purge'
          '${Platform.pathSeparator}cn.swust.campus${Platform.pathSeparator}staged'
          '${Platform.pathSeparator}state.json',
      '{}',
    );

    final result = await LocalDataWipe.wipe(root);

    expect(result.complete, isTrue, reason: result.failureSummary);
    expect(result.removed, contains('plugin_state'));
    expect(
      Directory(
        '${root.path}${Platform.pathSeparator}plugin_state',
      ).existsSync(),
      isFalse,
    );
  });

  test('符号链接只删除链接本身，不删除链接目标', () async {
    final target = await Directory(
      '${root.path}${Platform.pathSeparator}outside_target',
    ).create();
    final keep = File('${target.path}${Platform.pathSeparator}keep.txt');
    await keep.writeAsString('keep');
    final link = Link('${root.path}${Platform.pathSeparator}plugin_store');
    try {
      await link.create(target.path);
    } on FileSystemException {
      // Windows 未开启开发者模式时无法创建符号链接，跳过该场景。
      return;
    }

    final result = await LocalDataWipe.wipe(root);

    expect(result.complete, isTrue, reason: result.failureSummary);
    expect(result.removed, contains('plugin_store'));
    expect(await link.exists(), isFalse);
    expect(await keep.exists(), isTrue);
  });
}
