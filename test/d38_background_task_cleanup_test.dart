import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/plugin_background_tasks.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('gridnova_task_cleanup_');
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

  PluginBackgroundTaskState task(String pluginId, String taskId) =>
      PluginBackgroundTaskState(
        pluginId: pluginId,
        taskId: taskId,
        flowId: 'sync',
        phase: PluginBackgroundTaskPhase.succeeded,
        totalSteps: 2,
        completedSteps: 2,
      );

  File taskFile() => File(
    '${root.path}${Platform.pathSeparator}'
    '${PluginBackgroundTaskRegistry.directoryName}${Platform.pathSeparator}'
    '${PluginBackgroundTaskRegistry.fileName}',
  );

  test('清空内存缓存后不再返回已删除任务文件中的记录', () async {
    final registry = PluginBackgroundTaskRegistry(dataDirProvider: () => root);
    await registry.write(task('cn.example.alpha', 'light'));
    await registry.write(task('cn.example.beta', 'full'));
    expect((await registry.list()).length, 2);

    registry.clearMemory();
    final file = taskFile();
    expect(await file.exists(), isTrue);
    // 「销毁本地数据」删除整个 plugin_tasks 目录，包括 .bak 恢复文件。
    await file.parent.delete(recursive: true);

    expect(await registry.list(), isEmpty);
  });

  test('清空内存缓存后仍能从磁盘恢复任务记录', () async {
    final registry = PluginBackgroundTaskRegistry(dataDirProvider: () => root);
    await registry.write(task('cn.example.alpha', 'light'));

    registry.clearMemory();

    final restored = await registry.list();
    expect(restored.single.pluginId, 'cn.example.alpha');
    expect(restored.single.taskId, 'light');
  });

  test('清除数据卸载只移除目标插件记录，保留其他插件状态', () async {
    final registry = PluginBackgroundTaskRegistry(dataDirProvider: () => root);
    await registry.write(task('cn.example.alpha', 'light'));
    await registry.write(task('cn.example.beta', 'full'));

    await registry.removePlugin('cn.example.alpha');

    final remaining = await registry.list();
    expect(remaining.single.pluginId, 'cn.example.beta');
    final reloaded = await PluginBackgroundTaskRegistry(
      dataDirProvider: () => root,
    ).list();
    expect(reloaded.single.pluginId, 'cn.example.beta');
  });
}
