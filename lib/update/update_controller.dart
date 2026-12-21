/// 应用更新状态机：检查、提示、下载、校验、调起系统安装。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'region_resolver.dart';
import 'update_client.dart';
import 'update_models.dart';

enum UpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  readyToInstall,
  installing,
  error,
}

enum UpdateInstallOutcome { started, permissionRequired, failed }

typedef UpdateDeviceLoader = Future<UpdateDevice> Function();
typedef UpdateDirectoryLoader = Future<Directory> Function();
typedef UpdateInstallTrigger =
    Future<UpdateInstallOutcome> Function(String path);

/// 自动检查发现新版本时，根组件用来弹一次提示。
class UpdatePrompt {
  const UpdatePrompt({required this.release, required this.currentVersion});

  final ReleaseInfo release;
  final String currentVersion;
}

class AppUpdateController extends ChangeNotifier {
  AppUpdateController({
    required UpdateClient client,
    required UpdateDeviceLoader loadDevice,
    UpdateDirectoryLoader? loadDirectory,
    UpdateInstallTrigger? installApk,
  }) : _client = client,
       _loadDevice = loadDevice,
       _loadDirectory = loadDirectory,
       _installApk = installApk;

  final UpdateClient _client;
  final UpdateDeviceLoader _loadDevice;
  final UpdateDirectoryLoader? _loadDirectory;
  final UpdateInstallTrigger? _installApk;

  UpdatePhase _phase = UpdatePhase.idle;
  ReleaseInfo? _latestRelease;
  ReleaseAsset? _asset;
  UpdateDevice? _device;
  RegionDecision? _decision;
  UpdateSourcePreference _preference = UpdateSourcePreference.auto;
  String? _message;
  String? _errorMessage;
  bool _isNewer = false;
  bool _checking = false;
  bool _automatic = false;
  bool _promptConsumed = true;
  bool _needsInstallPermission = false;
  bool _disposed = false;
  int _receivedBytes = 0;
  int? _totalBytes;
  File? _downloadedFile;
  DateTime? _lastCheckAt;

  UpdatePhase get phase => _phase;
  ReleaseInfo? get latestRelease => _latestRelease;
  ReleaseAsset? get asset => _asset;
  UpdateDevice? get device => _device;
  RegionDecision? get decision => _decision;
  UpdateSourcePreference get preference => _preference;
  String? get message => _message;
  String? get errorMessage => _errorMessage;
  bool get isUpdateAvailable => _isNewer && _latestRelease != null;
  bool get isChecking => _checking || _phase == UpdatePhase.checking;
  bool get isBusy =>
      _phase == UpdatePhase.checking ||
      _phase == UpdatePhase.downloading ||
      _phase == UpdatePhase.installing;
  bool get needsInstallPermission => _needsInstallPermission;
  int get receivedBytes => _receivedBytes;
  int? get totalBytes => _totalBytes;
  File? get downloadedFile => _downloadedFile;
  DateTime? get lastCheckAt => _lastCheckAt;

  double? get progress {
    final total = _totalBytes;
    if (total == null || total <= 0) return null;
    return (_receivedBytes / total).clamp(0.0, 1.0);
  }

  /// 当前 Release 与设备是否适合在应用内下载 APK 并交给系统安装。
  bool get canInstallInApp =>
      _device?.supportsInAppApkInstall == true &&
      _asset != null &&
      _loadDirectory != null &&
      _installApk != null;

  bool get shouldPromptUpdate =>
      _automatic &&
      _phase == UpdatePhase.available &&
      isUpdateAvailable &&
      !_promptConsumed;

  UpdatePrompt? takePrompt() {
    if (!shouldPromptUpdate) return null;
    _promptConsumed = true;
    return UpdatePrompt(
      release: _latestRelease!,
      currentVersion: _device!.currentVersion,
    );
  }

  Future<UpdateDevice> _getDevice() async {
    return _device ??= await _loadDevice();
  }

