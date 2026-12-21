/// 应用更新所需的纯数据模型。
///
/// 这一层不发起网络请求，便于对版本比较、发行包选择和更新源判定做单元测试。
library;

/// 发布与更新下载的平台。
enum UpdateSource { atomgit, github }

extension UpdateSourceX on UpdateSource {
  String get label => switch (this) {
    UpdateSource.atomgit => 'AtomGit',
    UpdateSource.github => 'GitHub',
  };

  String get releasesUrl => switch (this) {
    UpdateSource.atomgit =>
      'https://atomgit.com/MakeBlackSheepGreat/GridNova-Campus/releases',
    UpdateSource.github =>
      'https://github.com/MakeBlackSheepGreat/GridNova-Campus/releases',
  };
}

/// 用户的更新源偏好。`auto` 使用语言、时区、网络综合判定。
enum UpdateSourcePreference {
  auto('auto', '自动选择'),
  atomgit('atomgit', '优先 AtomGit'),
  github('github', '优先 GitHub');

  const UpdateSourcePreference(this.storageName, this.label);

  final String storageName;
  final String label;

  static UpdateSourcePreference fromStorage(Object? value) {
    for (final item in values) {
      if (item.storageName == value) return item;
    }
    return UpdateSourcePreference.auto;
  }
}

/// 运行应用的平台类别，决定匹配哪种发行包。
enum UpdatePlatform { android, ios, windows, linux, macos, other }

/// 形如 `v5.1.0` 的发行版本号。
///
/// 只比较数字三段；`-rc.1` 这样的预发布后缀会标记为 [isPrerelease]，
/// 自动更新不会把预发布推给稳定版用户。
class AppReleaseVersion implements Comparable<AppReleaseVersion> {
  const AppReleaseVersion({
    required this.major,
    required this.minor,
    required this.patch,
    required this.raw,
    this.isPrerelease = false,
  });

  final int major;
  final int minor;
  final int patch;
  final String raw;
  final bool isPrerelease;

  static final RegExp _pattern = RegExp(
    r'^[vV]?(\d+)(?:\.(\d+))?(?:\.(\d+))?(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$',
  );

  static AppReleaseVersion? tryParse(String? input) {
    if (input == null) return null;
    final match = _pattern.firstMatch(input.trim());
    if (match == null) return null;
    final major = int.tryParse(match.group(1)!);
    final minor = int.tryParse(match.group(2) ?? '0');
    final patch = int.tryParse(match.group(3) ?? '0');
    if (major == null || minor == null || patch == null) return null;
    return AppReleaseVersion(
      major: major,
      minor: minor,
      patch: patch,
      raw: input.trim(),
      isPrerelease: match.group(4) != null,
    );
  }

  @override
  int compareTo(AppReleaseVersion other) {
    final majorDiff = major.compareTo(other.major);
    if (majorDiff != 0) return majorDiff;
    final minorDiff = minor.compareTo(other.minor);
    if (minorDiff != 0) return minorDiff;
    return patch.compareTo(other.patch);
  }

  bool isNewerThan(AppReleaseVersion other) => compareTo(other) > 0;

  /// 用于页面展示，不带前缀 `v`。
  @override
  String toString() => '$major.$minor.$patch';
}

/// Release 里的一个可下载文件。
class ReleaseAsset {
  const ReleaseAsset({
    required this.name,
    required this.url,
    this.size,
    this.sha256,
  });

  final String name;
  final Uri url;
  final int? size;

  /// 平台返回的 SHA-256 十六进制摘要；老发行版可能没有提供。
  final String? sha256;
}

/// 某个更新源上的一个正式发行版。
class ReleaseInfo {
  const ReleaseInfo({
    required this.source,
    required this.tagName,
    required this.version,
    required this.title,
    required this.notes,
    required this.pageUrl,
    required this.assets,
    this.publishedAt,
    this.isPrerelease = false,
  });

  final UpdateSource source;
  final String tagName;
  final AppReleaseVersion version;
  final String title;
  final String notes;
  final Uri pageUrl;
  final DateTime? publishedAt;
  final List<ReleaseAsset> assets;
  final bool isPrerelease;

  ReleaseAsset? assetFor(UpdateDevice device) => selectReleaseAsset(
    assets,
    device.platform,
    androidAbis: device.androidAbis,
  );
}

/// 当前的设备/运行环境。
///
/// 语言、时区、网络用于选择更新源；平台与 ABI 用于选择发行包；
/// `isDebug` 为真时只允许检查，不覆盖安装同设备的调试包。
class UpdateDevice {
  const UpdateDevice({
    required this.platform,
    required this.localeTags,
    required this.timeZoneName,
    required this.utcOffsetMinutes,
    required this.isDebug,
    required this.currentVersion,
    this.androidAbis = const [],
    this.currentBuild = '',
  });

  final UpdatePlatform platform;

  /// Android 的 [Build.SUPPORTED_ABIS] 顺序列表；其它平台为空。
  final List<String> androidAbis;

  /// 按系统偏好排序的 BCP-47 语言标签，第一项为主语言。
  final List<String> localeTags;

  /// 时区名称（Android 优先使用 IANA id，例如 Asia/Shanghai）。
  final String timeZoneName;

  final int utcOffsetMinutes;
  final bool isDebug;
  final String currentVersion;
  final String currentBuild;

  String get primaryLocale => localeTags.isEmpty ? '' : localeTags.first;

  AppReleaseVersion? get parsedCurrentVersion =>
      AppReleaseVersion.tryParse(currentVersion);

  bool get supportsInAppApkInstall =>
      platform == UpdatePlatform.android && !isDebug;
}

/// 按当前平台和 ABI 从 Release 资产中选出应下载的文件。
///
/// 文件名沿用 `.github/workflows/release.yml` 的产物命名；Android 找不到
/// 精确 ABI 时回退到 universal 包。
ReleaseAsset? selectReleaseAsset(
  Iterable<ReleaseAsset> assets,
  UpdatePlatform platform, {
  List<String> androidAbis = const [],
}) {
  final suffixes = <String>[];
  if (platform == UpdatePlatform.android) {
    for (final abi in androidAbis) {
      final suffix = switch (abi.toLowerCase()) {
        'arm64-v8a' => '-android-arm64-v8a.apk',
        'armeabi-v7a' || 'armeabi' => '-android-armeabi-v7a.apk',
        'x86_64' => '-android-x86_64.apk',
        _ => null,
      };
      if (suffix != null && !suffixes.contains(suffix)) suffixes.add(suffix);
    }
    suffixes.add('-android-universal.apk');
  } else {
    final suffix = switch (platform) {
      UpdatePlatform.ios => '-ios-unsigned.ipa',
      UpdatePlatform.windows => '-windows-x64.zip',
      UpdatePlatform.linux => '-linux-x64.tar.gz',
      UpdatePlatform.macos => '-macos.zip',
      _ => null,
    };
    if (suffix != null) suffixes.add(suffix);
  }

  for (final suffix in suffixes) {
    for (final asset in assets) {
      if (asset.name.endsWith(suffix)) return asset;
    }
  }
  return null;
}
