/// 内置浏览器页面：默认在应用内打开 HTTP(S) 链接，提供紧凑标题/域名、
/// 后退/前进/刷新/关闭与加载、错误重试，并可切换外部浏览器。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_windows/webview_windows.dart' as win;

typedef ExternalBrowserLauncher = Future<bool> Function(Uri uri);

class InAppBrowserEvents {
  const InAppBrowserEvents({
    required this.onPageStarted,
    required this.onPageFinished,
    required this.onUrlChanged,
    required this.onTitleChanged,
    required this.onProgress,
    required this.onError,
    required this.onHistoryChanged,
    required this.onExternalNavigation,
  });

  final void Function(Uri uri) onPageStarted;
  final void Function(Uri uri) onPageFinished;
  final void Function(Uri uri) onUrlChanged;
  final void Function(String title) onTitleChanged;
  final void Function(int progress) onProgress;
  final void Function(String message) onError;
  final void Function(bool canGoBack, bool canGoForward) onHistoryChanged;
  final void Function(Uri uri) onExternalNavigation;
}

abstract interface class InAppBrowserEngine {
  Future<void> start(Uri initialUri, InAppBrowserEvents events);
  Future<void> load(Uri uri);
  Future<bool> canGoBack();
  Future<bool> canGoForward();
  Future<void> goBack();
  Future<void> goForward();
  Future<void> reload();
  Widget buildView(BuildContext context);
  Future<void> dispose();
}

class _PlatformBrowserEngine implements InAppBrowserEngine {
  WebViewController? _webView;
  win.WebviewController? _windowsView;
  final List<StreamSubscription<dynamic>> _windowsSubscriptions = [];
  late Uri _currentUri;
  bool _canGoBack = false;
  bool _canGoForward = false;

  bool get _usesWindows => !kIsWeb && Platform.isWindows;

  @override
  Future<void> start(Uri initialUri, InAppBrowserEvents events) async {
    _currentUri = initialUri;
    if (_usesWindows) {
      await _startWindows(initialUri, events);
    } else {
      await _startWebView(initialUri, events);
    }
  }

  Future<void> _startWindows(Uri initialUri, InAppBrowserEvents events) async {
    try {
      final controller = win.WebviewController();
      _windowsView = controller;
      _windowsSubscriptions.add(
        controller.url.listen((url) {
          final uri = Uri.tryParse(url);
          if (uri != null) {
            _currentUri = uri;
            events.onUrlChanged(uri);
          }
        }),
      );
      _windowsSubscriptions.add(
        controller.title.listen((value) {
          final title = value.trim();
          if (title.isNotEmpty) events.onTitleChanged(title);
        }),
      );
      _windowsSubscriptions.add(
        controller.loadingState.listen((state) {
          if (state == win.LoadingState.loading) {
            events.onPageStarted(_currentUri);
          } else if (state == win.LoadingState.navigationCompleted) {
            events.onProgress(100);
            events.onPageFinished(_currentUri);
          }
        }),
      );
      _windowsSubscriptions.add(
        controller.historyChanged.listen((history) {
          _canGoBack = history.canGoBack;
          _canGoForward = history.canGoForward;
          events.onHistoryChanged(_canGoBack, _canGoForward);
        }),
      );
      _windowsSubscriptions.add(
        controller.onLoadError.listen((status) {
          events.onError('WebView2 加载失败：$status');
        }),
      );
      await controller.initialize();
      await controller.loadUrl(initialUri.toString());
    } catch (_) {
      events.onError(
        'Windows WebView2 不可用：请确认已安装 Microsoft Edge WebView2 Runtime',
      );
    }
  }

  Future<void> _startWebView(Uri initialUri, InAppBrowserEvents events) async {
    final controller = WebViewController();
    _webView = controller;
    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await controller.setNavigationDelegate(
      NavigationDelegate(
        onProgress: events.onProgress,
        onPageStarted: (url) {
          final uri = Uri.tryParse(url);
          if (uri != null) events.onPageStarted(uri);
        },
        onPageFinished: (url) {
          final uri = Uri.tryParse(url);
          if (uri != null) events.onPageFinished(uri);
          unawaited(_readTitle(controller, events));
        },
        onUrlChange: (change) {
          final rawUrl = change.url;
          final uri = rawUrl == null ? null : Uri.tryParse(rawUrl);
          if (uri != null) events.onUrlChanged(uri);
        },
        onWebResourceError: (error) {
          if (error.isForMainFrame != true) return;
          final description = error.description.trim();
          events.onError(description.isEmpty ? '页面加载失败' : description);
        },
        onNavigationRequest: (request) {
          final uri = Uri.tryParse(request.url);
          if (uri == null) return NavigationDecision.prevent;
          if (uri.scheme == 'http' || uri.scheme == 'https') {
            return NavigationDecision.navigate;
          }
          events.onExternalNavigation(uri);
          return NavigationDecision.prevent;
        },
      ),
    );
    try {
      await controller.loadRequest(initialUri);
    } catch (_) {
      events.onError('页面加载失败');
    }
  }

