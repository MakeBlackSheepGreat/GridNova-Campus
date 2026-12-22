/// 宿主与更新大插件共享的命令契约。
///
/// 宿主不读取具体插件内部选项；自动检查是否允许由已安装的更新插件应答。
library;

abstract final class UpdatePluginContract {
  static const String autoCheckAllowed = 'update.autoCheckAllowed';
}
