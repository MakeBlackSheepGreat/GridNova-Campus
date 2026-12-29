/// 统一链接打开策略：默认内置浏览器，用户可设为外部；单链接可声明优先内置
/// 或显式指定目标浏览器。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../ui/state/app_state.dart';
import 'in_app_browser_page.dart';

enum LinkOpenTarget { builtIn, external }

/// [userPreference] 为 builtIn/external；[preferBuiltIn] 表示该链接自身优先内置。
LinkOpenTarget resolveLinkOpenTarget({
  required String userPreference,
  bool preferBuiltIn = false,
}) {
  if (preferBuiltIn) return LinkOpenTarget.builtIn;
  return userPreference == 'external'
      ? LinkOpenTarget.external
      : LinkOpenTarget.builtIn;
}

abstract final class BrowserLinkLauncher {
  static bool _isHttp(Uri uri) => uri.scheme == 'http' || uri.scheme == 'https';

  /// 读取用户偏好；拿不到 `AppState`（独立页面、测试）时按默认偏好处理——
  /// 默认就是内置浏览器，与设置页「内置浏览器（默认）」一致。
  static String _preference(BuildContext context) {
    try {
      return context.read<AppState>().browserOpenMode;
    } catch (_) {
      return 'builtIn';
    }
  }

  /// 返回是否成功发起打开。内置页面入栈视为成功；外部调用失败返回 false，由调用方提示。
  static Future<bool> open(
    BuildContext context,
    Uri uri, {
    bool preferBuiltIn = false,
    LinkOpenTarget? target,
  }) async {
    if (_isHttp(uri)) {
      final resolved =
          target ??
          resolveLinkOpenTarget(
            userPreference: _preference(context),
            preferBuiltIn: preferBuiltIn,
          );
      if (resolved == LinkOpenTarget.builtIn) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => InAppBrowserPage(initialUri: uri),
          ),
        );
        return true;
      }
    }
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