  Future<void> _readTitle(
    WebViewController controller,
    InAppBrowserEvents events,
  ) async {
    try {
      final title = (await controller.getTitle())?.trim() ?? '';
      if (title.isNotEmpty) events.onTitleChanged(title);
    } catch (_) {
      // 页面切换期间读取标题失败不影响浏览。
    }
  }

  @override
  Future<void> load(Uri uri) async {
    if (_windowsView != null) {
      await _windowsView!.loadUrl(uri.toString());
    } else {
      await _webView!.loadRequest(uri);
    }
  }

  @override
  Future<bool> canGoBack() async {
    if (_windowsView != null) return _canGoBack;
    return await _webView?.canGoBack() ?? false;
  }

  @override
  Future<bool> canGoForward() async {
    if (_windowsView != null) return _canGoForward;
    return await _webView?.canGoForward() ?? false;
  }

  @override
  Future<void> goBack() async {
    if (_windowsView != null) {
      await _windowsView!.goBack();
    } else {
      await _webView?.goBack();
    }
  }

  @override
  Future<void> goForward() async {
    if (_windowsView != null) {
      await _windowsView!.goForward();
    } else {
      await _webView?.goForward();
    }
  }

  @override
  Future<void> reload() async {
    if (_windowsView != null) {
      await _windowsView!.reload();
    } else {
      await _webView?.reload();
    }
  }

  @override
  Widget buildView(BuildContext context) {
    if (_windowsView != null) return win.Webview(_windowsView!);
    return WebViewWidget(controller: _webView!);
  }

  @override
  Future<void> dispose() async {
    for (final subscription in _windowsSubscriptions) {
      await subscription.cancel();
    }
    _windowsSubscriptions.clear();
    try {
      await _windowsView?.dispose();
    } catch (_) {
      // 初始化失败时释放可能抛错，忽略即可。
    }
  }
}

class InAppBrowserPage extends StatefulWidget {
  const InAppBrowserPage({
    super.key,
    required this.initialUri,
    this.embeddedBuilder,
    this.externalLauncher,
    this.embeddedSupportedOverride,
    this.engine,
  });

  final Uri initialUri;
  final WidgetBuilder? embeddedBuilder;
  final ExternalBrowserLauncher? externalLauncher;

  /// 测试可显式模拟无系统 WebView 的平台；生产保持为空。
  final bool? embeddedSupportedOverride;

  /// 测试可注入受控引擎；生产保持为空。
  final InAppBrowserEngine? engine;

  @override
  State<InAppBrowserPage> createState() => _InAppBrowserPageState();
}

class _InAppBrowserPageState extends State<InAppBrowserPage> {
  InAppBrowserEngine? _engine;
  late Uri _currentUri = widget.initialUri;
  String _title = '';
  int _progress = 0;
  bool _loading = false;
  String? _error;
  bool _canGoBack = false;
  bool _canGoForward = false;

  bool get _hasTestBuilder => widget.embeddedBuilder != null;
  bool get _embeddedSupported {
    if (widget.embeddedSupportedOverride != null) {
      return widget.embeddedSupportedOverride!;
    }
    if (_hasTestBuilder) return true;
    if (kIsWeb) return false;
    // 各平台使用系统 WebView：Android WebView、iOS/macOS WKWebView、Windows WebView2。
    return Platform.isAndroid ||
        Platform.isIOS ||
        Platform.isMacOS ||
        Platform.isWindows;
  }

  @override
  void initState() {
    super.initState();
    if (widget.engine != null) {
      _engine = widget.engine;
    } else if (_embeddedSupported && !_hasTestBuilder) {
      _engine = _PlatformBrowserEngine();
    }
    if (_engine != null) {
      _loading = true;
      unawaited(_startEngine());
    }
  }

  Future<void> _startEngine() async {
    try {
      await _engine!.start(
        _currentUri,
        InAppBrowserEvents(
          onPageStarted: _handlePageStarted,
          onPageFinished: _handlePageFinished,
          onUrlChanged: _handleUrlChanged,
          onTitleChanged: _handleTitleChanged,
          onProgress: _handleProgress,
          onError: _handleError,
          onHistoryChanged: _handleHistoryChanged,
          onExternalNavigation: (uri) => unawaited(_launchSystem(uri)),
        ),
      );
    } catch (_) {
      _handleError('页面加载失败');
    }
  }

  @override
  void dispose() {
    final engine = _engine;
    if (engine != null) unawaited(engine.dispose());
    super.dispose();
  }

