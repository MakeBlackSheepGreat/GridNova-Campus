/// 更新源自动判定。
///
/// 判定不是单看语言：语言/地区、时区以及两个更新源的实际可达性和延迟
/// 一起加权。网络一侧有明显结论时直接以可达性为准，避免把被网络阻断的
/// 用户送进不可用的更新源；用户始终可以在设置里手动指定更新源。
library;

import 'update_models.dart';

/// 对某个更新源的一次网络观察。
class NetworkObservation {
  const NetworkObservation({
    required this.reachable,
    this.latency,
    this.hasRelease = false,
  });

  final bool reachable;
  final Duration? latency;
  final bool hasRelease;
}

/// 判定结果与可展示的依据。
class RegionDecision {
  const RegionDecision({
    required this.source,
    required this.score,
    required this.reasons,
    this.manual = false,
  });

  final UpdateSource source;

  /// 正分偏向 AtomGit，负分偏向 GitHub。
  final double score;

  /// 中文判定依据，供更新页解释自动选择的结果。
  final List<String> reasons;

  final bool manual;
}

class UpdateRegionResolver {
  const UpdateRegionResolver._();

  /// 综合分达到该值选 AtomGit 的 Release，否则选 GitHub。
  static const double atomgitThreshold = 3.0;

  static const Duration latencyTieBreak = Duration(milliseconds: 300);

  static RegionDecision decide({
    required UpdateDevice device,
    required UpdateSourcePreference preference,
    Map<UpdateSource, NetworkObservation>? network,
  }) {
    if (preference != UpdateSourcePreference.auto) {
      final source = preference == UpdateSourcePreference.atomgit
          ? UpdateSource.atomgit
          : UpdateSource.github;
      return RegionDecision(
        source: source,
        score: 0,
        reasons: ['已手动指定使用 ${source.label} 更新源'],
        manual: true,
      );
    }

    var score = 0.0;
    final reasons = <String>[];

    final locale = device.primaryLocale.replaceAll('_', '-');
    final parts = locale.split('-');
    final language = parts.isEmpty ? '' : parts.first.toLowerCase();
    final region = parts.length > 1 && parts.last.length == 2
        ? parts.last.toUpperCase()
        : '';
    final isChinese = language == 'zh';
    if (isChinese) {
      score += 1.0;
      reasons.add('系统语言为中文（$locale）');
    } else if (locale.isNotEmpty) {
      reasons.add('系统语言为 $locale');
    }
    if (region == 'CN') {
      score += 1.5;
      reasons.add('系统地区为中国大陆');
    } else if (locale.toLowerCase().contains('hans')) {
      score += 0.75;
      reasons.add('系统使用简体中文');
    }

    final zone = device.timeZoneName.toLowerCase();
    final chinaZone =
        zone.contains('asia/shanghai') ||
        zone.contains('asia/chongqing') ||
        zone.contains('asia/harbin') ||
        zone.contains('asia/urumqi') ||
        zone.contains('china standard time') ||
        zone.contains('中国标准时间') ||
        zone.contains('beijing') ||
        zone.contains('北京时间') ||
        zone.contains('chinese standard time') ||
        (zone.contains('cst') && device.utcOffsetMinutes == 480) ||
        zone == 'prc' ||
        zone == 'asia/prc';
    if (chinaZone) {
      score += 3.0;
      reasons.add('时区为中国常用时区（${device.timeZoneName}）');
    } else if (device.utcOffsetMinutes == 480) {
      score += 0.75;
      reasons.add('时区为 UTC+8，但名称不足以确认地区');
    } else {
      reasons.add('时区不是中国常用时区（${device.timeZoneName}）');
    }

    UpdateSource? forced;
    final atomgitNet = network?[UpdateSource.atomgit];
    final githubNet = network?[UpdateSource.github];
    if (atomgitNet != null && githubNet != null) {
      if (atomgitNet.reachable && !githubNet.reachable) {
        forced = UpdateSource.atomgit;
        reasons.add('网络探测：AtomGit 可达，GitHub 当前不可达');
      } else if (githubNet.reachable && !atomgitNet.reachable) {
        forced = UpdateSource.github;
        reasons.add('网络探测：GitHub 可达，AtomGit 当前不可达');
      } else if (atomgitNet.reachable && githubNet.reachable) {
        final atomgitLatency = atomgitNet.latency;
        final githubLatency = githubNet.latency;
        if (atomgitLatency != null && githubLatency != null) {
          if (atomgitLatency + latencyTieBreak < githubLatency) {
            score += 1.0;
            reasons.add(
              '网络探测：AtomGit 响应更快（${atomgitLatency.inMilliseconds} ms / ${githubLatency.inMilliseconds} ms）',
            );
          } else if (githubLatency + latencyTieBreak < atomgitLatency) {
            score -= 1.0;
            reasons.add(
              '网络探测：GitHub 响应更快（${githubLatency.inMilliseconds} ms / ${atomgitLatency.inMilliseconds} ms）',
            );
          } else {
            reasons.add('网络探测：两个更新源响应接近');
          }
        }
      } else {
        reasons.add('网络探测：两个更新源当前都不可达');
      }
    }

    final source =
        forced ??
        (score >= atomgitThreshold
            ? UpdateSource.atomgit
            : UpdateSource.github);
    if (forced != null) {
      reasons.add('按当前网络环境选择 ${source.label}');
    } else {
      reasons.add('综合判定分 ${score.toStringAsFixed(2)}，选择 ${source.label}');
    }
    return RegionDecision(
      source: source,
      score: score,
      reasons: List.unmodifiable(reasons),
    );
  }
}
