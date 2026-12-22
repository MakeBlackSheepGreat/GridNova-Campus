/// 内置浏览器页面：默认在应用内打开 HTTP(S) 链接，右上角可切换外部浏览器。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

typedef ExternalBrowserLauncher = Future<bool> Function(Uri uri);

class InAppBrowserPage extends StatefulWidget {
  const InAppBrowserPage({
    super.key,
    required this.initialUri,
    this.embeddedBuilder,
    this.externalLauncher,
  });

  final Uri initialUri;
  final WidgetBuilder? embeddedBuilder;
  final ExternalBrowserLauncher? externalLauncher;

  @override
  State<InAppBrowserPage> createState() => _InAppBrowserPageState();
}

class _InAppBrowserPageState extends State<InAppBrowserPage> {
  WebViewController? _controller;
  late Uri _currentUri = widget.initialUri;
  String _title = '';
  int _progress = 0;
  bool _loading = true;
  String? _error;

  bool get _hasTestBuilder => widget.embeddedBuilder != null;
  bool get _embeddedSupported {
    if (_hasTestBuilder) return true;
    if (kIsWeb) return false;
    // 官方 webview_flutter 当前覆盖 Android / iOS / macOS；其他平台使用明确降级页。
    return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
  }

  @override
  void initState() {
    super.initState();
    _title = widget.initialUri.host;
    if (_embeddedSupported && !_hasTestBuilder) _initController();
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
    if (_controller == null) return;
    setState(() {
      _loading = true;
      _error = null;
      _progress = 0;
    });
    await _controller!.loadRequest(_currentUri);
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
    return WebViewWidget(controller: _controller!);
  }
}