  void _handlePageStarted(Uri uri) {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
      _progress = 0;
      _currentUri = uri;
      _title = '';
    });
    unawaited(_syncHistory());
  }

  void _handlePageFinished(Uri uri) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _progress = 100;
      _currentUri = uri;
    });
    unawaited(_syncHistory());
  }

  void _handleUrlChanged(Uri uri) {
    if (!mounted || uri == _currentUri) return;
    setState(() {
      _currentUri = uri;
      _title = '';
    });
  }

  void _handleTitleChanged(String title) {
    if (!mounted) return;
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    setState(() => _title = trimmed);
  }

  void _handleProgress(int progress) {
    if (!mounted) return;
    setState(() => _progress = progress.clamp(0, 100));
  }

  void _handleError(String message) {
    if (!mounted) return;
    final trimmed = message.trim();
    setState(() {
      _loading = false;
      _error = trimmed.isEmpty ? '页面加载失败' : trimmed;
    });
  }

  void _handleHistoryChanged(bool canGoBack, bool canGoForward) {
    if (!mounted) return;
    if (_canGoBack == canGoBack && _canGoForward == canGoForward) return;
    setState(() {
      _canGoBack = canGoBack;
      _canGoForward = canGoForward;
    });
  }

  Future<void> _syncHistory() async {
    final engine = _engine;
    if (engine == null) return;
    try {
      final canGoBack = await engine.canGoBack();
      final canGoForward = await engine.canGoForward();
      _handleHistoryChanged(canGoBack, canGoForward);
    } catch (_) {
      // 页面切换期间历史状态查询失败时保持上一次状态。
    }
  }

  Future<bool> _launchSystem(Uri uri) async {
    try {
      return await (widget.externalLauncher?.call(uri) ??
          launchUrl(uri, mode: LaunchMode.externalApplication));
    } catch (_) {
      return false;
    }
  }

  Future<void> _openExternal() async {
    final ok = await _launchSystem(_currentUri);
    if (!ok && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('外部浏览器打开失败：${_currentUri.host}')));
    }
  }

  Future<void> _goBack() async {
    try {
      await _engine?.goBack();
    } catch (_) {
      return;
    }
    await _syncHistory();
  }

  Future<void> _goForward() async {
    try {
      await _engine?.goForward();
    } catch (_) {
      return;
    }
    await _syncHistory();
  }

  Future<void> _reload() async {
    final engine = _engine;
    if (engine == null) return;
    setState(() {
      _loading = true;
      _error = null;
      _progress = 0;
    });
    try {
      await engine.reload();
    } catch (_) {
      _handleError('页面加载失败');
    }
  }

  Future<void> _retry() async {
    final engine = _engine;
    if (engine == null) return;
    setState(() {
      _loading = true;
      _error = null;
      _progress = 0;
    });
    try {
      await engine.load(_currentUri);
    } catch (_) {
      _handleError('页面加载失败');
    }
  }

  void _close() {
    final route = ModalRoute.of(context);
    if (route != null && !route.isFirst) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final host = _currentUri.host;
    final rawTitle = _title.trim();
    final displayTitle = rawTitle.isNotEmpty
        ? rawTitle
        : (host.isNotEmpty ? host : '内置浏览器');
    final showHost = host.isNotEmpty && host != displayTitle;
    return PopScope(
      canPop: !_canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_goBack());
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leadingWidth: 44,
          toolbarHeight: 52,
          titleSpacing: 0,
          leading: IconButton(
            tooltip: '关闭',
            icon: const Icon(Icons.close_rounded, size: 22),
            onPressed: _close,
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                displayTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
              if (showHost)
                Text(
                  host,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    height: 1.15,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                  ),
                ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: '用外部浏览器打开',
              icon: const Icon(Icons.open_in_new_rounded),
              onPressed: _openExternal,
            ),
          ],
        ),
        body: Column(
          children: [
            if (_loading)
              LinearProgressIndicator(
                value: _progress > 0 ? _progress / 100 : null,
                minHeight: 2,
              ),
            Expanded(child: _body(context)),
            _toolbar(context),
          ],
        ),
      ),
    );
  }

  Widget _toolbar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget button({
      required String tooltip,
      required IconData icon,
      required VoidCallback? onPressed,
    }) {
      return IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, size: 21),
        visualDensity: VisualDensity.compact,
        disabledColor: scheme.onSurface.withValues(alpha: 0.28),
      );
    }

    return Material(
      color: scheme.surface,
      elevation: 0,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 46,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              button(
                tooltip: '后退',
                icon: Icons.arrow_back_ios_new_rounded,
                onPressed: _canGoBack ? _goBack : null,
              ),
              button(
                tooltip: '前进',
                icon: Icons.arrow_forward_ios_rounded,
                onPressed: _canGoForward ? _goForward : null,
              ),
              button(
                tooltip: '刷新',
                icon: Icons.refresh_rounded,
                onPressed: _engine == null ? null : _reload,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 40),
              const SizedBox(height: 10),
              const Text(
                '页面加载失败',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                children: [
                  OutlinedButton(onPressed: _retry, child: const Text('重试')),
                  FilledButton.icon(
                    onPressed: _openExternal,
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: const Text('用外部浏览器打开'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    if (widget.embeddedBuilder != null) return widget.embeddedBuilder!(context);
    if (_engine != null) return _engine!.buildView(context);
    if (!_embeddedSupported) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.public_off_outlined, size: 40),
              const SizedBox(height: 10),
              const Text(
                '当前平台尚未接入嵌入式 WebView',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text('链接：$_currentUri', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _openExternal,
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('用外部浏览器打开'),
              ),
            ],
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
