/// 插件自描述元数据：功能类型决定“是什么”，所属分类决定“归到哪里”。
library;

enum PluginFunctionType {
  page('page', '页面'),
  settings('settings', '设置'),
  dataSource('dataSource', '数据源'),
  automation('automation', '自动化'),
  integration('integration', '集成'),
  developer('developer', '开发工具'),
  unspecified('unspecified', '未声明');

  const PluginFunctionType(this.wireName, this.label);
  final String wireName;
  final String label;
  static PluginFunctionType? fromWire(String value) {
    for (final item in values) {
      if (item.wireName == value) return item;
    }
    return null;
  }
}

enum PluginCategory {
  learning('learning', '学习'),
  academics('academics', '教务'),
  campus('campus', '校园'),
  appearance('appearance', '外观'),
  tools('tools', '效率工具'),
  system('system', '系统'),
  development('development', '开发'),
  unspecified('unspecified', '未分类');

  const PluginCategory(this.wireName, this.label);
  final String wireName;
  final String label;
  static PluginCategory? fromWire(String value) {
    for (final item in values) {
      if (item.wireName == value) return item;
    }
    return null;
  }
}
