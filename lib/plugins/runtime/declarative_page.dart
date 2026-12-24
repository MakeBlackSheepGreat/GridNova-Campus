import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../ui/breakpoints.dart';
import '../browser/link_opener.dart';
import 'declarative_views.dart';

/// P1/P9 宿主声明式视图渲染器。v1 保持原有节点，v2 增加布局、总览指标、
/// 进度、徽标、分段栏、折叠区与动作按钮；不执行任何插件脚本。
class DeclarativePage extends StatefulWidget {
  const DeclarativePage({
    super.key,
    required this.definition,
    required this.data,
    this.onAction,
    this.onSeededAction,
    this.onSeededActionChecked,
  });

  final PageDefinition definition;
  final Map<String, Object?> data;
  final void Function(String action)? onAction;

  /// 对话框动作：携带字段输入值运行流程（如试算），完成后页面数据刷新。
  final Future<void> Function(String action, Map<String, Object?> seed)?
  onSeededAction;

  /// 对话框动作的带结果版本；返回 false 时阻止 closeOnConfirm 关闭弹窗。
  final Future<bool> Function(String action, Map<String, Object?> seed)?
  onSeededActionChecked;

  @override
  State<DeclarativePage> createState() => _DeclarativePageState();
}

class _DeclarativePageState extends State<DeclarativePage> {
  final Map<String, int> _segments = {};
  final Map<String, bool> _toggles = {};
  final Map<V2CollapsibleSpec, bool> _expanded = {};
  final Map<String, String> _queries = {};
  final Map<String, TextEditingController> _queryControllers = {};
  final Map<String, int> _collectionFilters = {};
  final Map<String, int> _collectionSorts = {};
  final Map<String, int> _groupedDimensions = {};
  final Map<String, String?> _groupedFilters = {};
  final Map<String, bool> _groupedExpanded = {};
  Timer? _tickTimer;
  bool _tickerEnabled = false;

  TextEditingController _queryController(String key) =>
      _queryControllers.putIfAbsent(key, () => TextEditingController());

  @override
  void dispose() {
    _tickTimer?.cancel();
    for (final controller in _queryControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.valuesOf(context).enabled;
    if (enabled == _tickerEnabled) return;
    _tickerEnabled = enabled;
    _resetTickTimer();
    if (enabled) _scheduleOnLoad();
  }

  @override
  void didUpdateWidget(covariant DeclarativePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.definition != widget.definition) {
      if (_tickerEnabled) _scheduleOnLoad();
      _resetTickTimer();
    }
  }

  void _resetTickTimer() {
    _tickTimer?.cancel();
    if (!_tickerEnabled) return;
    final action = widget.definition.onTick;
    final seconds = widget.definition.tickSeconds;
    if (action == null || action.isEmpty || seconds == null) return;
    _tickTimer = Timer.periodic(Duration(seconds: seconds), (_) {
      if (mounted) widget.onAction?.call(action);
    });
  }

