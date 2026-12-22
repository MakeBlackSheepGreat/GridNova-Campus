/// 内置浏览器页面：默认在应用内打开 HTTP(S) 链接，右上角可切换外部浏览器。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_windows/webview_windows.dart' as win;

typedef ExternalBrowserLauncher = Future<bool> Function(Uri uri);

class InAppBrowserPage extends StatefulWidget {
  const InAppBrowserPage({
    super.key,
    required this.initialUri,
    this.embeddedBuilder,
    this.externalLauncher,
    this.embeddedSupportedOverride,
  });

  final Uri initialUri;
  final WidgetBuilder? embeddedBuilder;
  final ExternalBrowserLauncher? externalLauncher;

  /// 测试可显式模拟无系统 WebView 的平台；生产保持为空。
  final bool? embeddedSupportedOverride;

  @override
  State<InAppBrowserPage> createState() => _InAppBrowserPageState();
}

class _InAppBrowserPageState extends State<InAppBrowserPage> {
  WebViewController? _controller;
  win.WebviewController? _windowsController;
  final List<StreamSubscription<dynamic>> _winSubs = [];
  late Uri _currentUri = widget.initialUri;
  String _title = '';
  int _progress = 0;
  bool _loading = true;
  String? _error;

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
    _title = widget.initialUri.host;
    if (_embeddedSupported && !_hasTestBuilder) {
      if (Platform.isWindows) {
        _initWindowsController();
      } else {
        _initController();
      }
    }
  }

  @override
  void dispose() {
    for (final sub in _winSubs) {
      sub.cancel();
    }
    _windowsController?.dispose();
    super.dispose();
  }

  Future<void> _initWindowsController() async {
    final controller = win.WebviewController();
    _windowsController = controller;
    _winSubs.add(
      controller.url.listen((url) {
        if (!mounted) return;
        final parsed = Uri.tryParse(url);
        if (parsed != null) setState(() => _currentUri = parsed);
      }),
    );
    _winSubs.add(
      controller.title.listen((value) {
        if (mounted && value.trim().isNotEmpty) {
          setState(() => _title = value.trim());
        }
      }),
    );
    _winSubs.add(
      controller.loadingState.listen((state) {
        if (!mounted) return;
        setState(() {
          _loading = state == win.LoadingState.loading;
          if (state == win.LoadingState.navigationCompleted) _progress = 100;
        });
      }),
    );
    _winSubs.add(
      controller.onLoadError.listen((status) {
        if (mounted) {
          setState(() {
            _loading = false;
            _error = 'WebView2 加载失败：$status';
          });
        }
      }),
    );
    try {
      await controller.initialize();
      await controller.loadUrl(widget.initialUri.toString());
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error =
              'Windows WebView2 不可用：请确认已安装 Microsoft Edge WebView2 Runtime';
        });
      }
    }
  }

  void _initController() {
    late final WebViewController controller;
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress.clamp(0, 100));
          },
          onPageStarted: (url) {
            if (!mounted) return;
            setState(() {
              _loading = true;
              _error = null;
              _currentUri = Uri.tryParse(url) ?? _currentUri;
            });
          },
          onPageFinished: (url) {
            if (!mounted) return;
            setState(() {
              _loading = false;
              _progress = 100;
              _currentUri = Uri.tryParse(url) ?? _currentUri;
            });
            controller.getTitle().then((value) {
              if (mounted && value != null && value.trim().isNotEmpty) {
                setState(() => _title = value.trim());
              }
            });
          },
          onWebResourceError: (error) {
            if (!mounted || error.isForMainFrame != true) return;
            setState(() {
              _loading = false;
              _error = error.description.isEmpty ? '页面加载失败' : error.description;
            });
          },
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri != null &&
                (uri.scheme == 'http' || uri.scheme == 'https')) {
              return NavigationDecision.navigate;
            }
            if (uri != null) unawaited(_launchSystem(uri));
            return NavigationDecision.prevent;
          },
        ),
      )
      ..loadRequest(widget.initialUri);
    _controller = controller;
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

  Future<void> _retry() async {
    if (_controller == null && _windowsController == null) return;
    setState(() {
      _loading = true;
      _error = null;
      _progress = 0;
    });
    if (_windowsController != null) {
      await _windowsController!.loadUrl(_currentUri.toString());
    } else {
      await _controller!.loadRequest(_currentUri);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _title.trim().isEmpty ? _currentUri.host : _title.trim();
    return Scaffold(
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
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
          if (_controller != null && _loading)
            LinearProgressIndicator(
              value: _progress > 0 ? _progress / 100 : null,
            ),
          Expanded(child: _body(context)),
        ],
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
    if (_windowsController != null) {
      return win.Webview(_windowsController!);
    }
    return WebViewWidget(controller: _controller!);
  }
}
