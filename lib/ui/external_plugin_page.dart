/// 外部声明式插件的静态页面入口：读取已安装插件的 ui.page 视图并由宿主渲染。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../plugins/marketplace/plugin_store_service.dart';
import '../plugins/runtime/declarative_page.dart';
import '../plugins/runtime/declarative_views.dart';
import '../plugins/runtime/external_plugin.dart';
import '../plugins/runtime/plugin_manifest.dart';
import 'state/app_state.dart';

class ExternalPluginPage extends StatefulWidget {
  const ExternalPluginPage({
    super.key,
    required this.pluginId,
    this.viewId,
    this.store,
    this.pluginOverride,
  });
  final String pluginId;
  final String? viewId;
  final PluginStoreService? store;
  final ExternalPlugin? pluginOverride;

  @override
  State<ExternalPluginPage> createState() => _ExternalPluginPageState();
}

class _ExternalPluginPageState extends State<ExternalPluginPage> {
  bool _started = false;
  bool _loading = true;
  String? _error;
  PageDefinition? _page;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final plugin =
          widget.pluginOverride ??
          await (widget.store ?? context.read<AppState>().pluginStore)
              ?.loadActive(widget.pluginId);
      if (plugin == null) throw StateError('plugin unavailable');
      final requestedView = widget.viewId;
      final PageDefinition? page;
      if (requestedView != null) {
        page = plugin.views.page(requestedView);
      } else {
        PluginContribution? contribution;
        for (final c in plugin.manifest.contributes) {
          if (c.slot == 'ui.page') {
            contribution = c;
            break;
          }
        }
        if (contribution == null) throw StateError('no ui.page');
        page = plugin.views.page(contribution.view);
      }
      if (page == null) throw StateError('page missing');
      if (!mounted) return;
      setState(() {
        _page = page;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '插件页面不可用：请确认插件已启用且与当前宿主兼容';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (page == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('插件页面')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_error ?? '页面不可用'),
          ),
        ),
      );
    }
    return DeclarativePage(definition: page, data: const {});
  }
}