  void _scheduleOnLoad() {
    final action = widget.definition.onLoad;
    if (action == null || action.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onAction?.call(action);
    });
  }

  @override
  Widget build(BuildContext context) {
    final warm = widget.definition.background == 'warm';
    final dark = Theme.of(context).brightness == Brightness.dark;
    final pageBackground = warm
        ? (dark ? const Color(0xFF1E1710) : const Color(0xFFFFF8EC))
        : null;
    final appBarBackground =
        pageBackground ?? Theme.of(context).scaffoldBackgroundColor;
    final root = widget.definition.root;
    final Widget body;
    if (root is V2ColumnSpec) {
      body = SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, bottomNavPadding(context)),
        child: _build(root, null),
      );
    } else {
      body = _build(root, null);
    }
    return Scaffold(
      backgroundColor: pageBackground,
      appBar: AppBar(
        title: Text(
          widget.definition.titleRef == null
              ? widget.definition.title
              : _resolve(widget.definition.titleRef!, null),
        ),
        titleTextStyle: widget.definition.titleSize == null
            ? null
            : Theme.of(context).textTheme.titleLarge?.copyWith(
                fontSize: widget.definition.titleSize,
                fontWeight: FontWeight.w700,
              ),
        leading:
            widget.definition.routes['back'] == null || widget.onAction == null
            ? null
            : BackButton(onPressed: () => widget.onAction!('back')),
        backgroundColor: appBarBackground,
        scrolledUnderElevation: 0,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(child: body),
    );
  }

  String _resolve(ValueRef ref, Map<String, Object?>? row) {
    final field = ref.field;
    if (field != null) {
      if (row != null && row.containsKey(field)) {
        final value = row[field];
        if (value != null) return value.toString();
      }
      final pageValue = widget.data[field];
      if (pageValue != null) return pageValue.toString();
    }
    final template = ref.template;
    if (template != null) {
      return template.replaceAllMapped(
        RegExp(r'\{\{([a-zA-Z][a-zA-Z0-9_]*)\}\}'),
        (match) {
          final name = match[1]!;
          final rowValue = row?[name];
          if (rowValue is String || rowValue is num || rowValue is bool) {
            return rowValue.toString();
          }
          final pageValue = widget.data[name];
          return pageValue == null ? '' : pageValue.toString();
        },
      );
    }
    return ref.resolve(row);
  }

  Future<void> _openV2Dialog(V2DialogSpec spec, [Map<String, Object?>? row]) {
    final extraSeed = <String, Object?>{
      for (final entry in spec.seed.entries)
        entry.key: row?[entry.value] ?? widget.data[entry.value],
    };
    return showDialog<void>(
      context: context,
      builder: (_) => _V2DialogHost(
        spec: spec,
        extraSeed: Map.unmodifiable(extraSeed),
        resolveText: (ref) => _resolve(ref, row),
        buildNode: _build,
        onAction: widget.onAction,
        onSeededAction: widget.onSeededAction,
        onSeededActionChecked: widget.onSeededActionChecked,
      ),
    );
  }

  Future<void> _openManage(V2ManageSpec spec) async {
    final defaultIds = [for (final item in spec.items) item.id];
    final labels = {for (final item in spec.items) item.id: item.label};
    final seed = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => _V2ManageDialog(
        spec: spec,
        initialOrder: _v2OrderedIds(defaultIds, widget.data[spec.orderField]),
        initialPinned: _v2StringList(widget.data[spec.pinnedField]).toSet(),
        initialHidden: _v2StringList(widget.data[spec.hiddenField]).toSet(),
        labels: labels,
      ),
    );
    if (seed == null || !mounted) return;
    final seeded = widget.onSeededAction;
    if (seeded != null) {
      await seeded(spec.action, seed);
    } else {
      widget.onAction?.call(spec.action);
    }
  }

  Future<void> _openV2Sheet(V2SheetSpec spec) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        return Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLowest,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            MediaQuery.viewInsetsOf(sheetContext).bottom + 28,
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: scheme.outline,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  if (spec.title != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _resolve(spec.title!, null),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 14),
                  ] else
                    const SizedBox(height: 14),
                  _gapColumn([
                    for (final child in spec.children) _build(child, null),
                  ], 12),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openLink(
    String rawUrl, {
    bool reportFailure = true,
    bool builtIn = false,
  }) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      if (reportFailure && mounted) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(const SnackBar(content: Text('链接地址无效')));
      }
      return;
    }
    final ok = await BrowserLinkLauncher.open(
      context,
      uri,
      target: builtIn ? LinkOpenTarget.builtIn : LinkOpenTarget.external,
    );
    if (!ok && reportFailure && mounted) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(const SnackBar(content: Text('无法打开链接')));
    }
  }

  Widget _buildGroupedCollection(V2GroupedCollectionSpec node) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final muted = scheme.onSurfaceVariant.withValues(alpha: 0.72);
    final cardFill = dark
        ? scheme.surfaceContainerHighest
        : Color.alphaBlend(
            scheme.onSurface.withValues(alpha: 0.08),
            scheme.surface,
          );
    final border = scheme.outline.withValues(alpha: dark ? 0.55 : 0.34);
    final key = 'grouped:${node.id}';
    final dimIndex = (_groupedDimensions[key] ?? node.defaultDimension).clamp(
      0,
      node.dimensions.length - 1,
    );
    final dimension = node.dimensions[dimIndex];
    final raw = widget.data[node.bind];
    final rows = raw is List
        ? raw.whereType<Map>().map((e) => e.cast<String, Object?>()).toList()
        : <Map<String, Object?>>[];

    int rank(String value) {
      final index = dimension.order.indexOf(value);
      return index >= 0 ? index : dimension.order.length;
    }

    List<String> sortedGroups(Iterable<String> keys) {
      final result = keys.toList();
      result.sort((a, b) {
        final byOrder = rank(a).compareTo(rank(b));
        return byOrder != 0 ? byOrder : a.compareTo(b);
      });
      return result;
    }

    final allGroups = <String, List<Map<String, Object?>>>{};
    for (final row in rows) {
      final group = (row[dimension.field] ?? '').toString();
      (allGroups[group] ??= []).add(row);
    }
    final allKeys = sortedGroups(allGroups.keys);
    final filter = _groupedFilters[key];
    final shownRows = filter == null
        ? rows
        : rows
              .where((row) => (row[dimension.field] ?? '').toString() == filter)
              .toList();
    final groups = <String, List<Map<String, Object?>>>{};
    for (final row in shownRows) {
      final group = (row[dimension.field] ?? '').toString();
      (groups[group] ??= []).add(row);
    }
    final groupKeys = sortedGroups(groups.keys);

    final segmented = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: cardFill,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          for (var i = 0; i < node.dimensions.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (i == dimIndex) return;
                  setState(() {
                    _groupedDimensions[key] = i;
                    _groupedFilters[key] = null;
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == dimIndex ? scheme.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    node.dimensions[i].label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: i == dimIndex
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: i == dimIndex
                          ? scheme.onPrimary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    Widget chip(String label, String? value) {
      final selected = filter == value;
      final color = selected ? scheme.primary : scheme.onSurfaceVariant;
      return Padding(
        padding: const EdgeInsets.only(right: 7),
        child: GestureDetector(
          onTap: () => setState(() => _groupedFilters[key] = value),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: selected
                  ? scheme.primary.withValues(alpha: 0.14)
                  : cardFill,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected ? scheme.primary : scheme.outline,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: color,
              ),
            ),
          ),
        ),
      );
    }

    final sections = <Widget>[];
    for (final group in groupKeys) {
      final groupRows = groups[group]!;
      final expandedKey = '$key|$dimIndex|$group';
      final expanded = _groupedExpanded.putIfAbsent(
        expandedKey,
        () => node.initialExpanded.contains(group),
      );
      var sum = 0.0;
      for (final row in groupRows) {
        final value = row[node.sumField];
        sum += value is num
            ? value.toDouble()
            : double.tryParse(value?.toString() ?? '') ?? 0;
      }
      final countText = node.countTemplate
          .replaceAll('{{count}}', groupRows.length.toString())
          .replaceAll('{{group}}', group);
      final sumText = node.sumTemplate
          .replaceAll('{{sum}}', sum.toStringAsFixed(1))
          .replaceAll('{{count}}', groupRows.length.toString());
      final dotColor = _toneColor(
        context,
        dimension.tones[group] ?? 'neutral',
        text: true,
      );
      sections.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () =>
                    setState(() => _groupedExpanded[expandedKey] = !expanded),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: cardFill,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: dotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Text(
                        group,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        countText,
                        style: TextStyle(fontSize: 10.5, color: muted),
                      ),
                      const Spacer(),
                      Text(
                        sumText,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 3),
                      Icon(
                        expanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 18,
                        color: muted,
                      ),
                    ],
                  ),
                ),
              ),
              if (expanded) ...[
                const SizedBox(height: 6),
                for (final row in groupRows)
                  Padding(
                    padding: const EdgeInsets.only(left: 6, bottom: 5),
                    child: _build(node.item, row),
                  ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        segmented,
        if (allKeys.length > 1) ...[
          const SizedBox(height: 9),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: [
                chip(node.filterAllLabel, null),
                for (final group in allKeys)
                  chip('$group · ${allGroups[group]!.length}', group),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        if (shownRows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Center(child: Text(node.emptyText)),
          )
        else
          ...sections,
      ],
    );
  }

  Future<void> _openActionRowUrl(String rawUrl, {bool builtIn = false}) async {
    final url = rawUrl.trim();
    final uri = Uri.tryParse(url);
    final isTel = uri?.scheme == 'tel';
    if (uri == null ||
        (!isTel && uri.scheme != 'http' && uri.scheme != 'https')) {
      _showActionRowFailure(url, isTel, error: true);
      return;
    }
    var ok = false;
    if (isTel) {
      try {
        ok = await launchUrl(uri, mode: LaunchMode.platformDefault);
      } catch (_) {
        ok = false;
      }
    } else {
      ok = await BrowserLinkLauncher.open(
        context,
        uri,
        target: builtIn ? LinkOpenTarget.builtIn : LinkOpenTarget.external,
      );
    }
    if (!ok) _showActionRowFailure(url, isTel, error: false);
  }

  void _showActionRowFailure(String url, bool isTel, {required bool error}) {
    if (!mounted) return;
    final value = isTel && url.startsWith('tel:') ? url.substring(4) : url;
    final text = isTel
        ? (error ? '号码：$value' : '拨号失败，号码：$value')
        : (error ? '链接：$url' : '打不开浏览器，链接：$url');
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Widget _build(ViewNode node, [Map<String, Object?>? row]) {
    if (node is ListViewSpec) {
      final value = widget.data[node.bind];
      final rows = value is List ? value : const [];
      if (rows.isEmpty) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(node.emptyText),
          ),
        );
      }
      return ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: rows.length,
        itemBuilder: (context, index) => _build(
          node.item,
          rows[index] is Map
              ? (rows[index] as Map).cast<String, Object?>()
              : null,
        ),
      );
    }
    if (node is CardSpec) {
      return Card(
        child: ListTile(
          title: Text(_resolve(node.title, row)),
          subtitle: node.subtitle == null
              ? null
              : Text(_resolve(node.subtitle!, row)),
          trailing: node.trailing == null
              ? null
              : Text(_resolve(node.trailing!, row)),
        ),
      );
    }
    if (node is TextSpec) return Text(_resolve(node.value, row));
    if (node is MenuSpec) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (node.title.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                node.title,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          for (final group in node.groups)
            ExpansionTile(
              title: Text(group.title),
              children: [
                for (final item in group.items)
                  ListTile(
                    leading: const Icon(Icons.chevron_right),
                    title: Text(item),
                  ),
              ],
            ),
        ],
      );
    }
    if (node is V2ColumnSpec) {
      return _gapColumn([
        for (final child in node.children) _build(child, row),
      ], node.gap);
    }
    if (node is V2RowSpec) {
      final children = [
        for (var i = 0; i < node.children.length; i++)
          if (node.children[i] is V2IconSpec)
            _build(node.children[i], row)
          else
            Expanded(
              flex: i < node.flex.length ? node.flex[i] : 1,
              child: _build(node.children[i], row),
            ),
      ];
      return Row(
        crossAxisAlignment: switch (node.alignment) {
          'center' => CrossAxisAlignment.center,
          'end' => CrossAxisAlignment.end,
          _ => CrossAxisAlignment.start,
        },
        children: _withGaps(children, node.gap),
      );
    }
    if (node is V2PanelSpec) {
      final scheme = Theme.of(context).colorScheme;
      final dark = Theme.of(context).brightness == Brightness.dark;
      final (Color fill, Color border) = switch (node.tone) {
        'warm' =>
          dark
              ? (const Color(0xFF2A2114), const Color(0xFF7A5B2A))
              : (const Color(0xFFFFF5E6), const Color(0xFFE2B77C)),
        'card' => (
          dark
              ? scheme.surfaceContainerHighest
              : Color.alphaBlend(
                  scheme.onSurface.withValues(alpha: 0.08),
                  scheme.surface,
                ),
          scheme.outline.withValues(alpha: dark ? 0.55 : 0.34),
        ),
        'primary' || 'accent' => (
          scheme.primaryContainer.withValues(alpha: dark ? 0.55 : 0.72),
          scheme.primary.withValues(alpha: 0.35),
        ),
        'success' => (
          const Color(0xFF2E8B57).withValues(alpha: dark ? 0.18 : 0.12),
          const Color(0xFF2E8B57).withValues(alpha: 0.35),
        ),
        'warning' => (
          const Color(0xFFD58A1F).withValues(alpha: dark ? 0.18 : 0.14),
          const Color(0xFFD58A1F).withValues(alpha: 0.4),
        ),
        'danger' => (
          scheme.error.withValues(alpha: 0.12),
          scheme.error.withValues(alpha: 0.35),
        ),
        'neutral' => (
          scheme.surfaceContainerHighest.withValues(alpha: dark ? 0.75 : 0.65),
          scheme.outline.withValues(alpha: 0.25),
        ),
        _ => (
          scheme.surfaceContainerLowest.withValues(alpha: dark ? 0.82 : 0.92),
          scheme.outline.withValues(alpha: 0.22),
        ),
      };
      return Container(
        padding: EdgeInsets.fromLTRB(
          node.paddingLeft ?? node.padding,
          node.padding,
          node.padding,
          node.padding,
        ),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(node.radius),
          border: Border.all(color: border),
        ),
        child: _gapColumn([
          for (final child in node.children) _build(child, row),
        ], node.gap),
      );
    }
    if (node is V2TextSpec) {
      final scheme = Theme.of(context).colorScheme;
      var colorName = node.color;
      final colorField = node.colorField;
      if (colorField != null) {
        final rawValue = row != null && row[colorField] != null
            ? row[colorField]
            : widget.data[colorField];
        final value = (rawValue ?? '').toString().trim();
        if (value.isNotEmpty) colorName = value;
      }
      final color = _toneColor(context, colorName, text: true);
      final size = switch (node.style) {
        'display' => 34.0,
        'headline' => 26.0,
        'title' => 20.0,
        'subtitle' => 16.0,
        'cardTitle' => 13.5,
        'caption' => 12.5,
        'label' => 13.5,
        'meta' => 11.0,
        'tiny' => 10.5,
        'small' => 11.0,
        'bannerTitle' => 12.0,
        'tileTitle' => 12.5,
        'micro' => 9.5,
        _ => 14.0,
      };
      final weight = switch (node.style) {
        'display' || 'headline' || 'title' => FontWeight.w700,
        'subtitle' || 'cardTitle' || 'meta' || 'bannerTitle' => FontWeight.w600,
        'tileTitle' => FontWeight.w500,
        _ => FontWeight.w400,
      };
      return Text(
        _resolve(node.value, row),
        textAlign: switch (node.align) {
          'center' => TextAlign.center,
          'end' => TextAlign.end,
          _ => TextAlign.start,
        },
        style: TextStyle(
          fontSize: size,
          fontWeight: weight,
          height: switch (node.style) {
            'cardTitle' => 1.35,
            'tiny' => 1.5,
            'small' => 1.65,
            'bannerTitle' => 1.35,
            'tileTitle' => 1.35,
            'micro' => 1.35,
            _ => 1.35,
          },
          color: color == scheme.onSurface ? null : color,
        ),
        maxLines: node.maxLines,
        overflow: node.maxLines == null ? null : TextOverflow.ellipsis,
      );
    }
    if (node is V2MetricSpec) {
      final scheme = Theme.of(context).colorScheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _resolve(node.label, row),
            style: TextStyle(
              fontSize: 12.5,
              color: _toneColor(
                context,
                'onSurface',
                text: true,
              ).withValues(alpha: 0.72),
            ),
          ),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  _resolve(node.value, row),
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                    color: _toneColor(context, node.tone, text: true),
                  ),
                ),
              ),
              if (node.trailing != null)
                Text(
                  _resolve(node.trailing!, row),
                  style: TextStyle(
                    fontSize: 12,
                    color: _toneColor(context, node.tone, text: true),
                  ),
                ),
            ],
          ),
          if (node.caption != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _resolve(node.caption!, row),
                style: TextStyle(
                  fontSize: 12.5,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.78),
                ),
              ),
            ),
        ],
      );
    }
    if (node is V2WhenSpec) {
      final bool matches;
      if (node.toggleId != null) {
        final value = _toggles[node.toggleId!] ?? false;
        matches = value == node.toggleEquals;
      } else if (node.varName != null) {
        final value = row != null && row[node.varName!] != null
            ? row[node.varName!]
            : widget.data[node.varName!];
        final expected = node.varEquals;
        matches =
            value == expected ||
            (value != null &&
                expected != null &&
                value.toString() == expected.toString());
      } else {
        final selected = _segments['id:${node.segment}'] ?? 0;
        matches = selected == node.equals;
      }
      if (!matches) return const SizedBox.shrink();
      return _gapColumn([
        for (final child in node.children) _build(child, row),
      ], node.children.length > 1 ? 12 : 0);
    }
    if (node is V2TagSpec) {
      final label = _resolve(node.label, row).trim();
      if (label.isEmpty) return const SizedBox.shrink();
      var tone = node.tone;
      final toneField = node.toneField;
      if (toneField != null) {
        final raw = row != null && row[toneField] != null
            ? row[toneField]
            : widget.data[toneField];
        final value = (raw ?? '').toString().trim();
        if (value.isNotEmpty) tone = value;
      }
      final color = _toneColor(context, tone, text: true);
      return Align(
        alignment: Alignment.centerLeft,
        widthFactor: 1,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 8.5,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      );
    }
    if (node is V2WrapSpec) {
      return Wrap(
        spacing: node.spacing,
        runSpacing: node.runSpacing,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [for (final child in node.children) _build(child, row)],
      );
    }
    if (node is V2GroupedCollectionSpec) {
      return _buildGroupedCollection(node);
    }
    if (node is V2CollectionSpec) {
      final key = node.id.isEmpty
          ? 'node:${identityHashCode(node)}'
          : 'id:${node.id}';
      final queryRaw = (_queries[key] ?? '').trim();
      final query = queryRaw.toLowerCase();
      final filterIndex = _collectionFilters[key] ?? -1;
      final sortIndex = _collectionSorts[key] ?? -1;
      final raw = widget.data[node.bind];
      var rows = raw is List
          ? raw.whereType<Map>().map((e) => e.cast<String, Object?>()).toList()
          : <Map<String, Object?>>[];
      if (query.isNotEmpty) {
        final searchFields = node.searchFields.isEmpty
            ? [node.titleField]
            : node.searchFields;
        rows = rows
            .where(
              (row) => searchFields.any(
                (field) =>
                    (row[field] ?? '').toString().toLowerCase().contains(query),
              ),
            )
            .toList();
      }
      if (filterIndex >= 0 && filterIndex < node.filters.length) {
        final filter = node.filters[filterIndex];
        rows = rows
            .where(
              (row) =>
                  row[filter.field] == filter.value ||
                  row[filter.field]?.toString() == filter.value.toString(),
            )
            .toList();
      }
      if (sortIndex >= 0 && sortIndex < node.sorts.length) {
        final sort = node.sorts[sortIndex];
        rows.sort((a, b) {
          int c;
          if (sort.numeric) {
            c = (num.tryParse(a[sort.field]?.toString() ?? '') ?? 0).compareTo(
              num.tryParse(b[sort.field]?.toString() ?? '') ?? 0,
            );
          } else {
            c = (a[sort.field]?.toString() ?? '').compareTo(
              b[sort.field]?.toString() ?? '',
            );
          }
          return sort.descending ? -c : c;
        });
      }
      final groups = <String, List<Map<String, Object?>>>{};
      if (node.groupField != null) {
        for (final row in rows) {
          final group = (row[node.groupField!] ?? '').toString();
          (groups[group] ??= []).add(row);
        }
      }
      final groupKeys = groups.keys.toList()
        ..sort((a, b) {
          final byCount = groups[b]!.length.compareTo(groups[a]!.length);
          return byCount != 0 ? byCount : a.compareTo(b);
        });
      final statsRow = <String, Object?>{
        'count': rows.length,
        'groups': groupKeys.length,
        'query': queryRaw,
      };
      if (rows.isEmpty && node.hideWhenEmpty) {
        return const SizedBox.shrink();
      }
      final controller = _queryController(key);
      final scheme = Theme.of(context).colorScheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (node.searchHint != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SizedBox(
                height: 38,
                child: TextField(
                  controller: controller,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: node.searchHint,
                    hintStyle: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 17,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
                    ),
                    prefixIconConstraints: const BoxConstraints(minWidth: 34),
                    suffixIcon: queryRaw.isEmpty
                        ? null
                        : IconButton(
                            tooltip: '清空搜索',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 34),
                            icon: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: scheme.onSurfaceVariant.withValues(
                                alpha: 0.65,
                              ),
                            ),
                            onPressed: () {
                              controller.clear();
                              setState(() => _queries[key] = '');
                            },
                          ),
                    filled: true,
                    fillColor: Color.alphaBlend(
                      scheme.onSurface.withValues(alpha: 0.08),
                      scheme.surface,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: scheme.outline),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: scheme.outline),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: scheme.primary),
                    ),
                  ),
                  onChanged: (value) => setState(() => _queries[key] = value),
                ),
              ),
            ),
          if (node.filters.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('全部'),
                      selected: filterIndex < 0,
                      onSelected: (_) =>
                          setState(() => _collectionFilters[key] = -1),
                    ),
                    for (var i = 0; i < node.filters.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ChoiceChip(
                          label: Text(node.filters[i].label),
                          selected: filterIndex == i,
                          onSelected: (_) => setState(
                            () => _collectionFilters[key] = filterIndex == i
                                ? -1
                                : i,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (node.sorts.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: PopupMenuButton<int>(
                onSelected: (value) =>
                    setState(() => _collectionSorts[key] = value),
                itemBuilder: (_) => [
                  const PopupMenuItem<int>(value: -1, child: Text('默认顺序')),
                  for (var i = 0; i < node.sorts.length; i++)
                    PopupMenuItem<int>(
                      value: i,
                      child: Text(node.sorts[i].label),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.sort_rounded, size: 18),
                      const SizedBox(width: 6),
                      Text(
                        '排序：${sortIndex >= 0 && sortIndex < node.sorts.length ? node.sorts[sortIndex].label : '默认顺序'}',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (node.header.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final child in node.header) _build(child, statsRow),
              ],
            ),
          const SizedBox(height: 6),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Text(
                  node.emptyText
                      .replaceAll('{{query}}', queryRaw)
                      .replaceAll('{{count}}', rows.length.toString()),
                ),
              ),
            )
          else if (node.groupField != null)
            for (final groupKey in groupKeys) ...[
              _V2CollectionGroupHeader(
                label: groupKey,
                countText: _resolve(node.groupCountTemplate!, {
                  'value': groupKey,
                  'count': groups[groupKey]!.length,
                }),
              ),
              for (final row in groups[groupKey]!)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _build(node.item, row),
                ),
              const SizedBox(height: 6),
            ]
          else
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _build(node.item, row),
              ),
        ],
      );
    }
    if (node is V2ToggleSpec) {
      final on = _toggles[node.id] ?? false;
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(() => _toggles[node.id] = !on),
          icon: Icon(
            on ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            size: 18,
          ),
          label: Text(
            _resolve(on ? (node.altLabel ?? node.label) : node.label, row),
          ),
        ),
      );
    }
    if (node is V2DialogSpec) {
      final useAlt =
          node.altLabel != null &&
          node.altWhen != null &&
          (row?.containsKey(node.altWhen!) == true
                  ? row![node.altWhen!]
                  : widget.data[node.altWhen!]) ==
              true;
      return Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton(
          onPressed: () => _openV2Dialog(node, row),
          child: Text(_resolve(useAlt ? node.altLabel! : node.label, row)),
        ),
      );
    }
    if (node is V2SheetSpec) {
      if (node.variant == 'row') {
        final scheme = Theme.of(context).colorScheme;
        final muted = scheme.onSurfaceVariant.withValues(alpha: 0.72);
        final subtitle = node.subtitle == null
            ? ''
            : _resolve(node.subtitle!, row);
        return InkWell(
          onTap: () => _openV2Sheet(node),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
            child: Row(
              children: [
                Icon(
                  _v2IconData(node.icon),
                  size: 19,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _resolve(node.label, row),
                        maxLines: node.maxLines,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, height: 1.3),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          style: TextStyle(fontSize: 10.5, color: muted),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(_v2IconData(node.trailingIcon), size: 18, color: muted),
              ],
            ),
          ),
        );
      }
      return Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton(
          onPressed: () => _openV2Sheet(node),
          child: Text(_resolve(node.label, row)),
        ),
      );
    }
    if (node is V2ActionRowSpec) {
      final scheme = Theme.of(context).colorScheme;
      final muted = scheme.onSurfaceVariant.withValues(alpha: 0.72);
      final label = _resolve(node.label, row);
      final subtitle = node.subtitle == null
          ? ''
          : _resolve(node.subtitle!, row);
      final badge = node.badge == null ? '' : _resolve(node.badge!, row);
      final trailingText = node.trailingText == null
          ? ''
          : _resolve(node.trailingText!, row);
      final iconColor = node.iconTone == 'neutral'
          ? scheme.onSurfaceVariant
          : _toneColor(context, node.iconTone, text: true);
      final trailingColor = _toneColor(context, node.trailingTone, text: true);
      void onTap() {
        final rawUrl = node.url == null ? '' : _resolve(node.url!, row).trim();
        if (rawUrl.isNotEmpty) {
          _openActionRowUrl(rawUrl, builtIn: node.target == 'builtIn');
          return;
        }
        if (node.action.isNotEmpty) widget.onAction?.call(node.action);
      }

      return InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
          child: Row(
            children: [
              Icon(_v2IconData(node.icon), size: 19, color: iconColor),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, height: 1.35),
                          ),
                        ),
                        if (badge.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          _V2InlineBadge(
                            label: badge,
                            color: _toneColor(
                              context,
                              node.badgeTone,
                              text: true,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(fontSize: 10.5, color: muted),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailingText.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  trailingText,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: trailingColor,
                  ),
                ),
              ],
              if (node.trailingIcon != null) ...[
                const SizedBox(width: 6),
                Icon(
                  _v2IconData(node.trailingIcon!),
                  size: node.trailingIcon == 'openInNew' ? 15 : 18,
                  color: muted.withValues(
                    alpha: node.trailingIcon == 'openInNew' ? 0.6 : 0.72,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }
    if (node is V2ChipsSpec) {
      final color = _toneColor(context, node.tone, text: true);
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final item in node.items)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: color.withValues(alpha: 0.28)),
              ),
              child: Text(
                item,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ),
        ],
      );
    }
    if (node is V2LinkSpec) {
      if (node.variant == 'card') {
        final scheme = Theme.of(context).colorScheme;
        final accent = _toneColor(context, node.tone, text: true);
        return InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: () => _openLink(
            _resolve(node.url, row),
            reportFailure: node.reportFailure,
            builtIn: node.target == 'builtIn',
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: accent.withValues(alpha: 0.30)),
            ),
            child: Row(
              children: [
                Icon(_v2IconData(node.icon), size: 18, color: accent),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _resolve(node.label, row),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                      if (node.subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          _resolve(node.subtitle!, row),
                          style: TextStyle(
                            fontSize: 10,
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: 0.65,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(
                  Icons.open_in_new_rounded,
                  size: 16,
                  color: accent.withValues(alpha: 0.7),
                ),
              ],
            ),
          ),
        );
      }
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => _openLink(
            _resolve(node.url, row),
            reportFailure: node.reportFailure,
            builtIn: node.target == 'builtIn',
          ),
          icon: const Icon(Icons.open_in_new_rounded, size: 16),
          label: Text(_resolve(node.label, row)),
        ),
      );
    }
    if (node is V2IconSpec) {
      return Icon(
        _v2IconData(node.name),
        size: node.size,
        color: _toneColor(context, node.tone, text: true),
      );
    }
    if (node is V2ParagraphsSpec) {
      final scheme = Theme.of(context).colorScheme;
      final raw = widget.data[node.bind];
      final items = raw is List
          ? raw.whereType<Map>().map((e) => e.cast<String, Object?>()).toList()
          : <Map<String, Object?>>[];
      if (items.isEmpty) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Center(child: Text(node.emptyText)),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final item in items)
            if ((item['title'] ?? '').toString().trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 18, 2, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 3,
                          height: 13,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item['title'].toString(),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if ((item['text'] ?? '').toString().trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        item['text'].toString(),
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.75,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
                child: Text(
                  (item['text'] ?? '').toString(),
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.75,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
        ],
      );
    }
    if (node is V2CalendarSpec) {
      final rawMarks = node.marks.isEmpty ? null : widget.data[node.marks];
      final marks = <Map<String, Object?>>[
        if (rawMarks is List)
          for (final item in rawMarks)
            if (item is Map)
              {
                for (final entry in item.entries)
                  entry.key.toString(): entry.value,
              },
      ];
      return _V2CalendarView(
        key: ValueKey('calendar-${node.id}'),
        month: _resolve(node.month, row),
        marks: marks,
      );
    }
    if (node is V2BarsSpec) {
      final scheme = Theme.of(context).colorScheme;
      final values = <double>[
        for (final item in node.items)
          double.tryParse(_resolve(item.value, row)) ?? 0.0,
      ];
      var autoMax = 0.0;
      for (final value in values) {
        if (value > autoMax) autoMax = value;
      }
      if (autoMax <= 0) autoMax = 1;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < node.items.length; index++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(
                    width: 92,
                    child: Text(
                      _resolve(node.items[index].label, row),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Stack(
                      children: [
                        Container(
                          height: 8,
                          decoration: BoxDecoration(
                            color: scheme.onSurface.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        FractionallySizedBox(
                          widthFactor: _barRatio(
                            values[index],
                            node.items[index].max == null
                                ? autoMax
                                : double.tryParse(
                                        _resolve(node.items[index].max!, row),
                                      ) ??
                                      autoMax,
                          ),
                          child: Container(
                            height: 8,
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 28,
                    child: Text(
                      _resolve(node.items[index].value, row),
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }
    if (node is V2ProgressSpec) {
      final color = _toneColor(context, node.tone, text: true);
      final scheme = Theme.of(context).colorScheme;
      final raw = node.valueRef == null
          ? node.value
          : double.tryParse(_resolve(node.valueRef!, row)) ?? node.value;
      final progressValue = raw.clamp(0.0, 1.0).toDouble();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (node.label != null || node.trailing != null)
            Row(
              children: [
                if (node.label != null)
                  Expanded(
                    child: Text(
                      _resolve(node.label!, row),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ),
                if (node.trailing != null)
                  Text(
                    _resolve(node.trailing!, row),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
              ],
            ),
          if (node.label != null || node.trailing != null)
            const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progressValue,
              minHeight: 8,
              backgroundColor: scheme.onSurface.withValues(alpha: 0.10),
              color: color,
            ),
          ),
        ],
      );
    }
    if (node is V2BadgeSpec) {
      final color = _toneColor(context, node.tone, text: true);
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.28)),
          ),
          child: Text(
            _resolve(node.label, row),
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      );
    }
    if (node is V2DividerSpec) {
      return Divider(
        height: node.thickness,
        thickness: node.thickness,
        indent: node.indent,
        endIndent: node.endIndent,
        color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.35),
      );
    }
    if (node is V2SpacerSpec) return SizedBox(height: node.height);
    if (node is V2PaddingSpec) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          node.left,
          node.top,
          node.right,
          node.bottom,
        ),
        child: _gapColumn([
          for (final child in node.children) _build(child, row),
        ], 0),
      );
    }
    if (node is V2CollapsibleSpec) {
      final expanded = _expanded[node] ?? node.initiallyExpanded;
      final scheme = Theme.of(context).colorScheme;
      final dark = Theme.of(context).brightness == Brightness.dark;
      return Container(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLowest.withValues(
            alpha: dark ? 0.82 : 0.92,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: scheme.outline.withValues(alpha: 0.24)),
        ),
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => setState(() => _expanded[node] = !expanded),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 15, 14, 15),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _resolve(node.title, row),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (node.subtitle != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                _resolve(node.subtitle!, row),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: scheme.onSurfaceVariant.withValues(
                                    alpha: 0.8,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Icon(
                      expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
            if (expanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: _gapColumn([
                  for (final child in node.children) _build(child, row),
                ], 12),
              ),
          ],
        ),
      );
    }
    if (node is V2SegmentedSpec) {
      final key = node.id.isEmpty
          ? 'node:${identityHashCode(node)}'
          : 'id:${node.id}';
      final selected = (_segments[key] ?? node.selected).clamp(
        0,
        node.options.length - 1,
      );
      final scheme = Theme.of(context).colorScheme;
      final active = scheme.primary;
      return Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.75),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outline.withValues(alpha: 0.24)),
        ),
        child: Row(
          children: [
            for (var i = 0; i < node.options.length; i++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _segments[key] = i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected == i ? active : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      node.options[i],
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: selected == i
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selected == i
                            ? scheme.onPrimary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }
    if (node is V2ManageSpec) {
      return Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: () => _openManage(node),
          icon: const Icon(Icons.tune_rounded, size: 17),
          label: Text(node.label),
        ),
      );
    }
    if (node is V2ManagedSectionsSpec) {
      final defaultIds = [for (final item in node.items) item.id];
      final ordered = _v2VisibleSectionOrder(
        defaultIds,
        widget.data[node.orderField],
        widget.data[node.pinnedField],
      );
      final hidden = _v2StringList(widget.data[node.hiddenField]).toSet();
      final byId = {for (final item in node.items) item.id: item};
      final visible = <Widget>[];
      for (final id in ordered) {
        if (hidden.contains(id)) continue;
        final section = byId[id];
        if (section == null) continue;
        final children = <Widget>[
          for (final child in section.children) _build(child, row),
        ];
        visible.add(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _V2ManagedSectionHeader(title: section.title, icon: section.icon),
              if (children.isNotEmpty) _gapColumn(children, 12),
            ],
          ),
        );
      }
      return _gapColumn(visible, 8);
    }
    if (node is V2SelectSpec) {
      final options = <({String value, String label})>[];
      final rawOptions = widget.data[node.bind];
      if (rawOptions is List) {
        for (final raw in rawOptions) {
          if (raw is! Map) continue;
          final value = raw[node.valueField]?.toString() ?? '';
          final label = raw[node.labelField]?.toString() ?? '';
          if (label.isEmpty) continue;
          options.add((value: value, label: label));
        }
      }
      final rawSelected = (widget.data[node.selected] ?? '').toString();
      final selected = options.any((option) => option.value == rawSelected)
          ? rawSelected
          : options.isEmpty
          ? ''
          : options.first.value;
      final seeded = widget.onSeededAction;
      return InputDecorator(
        decoration: InputDecoration(
          labelText: node.label,
          border: const OutlineInputBorder(),
          isDense: true,
          contentPadding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: options.isEmpty ? null : selected,
            isExpanded: true,
            items: [
              for (final option in options)
                DropdownMenuItem(
                  value: option.value,
                  child: Text(option.label),
                ),
            ],
            onChanged: options.isEmpty
                ? null
                : (value) {
                    if (value == null) return;
                    if (seeded != null) {
                      seeded(node.action, {node.seedField: value});
                    } else {
                      widget.onAction?.call(node.action);
                    }
                  },
          ),
        ),
      );
    }
    if (node is V2TapSpec) {
      final seeded = widget.onSeededAction;
      final onTap = seeded != null
          ? () {
              final seedValues = <String, Object?>{
                for (final entry in node.seed.entries)
                  entry.key: (row != null && row[entry.value] != null)
                      ? row[entry.value]
                      : widget.data[entry.value],
              };
              seeded(node.action, seedValues);
            }
          : widget.onAction == null
          ? null
          : () => widget.onAction!(node.action);
      return InkWell(
        borderRadius: BorderRadius.circular(node.radius),
        onTap: onTap,
        child: _gapColumn([
          for (final child in node.children) _build(child, row),
        ], 0),
      );
    }
    if (node is V2ButtonSpec) {
      final seeded = widget.onSeededAction;
      final canSeed = node.seed.isNotEmpty && seeded != null;
      final enabled =
          node.enabled &&
          node.action.isNotEmpty &&
          (widget.onAction != null || seeded != null);
      final scheme = Theme.of(context).colorScheme;
      final color = _toneColor(context, node.tone, text: true);
      final child = Text(_resolve(node.label, row));
      final onTap = !enabled
          ? null
          : canSeed
          ? () {
              final seedValues = <String, Object?>{
                for (final entry in node.seed.entries)
                  entry.key: (row != null && row[entry.value] != null)
                      ? row[entry.value]
                      : widget.data[entry.value],
              };
              seeded(node.action, seedValues);
            }
          : () {
              if (widget.onAction != null) {
                widget.onAction!(node.action);
              } else {
                seeded?.call(node.action, const {});
              }
            };
      if (node.tone == 'surface' || node.tone == 'neutral') {
        return OutlinedButton(onPressed: onTap, child: child);
      }
      return FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: node.tone == 'accent'
              ? scheme.onPrimary
              : Colors.white,
        ),
        child: child,
      );
    }
    throw StateError('Unsupported view node');
  }

  Color _toneColor(BuildContext context, String tone, {bool text = false}) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return switch (tone) {
      'warm' => dark ? const Color(0xFFF2C27B) : const Color(0xFF9A6413),
      'primary' || 'accent' => scheme.primary,
      'success' => dark ? const Color(0xFF7ADFA8) : const Color(0xFF237A52),
      'warning' => dark ? const Color(0xFFFFC46B) : const Color(0xFF9A6400),
      'danger' => scheme.error,
      'neutral' => scheme.onSurfaceVariant,
      'muted' => scheme.onSurfaceVariant.withValues(alpha: 0.72),
      _ => scheme.onSurface,
    };
  }

  Widget _gapColumn(List<Widget> children, double gap) {
    final out = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) out.add(SizedBox(height: gap));
      out.add(children[i]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: out,
    );
  }

  List<Widget> _withGaps(List<Widget> children, double gap) {
    final out = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) out.add(SizedBox(width: gap));
      out.add(children[i]);
    }
    return out;
  }
}

