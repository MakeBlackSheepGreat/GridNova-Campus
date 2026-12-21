/// 格新校园的生产插件主干树（Phase 1 起步）。
///
/// 目前先接入「调试 → 抓取信息」：默认隐藏，需要时可通过
/// appPlugins.setEnabled(fetchCapturePluginId, true) 打开。
library;

import 'plugin_kernel.dart';

/// 调试面板 / 抓取快照落盘的插件 id。
const String fetchCapturePluginId = 'debug.fetchCapture';

/// 调试版里「抓取信息」默认也关闭，避免默认把抓取到的页面与会话写到明文目录。
const Map<String, bool> _defaultOverrides = {
  '$fetchCapturePluginId.enabled': false,
};

/// 应用级插件内核（单例）。
final PluginKernel appPlugins = PluginKernel(
  roots: [
    gridModule(
      'debug',
      '调试',
      group: '开发',
      description: '仅调试构建可见的开发工具',
      children: [
        gridFeature(
          fetchCapturePluginId,
          '抓取信息',
          description: '调试面板：把抓取快照与会话导出，供 adb 拉取分析',
        ),
        gridFeature(
          'debug.fetchCapture.directory',
          '调试目录',
          requires: [fetchCapturePluginId],
          description: '把调试录制目录地址显示在设置页',
        ),
      ],
    ),
  ],
  store: MemoryFlagStore(_defaultOverrides),
);

/// 抓取信息相关入口是否可见 / 录制器是否启用。
bool get fetchCaptureEnabled => appPlugins.isEnabled(fetchCapturePluginId);

/// 打开或关闭抓取信息功能（开发者选项 / 后续设置页开关调用）。
Future<void> setFetchCaptureEnabled(bool value) =>
    appPlugins.setEnabled(fetchCapturePluginId, value);