  /// 检查最新正式版。
  ///
  /// [automatic] 为 true 时只在正式版构建运行，并且发现更新后允许根组件
  /// 弹一次提示；调试构建仍可从更新页手动检查，但不会自动覆盖安装。
  Future<void> check({
    required UpdateSourcePreference preference,
    bool automatic = false,
  }) async {
    if (_checking ||
        _phase == UpdatePhase.downloading ||
        _phase == UpdatePhase.installing) {
      return;
    }
    _checking = true;
    _automatic = automatic;
    _preference = preference;
    _promptConsumed = true;
    _needsInstallPermission = false;
    _phase = UpdatePhase.checking;
    _latestRelease = null;
    _asset = null;
    _decision = null;
    _isNewer = false;
    _message = null;
    _errorMessage = null;
    _downloadedFile = null;
    _receivedBytes = 0;
    _totalBytes = null;
    _notify();

    try {
      final device = await _getDevice();
      if (automatic && device.isDebug) {
        _phase = UpdatePhase.idle;
        return;
      }

      final attempts = <UpdateSource, FeedAttempt>{};
      if (preference == UpdateSourcePreference.auto) {
        final results = await Future.wait([
          _client.fetchLatest(UpdateSource.atomgit),
          _client.fetchLatest(UpdateSource.github),
        ]);
        for (final attempt in results) {
          attempts[attempt.source] = attempt;
        }
      } else {
        final source = preference == UpdateSourcePreference.atomgit
            ? UpdateSource.atomgit
            : UpdateSource.github;
        attempts[source] = await _client.fetchLatest(source);
      }

      final network = attempts.map(
        (source, attempt) => MapEntry(
          source,
          NetworkObservation(
            reachable: attempt.reachable,
            latency: attempt.latency,
            hasRelease: attempt.release != null,
          ),
        ),
      );
      var decision = UpdateRegionResolver.decide(
        device: device,
        preference: preference,
        network: preference == UpdateSourcePreference.auto ? network : null,
      );
      final reasons = [...decision.reasons];
      var chosen = attempts[decision.source]!;

      // 自动模式下首选源暂无正式版（或临时报错）时，允许回退到另一个源，
      // 但保留原始判定依据，并在页面上说明发生了回退。
      if (preference == UpdateSourcePreference.auto && chosen.release == null) {
        final otherSource = decision.source == UpdateSource.atomgit
            ? UpdateSource.github
            : UpdateSource.atomgit;
        final other = attempts[otherSource];
        if (other?.release != null) {
          reasons.add(
            '${decision.source.label} 暂无可用发行版，已回退到 ${otherSource.label}',
          );
          chosen = other!;
          decision = RegionDecision(
            source: otherSource,
            score: decision.score,
            reasons: reasons,
            manual: decision.manual,
          );
        }
      }

      final latest = chosen.release;
      if (latest == null) {
        final details = attempts.values
            .map((a) => '${a.source.label}：${a.error ?? '暂无正式版发行版'}')
            .join('；');
        throw UpdateFeedException('检查更新失败。$details');
      }
      final current = device.parsedCurrentVersion;
      if (current == null) {
        throw const UpdateFeedException('当前应用版本号格式异常，暂时无法比较版本');
      }

      _device = device;
      _latestRelease = latest;
      _asset = latest.assetFor(device);
      _decision = RegionDecision(
        source: decision.source,
        score: decision.score,
        reasons: List.unmodifiable(reasons),
        manual: decision.manual,
      );
      _isNewer = latest.version.isNewerThan(current);
      if (_isNewer) {
        _phase = UpdatePhase.available;
        _message = '发现新版本 v${latest.version}';
        _promptConsumed = !automatic;
      } else {
        _phase = UpdatePhase.upToDate;
        _message = '当前已是最新版本';
      }
    } on UpdateFeedException catch (e) {
      _phase = UpdatePhase.error;
      _errorMessage = e.message;
    } catch (e) {
      debugPrint('[update] 检查更新异常: $e');
      _phase = UpdatePhase.error;
      _errorMessage = '检查更新失败，请稍后重试';
    } finally {
      _checking = false;
      _lastCheckAt = DateTime.now();
      _notify();
    }
  }

  /// 清除上次检查结果（切换更新源时使用）；下载/安装过程中不清。
  void reset() {
    if (_phase == UpdatePhase.downloading || _phase == UpdatePhase.installing) {
      return;
    }
    _phase = UpdatePhase.idle;
    _latestRelease = null;
    _asset = null;
    _decision = null;
    _message = null;
    _errorMessage = null;
    _isNewer = false;
    _automatic = false;
    _promptConsumed = true;
    _needsInstallPermission = false;
    _downloadedFile = null;
    _receivedBytes = 0;
    _totalBytes = null;
    _notify();
  }

