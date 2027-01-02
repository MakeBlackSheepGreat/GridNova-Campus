import 'dart:io';

/// 找到插件链的当前链头目录（版本号最大、且三件套齐全的目录）。
///
/// 测试里不要写死版本：每升一版都要改测试文件，迟早会漏，而漏掉的守卫等于没有。
String currentChainHeadDir({String? root}) {
  final base = Directory(
    root ?? 'third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2',
  );
  if (!base.existsSync()) return '';
  final candidates = base
      .listSync()
      .whereType<Directory>()
      .map((d) => d.path.split(Platform.pathSeparator).last)
      .where((name) => RegExp(r'^\d+\.\d+\.\d+$').hasMatch(name))
      .toList();
  candidates.sort((a, b) {
    final pa = a.split('.').map(int.parse).toList();
    final pb = b.split('.').map(int.parse).toList();
    for (var i = 0; i < 3; i++) {
      final diff = pa[i] - pb[i];
      if (diff != 0) return diff;
    }
    return 0;
  });
  for (final version in candidates.reversed) {
    final dir = '${base.path}/$version';
    final complete = ['manifest.json', 'flows.json', 'views.json'].every(
      (name) => File('$dir/$name').existsSync(),
    );
    if (complete) return dir;
  }
  return '';
}
