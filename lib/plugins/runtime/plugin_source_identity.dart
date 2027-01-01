/// 插件安装来源的**身份**形式，与展示用的来源描述分开。
///
/// `PluginSourceRef.canonical` 面向用户展示与去重，本地安装包里含文件名
/// （`local://bundle/cn.example-0.5.4.zip`），而文件名随版本变化。把它当成
/// 授权与会话的身份，会让同一插件的每一次升级都表现为「来源变化」，进而
/// 撤销授权并删除登录态。身份只保留来源类别：本地包一律归一为
/// [kLocalBundleSourceIdentity]，托管仓库保留 `owner/repo`。
library;

/// 本地安装包归一后的来源身份；与文件名、版本号无关。
const String kLocalBundleSourceIdentity = 'local://bundle';

/// 把任意来源描述归一为身份形式；空来源保持为空。
String pluginSourceIdentity(String? source) {
  final raw = (source ?? '').trim();
  if (raw.isEmpty) return '';
  if (raw == 'local' || raw.startsWith('local://')) {
    return kLocalBundleSourceIdentity;
  }
  return raw;
}