  /// 下载已校验的更新包并尝试调起 Android 系统安装程序。
  Future<void> downloadUpdate() async {
    final asset = _asset;
    final device = _device;
    final loader = _loadDirectory;
    if (!canInstallInApp || asset == null || device == null || loader == null) {
      return;
    }
    if (_phase == UpdatePhase.downloading || _phase == UpdatePhase.installing) {
      return;
    }
    _phase = UpdatePhase.downloading;
    _errorMessage = null;
    _message = '正在下载更新…';
    _needsInstallPermission = false;
    _receivedBytes = 0;
    _totalBytes = asset.size;
    _downloadedFile = null;
    _notify();

    File? part;
    File? finalFile;
    var handedToInstaller = false;
    try {
      final root = await loader();
      final dir = Directory('${root.path}${Platform.pathSeparator}updates');
      await dir.create(recursive: true);
      // 只清理本应用自己的临时更新目录；重新下载前去掉上次残留。
      await for (final entry in dir.list()) {
        if (entry is File) {
          try {
            await entry.delete();
          } on FileSystemException {
            // 旧文件被占用不阻塞本次下载。
          }
        }
      }
      final safeName = asset.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      if (!safeName.toLowerCase().endsWith('.apk')) {
        throw const UpdateFeedException('该发行版没有适用于本机的 Android 安装包');
      }
      final sep = Platform.pathSeparator;
      part = File('${dir.path}$sep$safeName.part');
      finalFile = File('${dir.path}$sep$safeName');
      await _client.downloadAsset(
        asset,
        part,
        onProgress: (received, total) {
          if (_disposed) return;
          _receivedBytes = received;
          _totalBytes = total ?? asset.size ?? _totalBytes;
          _notify();
        },
      );
      await part.rename(finalFile.path);
      part = null;
      _downloadedFile = finalFile;
      _receivedBytes = finalFile.lengthSync();
      _totalBytes = _receivedBytes;
      _phase = UpdatePhase.readyToInstall;
      _message = '下载与校验完成';
      _notify();
      await installDownloaded();
      handedToInstaller = true;
    } on UpdateFeedException catch (e) {
      if (!handedToInstaller) {
        _phase = UpdatePhase.error;
        _errorMessage = e.message;
      }
    } catch (e) {
      debugPrint('[update] 下载更新失败: $e');
      if (!handedToInstaller) {
        _phase = UpdatePhase.error;
        _errorMessage = '下载更新失败，请检查网络后重试';
      }
    } finally {
      if (part != null) {
        try {
          if (await part.exists()) await part.delete();
        } on FileSystemException {
          // 临时文件清理由系统缓存兜底。
        }
      }
      if (_phase == UpdatePhase.error && finalFile != null) {
        try {
          if (await finalFile.exists()) await finalFile.delete();
        } on FileSystemException {
          // 忽略清理失败。
        }
        _downloadedFile = null;
      }
      _notify();
    }
  }

  /// 对已下载的 APK 再次调用系统安装程序（例如授权未知来源后重试）。
  Future<void> installDownloaded() async {
    final file = _downloadedFile;
    final trigger = _installApk;
    if (file == null ||
        trigger == null ||
        _device?.platform != UpdatePlatform.android) {
      return;
    }
    if (_phase == UpdatePhase.installing) return;
    _phase = UpdatePhase.installing;
    _errorMessage = null;
    _message = '正在打开系统安装程序…';
    _notify();
    try {
      if (!await file.exists()) {
        _phase = UpdatePhase.error;
        _errorMessage = '更新安装包已不存在，请重新检查并下载';
        _downloadedFile = null;
        return;
      }
      final outcome = await trigger(file.path);
      switch (outcome) {
        case UpdateInstallOutcome.started:
          _phase = UpdatePhase.readyToInstall;
          _needsInstallPermission = false;
          _message = '已打开系统安装界面，请按提示确认更新';
        case UpdateInstallOutcome.permissionRequired:
          _phase = UpdatePhase.readyToInstall;
          _needsInstallPermission = true;
          _message = '请先允许本应用安装未知来源应用，返回后点“继续安装”';
        case UpdateInstallOutcome.failed:
          _phase = UpdatePhase.error;
          _errorMessage = '打开系统安装程序失败，请前往发布页手动下载';
      }
    } catch (e) {
      debugPrint('[update] 调起安装程序失败: $e');
      _phase = UpdatePhase.error;
      _errorMessage = '打开系统安装程序失败，请前往发布页手动下载';
    } finally {
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
