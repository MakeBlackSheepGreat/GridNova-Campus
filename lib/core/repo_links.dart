/// 仓库 / 反馈链接的自动地区判定：国内走 AtomGit，国际走 GitHub。
///
/// 复用更新模块的地区判定（语言、时区、UTC 偏移），不额外发起网络探测。
library;

import 'dart:io';

import '../update/region_resolver.dart';
import '../update/update_models.dart';

abstract final class RepoLinks {
  static const String repoPath = 'MakeBlackSheepGreat/GridNova-Campus';
  static const String atomgitBase = 'https://atomgit.com/$repoPath';
  static const String githubBase = 'https://github.com/$repoPath';

  static UpdateDevice _device() => UpdateDevice(
        platform: UpdatePlatform.other,
        localeTags: [Platform.localeName.replaceAll('_', '-')],
        timeZoneName: DateTime.now().timeZoneName,
        utcOffsetMinutes: DateTime.now().timeZoneOffset.inMinutes,
        isDebug: false,
        currentVersion: '',
      );

  /// 当前网络环境下应打开的仓库主页。
  static String repoUrl() {
    final d = UpdateRegionResolver.decide(
      device: _device(),
      preference: UpdateSourcePreference.auto,
    );
    return d.source == UpdateSource.atomgit ? atomgitBase : githubBase;
  }

  /// 反馈 Issues 地址，跟随同一判定。
  static String issuesUrl() => '${repoUrl()}/issues';

  /// 给界面展示的简短主机名。
  static String hostLabel() => repoUrl().contains('atomgit.com') ? 'AtomGit' : 'GitHub';
}
