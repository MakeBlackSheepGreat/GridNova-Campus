/// 采集当前设备的语言、时区、平台与版本信息。
library;

import 'dart:io';
import 'dart:ui' as ui;

import '../platform/platform_bridge.dart';
import 'update_models.dart';

UpdatePlatform updatePlatformFromOperatingSystem(String os) => switch (os) {
  'android' => UpdatePlatform.android,
  'ios' => UpdatePlatform.ios,
  'windows' => UpdatePlatform.windows,
  'linux' => UpdatePlatform.linux,
  'macos' => UpdatePlatform.macos,
  _ => UpdatePlatform.other,
};

Future<UpdateDevice> collectUpdateDevice({
  required String currentVersion,
  required String currentBuild,
  required bool isDebug,
}) async {
  final now = DateTime.now();
  var timeZoneName = now.timeZoneName;
  var abis = const <String>[];
  if (Platform.isAndroid) {
    final info = await PlatformBridge.updateDeviceInfo();
    final zone = info?['timeZoneId'];
    if (zone is String && zone.isNotEmpty) timeZoneName = zone;
    final rawAbis = info?['abis'];
    if (rawAbis is List) {
      abis = rawAbis.map((e) => e.toString()).toList(growable: false);
    }
  }
  final locales = ui.PlatformDispatcher.instance.locales
      .map((locale) => locale.toLanguageTag())
      .where((tag) => tag.isNotEmpty)
      .toList(growable: false);
  if (locales.isEmpty) {
    final tag = ui.PlatformDispatcher.instance.locale.toLanguageTag();
    if (tag.isNotEmpty) locales.add(tag);
  }
  return UpdateDevice(
    platform: updatePlatformFromOperatingSystem(Platform.operatingSystem),
    androidAbis: abis,
    localeTags: locales,
    timeZoneName: timeZoneName,
    utcOffsetMinutes: now.timeZoneOffset.inMinutes,
    isDebug: isDebug,
    currentVersion: currentVersion,
    currentBuild: currentBuild,
  );
}