double _barRatio(double value, double max) {
  if (max <= 0) return 0;
  final ratio = value / max;
  if (ratio.isNaN || ratio.isInfinite || ratio < 0) return 0;
  if (ratio > 1) return 1;
  return ratio;
}

class _V2CalendarView extends StatefulWidget {
  const _V2CalendarView({super.key, required this.month, required this.marks});

  final String month;
  final List<Map<String, Object?>> marks;

  @override
  State<_V2CalendarView> createState() => _V2CalendarViewState();
}

class _V2CalendarViewState extends State<_V2CalendarView> {
  late int _year;
  late int _month;
  String? _selected;

  @override
  void initState() {
    super.initState();
    _applyMonth(widget.month);
  }

  @override
  void didUpdateWidget(covariant _V2CalendarView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.month != widget.month) _applyMonth(widget.month);
  }

  void _applyMonth(String value) {
    final parsed = DateTime.tryParse('${value.trim()}-01');
    final now = DateTime.now();
    _year = parsed?.year ?? now.year;
    _month = parsed?.month ?? now.month;
  }

  void _shift(int delta) {
    final next = DateTime(_year, _month + delta, 1);
    setState(() {
      _year = next.year;
      _month = next.month;
      _selected = null;
    });
  }

  Color _markColor(ColorScheme scheme, String tone) {
    switch (tone) {
      case 'success':
        return const Color(0xFF2E7D32);
      case 'warning':
        return const Color(0xFFED6C02);
      case 'danger':
        return scheme.error;
      case 'neutral':
        return scheme.outline;
      default:
        return scheme.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final firstDay = DateTime(_year, _month, 1);
    final daysInMonth = DateTime(_year, _month + 1, 0).day;
    final leading = firstDay.weekday - 1;
    final now = DateTime.now();
    final todayKey =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final markByDate = <String, String>{};
    for (final mark in widget.marks) {
      final date = (mark['date'] ?? '').toString();
      if (date.isEmpty) continue;
      markByDate[date] = (mark['tone'] ?? 'accent').toString();
    }
    final cells = <Widget>[];
    for (var i = 0; i < leading; i++) {
      cells.add(const SizedBox.shrink());
    }
    for (var day = 1; day <= daysInMonth; day++) {
      final dateKey =
          '${_year.toString().padLeft(4, '0')}-'
          '${_month.toString().padLeft(2, '0')}-'
          '${day.toString().padLeft(2, '0')}';
      final tone = markByDate[dateKey];
      final selected = _selected == dateKey;
      final isToday = dateKey == todayKey;
      cells.add(
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => _selected = dateKey),
          child: Container(
            margin: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: selected
                  ? scheme.primaryContainer
                  : isToday
                  ? scheme.primary.withValues(alpha: 0.12)
                  : null,
              border: isToday ? Border.all(color: scheme.primary) : null,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$day',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: tone == null
                        ? FontWeight.w400
                        : FontWeight.w700,
                    color: tone == null
                        ? (isToday ? scheme.primary : scheme.onSurface)
                        : _markColor(scheme, tone),
                  ),
                ),
                const SizedBox(height: 3),
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: tone == null
                        ? Colors.transparent
                        : _markColor(scheme, tone),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: '上一月',
              onPressed: () => _shift(-1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Text(
                '$_year 年 $_month 月',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              tooltip: '下一月',
              onPressed: () => _shift(1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        Row(
          children: [
            for (final weekday in const ['一', '二', '三', '四', '五', '六', '日'])
              Expanded(
                child: Text(
                  weekday,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent: 44,
          ),
          children: cells,
        ),
      ],
    );
  }
}

class _V2DialogHost extends StatefulWidget {
  const _V2DialogHost({
    required this.spec,
    required this.extraSeed,
    required this.resolveText,
    required this.buildNode,
    this.onAction,
    this.onSeededAction,
    this.onSeededActionChecked,
  });

  final V2DialogSpec spec;
  final Map<String, Object?> extraSeed;
  final String Function(ValueRef ref) resolveText;
  final Widget Function(ViewNode node, Map<String, Object?>? row) buildNode;
  final void Function(String action)? onAction;
  final Future<void> Function(String action, Map<String, Object?> seed)?
  onSeededAction;
  final Future<bool> Function(String action, Map<String, Object?> seed)?
  onSeededActionChecked;

  @override
  State<_V2DialogHost> createState() => _V2DialogHostState();
}

class _V2DialogHostState extends State<_V2DialogHost> {
  late final Map<String, TextEditingController> _controllers;
  bool _busy = false;
  String? _fieldError;

  @override
  void initState() {
    super.initState();
    _controllers = {
      for (final field in widget.spec.fields)
        field.name: TextEditingController(
          text: widget.resolveText(field.defaultValue),
        ),
    };
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _run() async {
    final spec = widget.spec;
    if (spec.action.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    final fieldError = _validateFields();
    if (fieldError != null) {
      setState(() => _fieldError = fieldError);
      return;
    }
    final seed = <String, Object?>{
      ...widget.extraSeed,
      for (final entry in _controllers.entries) entry.key: entry.value.text,
    };
    setState(() => _busy = true);
    try {
      var ok = true;
      final checked = widget.onSeededActionChecked;
      final seeded = widget.onSeededAction;
      if (checked != null) {
        ok = await checked(spec.action, seed);
      } else if (seeded != null) {
        await seeded(spec.action, seed);
      } else {
        widget.onAction?.call(spec.action);
      }
      if (ok && spec.closeOnConfirm && mounted) {
        if (spec.successMessage != null) {
          ScaffoldMessenger.maybeOf(
            context,
          )?.showSnackBar(SnackBar(content: Text(spec.successMessage!)));
        }
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _busy = false);
        });
      }
    }
  }

  String? _validateFields() {
    for (final field in widget.spec.fields) {
      final value = _controllers[field.name]?.text.trim() ?? '';
      if (field.keyboard == 'date') {
        final date = _parseIsoDate(value);
        if (date == null) return '请选择有效日期';
        final min = _resolveDate(field.min);
        final max = _resolveDate(field.max);
        if ((min != null && date.isBefore(min)) ||
            (max != null && date.isAfter(max))) {
          return '日期超出允许范围';
        }
      } else if (field.keyboard == 'time' &&
          !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(value)) {
        return '请选择有效时间';
      }
    }
    return null;
  }

  DateTime? _resolveDate(ValueRef? ref) =>
      ref == null ? null : _parseIsoDate(widget.resolveText(ref));

  DateTime? _parseIsoDate(String raw) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(raw);
    if (match == null) return null;
    final year = int.parse(match[1]!);
    final month = int.parse(match[2]!);
    final day = int.parse(match[3]!);
    final value = DateTime(year, month, day);
    if (value.year != year || value.month != month || value.day != day) {
      return null;
    }
    return value;
  }

  String _formatDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  TimeOfDay? _parseTime(String raw) {
    final match = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(raw);
    if (match == null) return null;
    return TimeOfDay(hour: int.parse(match[1]!), minute: int.parse(match[2]!));
  }

  String _formatTime(TimeOfDay value) =>
      '${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}';

  Future<void> _pickDate(V2DialogFieldSpec field) async {
    final controller = _controllers[field.name]!;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var firstDate = _resolveDate(field.min) ?? DateTime(2000);
    var lastDate = _resolveDate(field.max) ?? DateTime(2100, 12, 31);
    if (lastDate.isBefore(firstDate)) {
      setState(() => _fieldError = '日期范围无效');
      return;
    }
    var initialDate = _parseIsoDate(controller.text.trim()) ?? today;
    if (initialDate.isBefore(firstDate)) initialDate = firstDate;
    if (initialDate.isAfter(lastDate)) initialDate = lastDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: field.help == null
          ? field.label
          : widget.resolveText(field.help!),
    );
    if (picked == null || !mounted) return;
    setState(() {
      controller.text = _formatDate(picked);
      _fieldError = null;
    });
  }

  Future<void> _pickTime(V2DialogFieldSpec field) async {
    final controller = _controllers[field.name]!;
    final picked = await showTimePicker(
      context: context,
      initialTime: _parseTime(controller.text.trim()) ?? TimeOfDay.now(),
      helpText: field.help == null
          ? field.label
          : widget.resolveText(field.help!),
      builder: (pickerContext, child) {
        final media = MediaQuery.of(pickerContext);
        return MediaQuery(
          data: media.copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    if (picked == null || !mounted) return;
    setState(() {
      controller.text = _formatTime(picked);
      _fieldError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    final fieldRow = <String, Object?>{
      for (final entry in _controllers.entries) entry.key: entry.value.text,
    };
    return AlertDialog(
      backgroundColor: _v2DialogBackground(context),
      title: spec.title == null ? null : Text(widget.resolveText(spec.title!)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final field in spec.fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Builder(
                  builder: (fieldContext) {
                    final pickerField =
                        field.keyboard == 'date' || field.keyboard == 'time';
                    return TextField(
                      controller: _controllers[field.name],
                      readOnly: pickerField,
                      onTap: switch (field.keyboard) {
                        'date' => () => _pickDate(field),
                        'time' => () => _pickTime(field),
                        _ => null,
                      },
                      onChanged: (_) {
                        if (_fieldError != null) {
                          setState(() => _fieldError = null);
                        }
                      },
                      keyboardType: switch (field.keyboard) {
                        'number' => TextInputType.number,
                        'decimal' => const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        'date' || 'time' => TextInputType.datetime,
                        _ => TextInputType.text,
                      },
                      decoration: InputDecoration(
                        labelText: field.label,
                        suffixIcon: switch (field.keyboard) {
                          'date' => IconButton(
                            tooltip: '选择日期',
                            onPressed: () => _pickDate(field),
                            icon: const Icon(Icons.calendar_today_outlined),
                          ),
                          'time' => IconButton(
                            tooltip: '选择时间',
                            onPressed: () => _pickTime(field),
                            icon: const Icon(Icons.schedule_rounded),
                          ),
                          _ => null,
                        },
                      ),
                    );
                  },
                ),
              ),
            if (_fieldError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _fieldError!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ),
            for (final child in spec.children)
              widget.buildNode(child, fieldRow),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(spec.cancelLabel),
        ),
        FilledButton(
          onPressed: _busy ? null : _run,
          child: Text(spec.confirmLabel),
        ),
      ],
    );
  }
}

IconData _v2IconData(String name) => switch (name) {
  'apps' => Icons.apps_outlined,
  'autoAwesome' => Icons.auto_awesome_outlined,
  'call' || 'callOutlined' => Icons.call_outlined,
  'chevronRight' => Icons.chevron_right_rounded,
  'close' => Icons.close_rounded,
  'description' => Icons.description_outlined,
  'descriptionOutlined' => Icons.description_outlined,
  'directionsBus' || 'directionsBusOutlined' => Icons.directions_bus_outlined,
  'dragHandle' => Icons.drag_handle_rounded,
  'event' => Icons.event_outlined,
  'eventNote' => Icons.event_note_outlined,
  'expandMore' => Icons.expand_more_rounded,
  'groups' => Icons.groups_2_outlined,
  'historyEdu' => Icons.history_edu_outlined,
  'info' => Icons.info_outline_rounded,
  'link' => Icons.link_rounded,
  'locationOn' || 'locationOnOutlined' => Icons.location_on_outlined,
  'localHospital' => Icons.local_hospital_outlined,
  'localPhone' => Icons.local_phone_outlined,
  'menuBook' => Icons.menu_book_outlined,
  'openInNew' => Icons.open_in_new_rounded,
  'phone' => Icons.phone_outlined,
  'place' => Icons.place_outlined,
  'pushPin' => Icons.push_pin,
  'pushPinOutlined' => Icons.push_pin_outlined,
  'schedule' => Icons.schedule_outlined,
  'school' => Icons.school_outlined,
  'science' => Icons.science_outlined,
  'search' => Icons.search_rounded,
  'tune' => Icons.tune_rounded,
  'visibility' => Icons.visibility_outlined,
  'visibilityOff' => Icons.visibility_off_outlined,
  'wifiOff' => Icons.wifi_off_rounded,
  _ => Icons.circle_outlined,
};

Color _v2DialogBackground(BuildContext context) {
  final theme = Theme.of(context);
  if (theme.brightness == Brightness.dark) {
    return theme.colorScheme.surfaceContainerHighest;
  }
  return Color.alphaBlend(
    theme.colorScheme.onSurface.withValues(alpha: 0.22),
    theme.colorScheme.surface,
  );
}

List<String> _v2StringList(Object? raw) {
  if (raw is List) {
    return [
      for (final item in raw)
        if (item != null && item.toString().trim().isNotEmpty)
          item.toString().trim(),
    ];
  }
  if (raw is String) {
    return [
      for (final item in raw.split(','))
        if (item.trim().isNotEmpty) item.trim(),
    ];
  }
  return const [];
}

List<String> _v2OrderedIds(List<String> defaultIds, Object? rawOrder) {
  final known = defaultIds.toSet();
  final ordered = <String>[];
  for (final id in _v2StringList(rawOrder)) {
    if (known.contains(id) && !ordered.contains(id)) ordered.add(id);
  }
  for (final id in defaultIds) {
    if (!ordered.contains(id)) ordered.add(id);
  }
  return ordered;
}

List<String> _v2VisibleSectionOrder(
  List<String> defaultIds,
  Object? rawOrder,
  Object? rawPinned,
) {
  final ordered = _v2OrderedIds(defaultIds, rawOrder);
  final pinned = _v2StringList(rawPinned).toSet();
  return [
    ...ordered.where(pinned.contains),
    ...ordered.where((id) => !pinned.contains(id)),
  ];
}

class _V2ManagedSectionHeader extends StatelessWidget {
  const _V2ManagedSectionHeader({required this.title, required this.icon});
  final String title;
  final String icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurfaceVariant.withValues(alpha: 0.72);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Row(
        children: [
          Icon(_v2IconData(icon), size: 14, color: muted),
          const SizedBox(width: 6),
          Text(
            title,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _V2InlineBadge extends StatelessWidget {
  const _V2InlineBadge({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 8.5,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _V2ManageDialog extends StatefulWidget {
  const _V2ManageDialog({
    required this.spec,
    required this.initialOrder,
    required this.initialPinned,
    required this.initialHidden,
    required this.labels,
  });

  final V2ManageSpec spec;
  final List<String> initialOrder;
  final Set<String> initialPinned;
  final Set<String> initialHidden;
  final Map<String, String> labels;

  @override
  State<_V2ManageDialog> createState() => _V2ManageDialogState();
}

class _V2ManageDialogState extends State<_V2ManageDialog> {
  late List<String> _order;
  late Set<String> _pinned;
  late Set<String> _hidden;

  @override
  void initState() {
    super.initState();
    _order = List.of(widget.initialOrder);
    _pinned = Set.of(widget.initialPinned);
    _hidden = Set.of(widget.initialHidden);
  }

  void _reset() {
    setState(() {
      _order = [for (final item in widget.spec.items) item.id];
      _pinned = <String>{};
      _hidden = <String>{};
    });
  }

  void _save() {
    Navigator.of(context).pop(<String, Object?>{
      widget.spec.orderField: List<String>.from(_order),
      widget.spec.pinnedField: [
        for (final id in _order)
          if (_pinned.contains(id)) id,
      ],
      widget.spec.hiddenField: [
        for (final id in _order)
          if (_hidden.contains(id)) id,
      ],
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurfaceVariant.withValues(alpha: 0.72);
    return AlertDialog(
      backgroundColor: _v2DialogBackground(context),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      title: Text(widget.spec.title),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      actionsPadding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
      content: SizedBox(
        width: 420,
        height: 310,
        child: ReorderableListView.builder(
          header: Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
            child: Text(
              widget.spec.hint,
              style: TextStyle(fontSize: 12.5, color: muted),
            ),
          ),
          buildDefaultDragHandles: false,
          padding: EdgeInsets.zero,
          itemCount: _order.length,
          onReorderItem: (oldIndex, newIndex) {
            setState(() {
              final item = _order.removeAt(oldIndex);
              _order.insert(newIndex, item);
            });
          },
          itemBuilder: (context, index) {
            final id = _order[index];
            final label = widget.labels[id] ?? id;
            final isPinned = _pinned.contains(id);
            final isHidden = _hidden.contains(id);
            return Column(
              key: ValueKey('manage-$id'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Semantics(
                      button: true,
                      label: '拖动排序 $label',
                      child: ReorderableDragStartListener(
                        index: index,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 12,
                          ),
                          child: Icon(
                            Icons.drag_handle_rounded,
                            size: 20,
                            color: muted,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        label,
                        softWrap: true,
                        style: const TextStyle(fontSize: 14, height: 1.35),
                      ),
                    ),
                    IconButton(
                      iconSize: 20,
                      tooltip: isPinned ? '取消固定' : '固定',
                      onPressed: () => setState(() {
                        if (!_pinned.add(id)) _pinned.remove(id);
                      }),
                      icon: Icon(
                        isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                        color: isPinned ? scheme.primary : muted,
                      ),
                    ),
                    IconButton(
                      iconSize: 20,
                      tooltip: isHidden ? '显示入口' : '隐藏入口',
                      onPressed: () => setState(() {
                        if (!_hidden.add(id)) _hidden.remove(id);
                      }),
                      icon: Icon(
                        isHidden
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: isHidden ? muted : scheme.primary,
                      ),
                    ),
                  ],
                ),
                if (index < _order.length - 1)
                  Divider(height: 1, thickness: 0.5, color: scheme.outline),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(onPressed: _reset, child: const Text('恢复默认')),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }
}

class _V2CollectionGroupHeader extends StatelessWidget {
  const _V2CollectionGroupHeader({
    required this.label,
    required this.countText,
  });

  final String label;
  final String countText;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 12,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Text(
            countText,
            style: TextStyle(
              fontSize: 10.5,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.72),
            ),
          ),
        ],
      ),
    );
  }
}
