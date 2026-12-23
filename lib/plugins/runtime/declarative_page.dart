import 'package:flutter/material.dart';

import 'declarative_views.dart';

/// P1/P9 宿主声明式视图渲染器。v1 保持原有节点，v2 增加布局、总览指标、
/// 进度、徽标、分段栏、折叠区与动作按钮；不执行任何插件脚本。
class DeclarativePage extends StatefulWidget {
  const DeclarativePage({
    super.key,
    required this.definition,
    required this.data,
    this.onAction,
  });

  final PageDefinition definition;
  final Map<String, Object?> data;
  final void Function(String action)? onAction;

  @override
  State<DeclarativePage> createState() => _DeclarativePageState();
}

class _DeclarativePageState extends State<DeclarativePage> {
  final Map<String, int> _segments = {};
  final Map<V2CollapsibleSpec, bool> _expanded = {};
  final Map<String, String> _queries = {};
  final Map<String, int> _collectionFilters = {};
  final Map<String, int> _collectionSorts = {};

  @override
  Widget build(BuildContext context) {
    final warm = widget.definition.background == 'warm';
    final dark = Theme.of(context).brightness == Brightness.dark;
    final pageBackground = warm
        ? (dark ? const Color(0xFF1E1710) : const Color(0xFFFFF8EC))
        : null;
    return Scaffold(
      backgroundColor: pageBackground,
      appBar: AppBar(
        title: Text(widget.definition.title),
        backgroundColor: pageBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(child: _build(widget.definition.root, null)),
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
        for (final child in node.children) Expanded(child: _build(child, row)),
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
        padding: EdgeInsets.all(node.padding),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: border),
        ),
        child: _gapColumn([
          for (final child in node.children) _build(child, row),
        ], 12),
      );
    }
    if (node is V2TextSpec) {
      final scheme = Theme.of(context).colorScheme;
      final color = _toneColor(context, node.color, text: true);
      final size = switch (node.style) {
        'display' => 34.0,
        'headline' => 26.0,
        'title' => 20.0,
        'subtitle' => 16.0,
        'caption' => 12.5,
        'label' => 13.5,
        _ => 14.0,
      };
      final weight = switch (node.style) {
        'display' || 'headline' || 'title' => FontWeight.w700,
        'subtitle' => FontWeight.w600,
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
          height: 1.35,
          color: color == scheme.onSurface ? null : color,
        ),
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
      final selected = _segments['id:${node.segment}'] ?? 0;
      if (selected != node.equals) return const SizedBox.shrink();
      return _gapColumn([
        for (final child in node.children) _build(child, row),
      ], node.children.length > 1 ? 12 : 0);
    }
    if (node is V2CollectionSpec) {
      final key = node.id.isEmpty
          ? 'node:${identityHashCode(node)}'
          : 'id:${node.id}';
      final query = (_queries[key] ?? '').trim().toLowerCase();
      final filterIndex = _collectionFilters[key] ?? -1;
      final sortIndex = _collectionSorts[key] ?? -1;
      final raw = widget.data[node.bind];
      var rows = raw is List
          ? raw.whereType<Map>().map((e) => e.cast<String, Object?>()).toList()
          : <Map<String, Object?>>[];
      if (query.isNotEmpty) {
        rows = rows
            .where(
              (row) => (row[node.titleField] ?? '')
                  .toString()
                  .toLowerCase()
                  .contains(query),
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
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (node.searchHint != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                decoration: InputDecoration(
                  hintText: node.searchHint,
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (value) => setState(() => _queries[key] = value),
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
          const SizedBox(height: 6),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(child: Text(node.emptyText)),
            )
          else
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _build(node.item, row),
              ),
        ],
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
        height: 1,
        color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.35),
      );
    }
    if (node is V2SpacerSpec) return SizedBox(height: node.height);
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
    if (node is V2ButtonSpec) {
      final enabled =
          node.enabled && node.action.isNotEmpty && widget.onAction != null;
      final scheme = Theme.of(context).colorScheme;
      final color = _toneColor(context, node.tone, text: true);
      final child = Text(_resolve(node.label, row));
      final onTap = enabled ? () => widget.onAction!(node.action) : null;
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
