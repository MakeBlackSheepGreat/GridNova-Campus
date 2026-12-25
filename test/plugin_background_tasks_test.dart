import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_background_tasks.dart';

void main() {
  test('宿主后台任务状态跨实例持久化，损坏文件按空状态失败关闭', () async {
    final dir = await Directory.systemTemp.createTemp('plugin_tasks_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final startedAt = DateTime.utc(2026, 12, 24, 10);
    final task = PluginBackgroundTaskState(
      pluginId: 'org.demo.bg',
      taskId: 'daily-check',
      flowId: 'bg',
      phase: PluginBackgroundTaskPhase.succeeded,
      completedSteps: 2,
      totalSteps: 2,
      startedAt: startedAt,
      finishedAt: startedAt.add(const Duration(seconds: 5)),
      updatedAt: startedAt.add(const Duration(seconds: 5)),
    );
    final registry = PluginBackgroundTaskRegistry(dataDirProvider: () => dir);
    await registry.write(task);

    final reloaded = await PluginBackgroundTaskRegistry(
      dataDirProvider: () => dir,
    ).read('org.demo.bg', 'daily-check');
    expect(reloaded?.phase, PluginBackgroundTaskPhase.succeeded);
    expect(reloaded?.progress, 1);
    expect(reloaded?.startedAt, startedAt);

    final file = File(
      '${dir.path}${Platform.pathSeparator}'
      '${PluginBackgroundTaskRegistry.directoryName}'
      '${Platform.pathSeparator}${PluginBackgroundTaskRegistry.fileName}',
    );
    expect(await file.exists(), isTrue);
    await registry.write(task.copyWith(completedSteps: 1));
    final backup = File('${file.path}.bak');
    expect(await backup.exists(), isTrue);

    await file.writeAsString('{invalid');
    final recovered = await PluginBackgroundTaskRegistry(
      dataDirProvider: () => dir,
    ).read('org.demo.bg', 'daily-check');
    expect(recovered?.phase, PluginBackgroundTaskPhase.succeeded);

    await backup.writeAsString('{invalid');
    final corrupt = PluginBackgroundTaskRegistry(dataDirProvider: () => dir);
    expect(await corrupt.list(), isEmpty);
  });
}
