import 'package:flutter/material.dart';

import 'declarative_views.dart';

/// P1 宿主声明式视图渲染器。只认识 [ViewNode] 的有限类型，不解析 HTML。
class DeclarativePage extends StatelessWidget {
  const DeclarativePage({
    super.key,
    required this.definition,
    required this.data,
  });

  final PageDefinition definition;
  final Map<String, Object?> data;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(definition.title)),
      body: SafeArea(child: _build(definition.root)),
    );
  }

  Widget _build(ViewNode node, [Map<String, Object?>? row]) {
    if (node is ListViewSpec) {
      final value = data[node.bind];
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
        itemBuilder: (context, index) {
          final item = rows[index];
          return _build(
            node.item,
            item is Map ? item.cast<String, Object?>() : null,
          );
        },
      );
    }
    if (node is CardSpec) {
      return Card(
        child: ListTile(
          title: Text(node.title.resolve(row)),
          subtitle: node.subtitle == null
              ? null
              : Text(node.subtitle!.resolve(row)),
          trailing: node.trailing == null
              ? null
              : Text(node.trailing!.resolve(row)),
        ),
      );
    }
    if (node is TextSpec) {
      return Text(node.value.resolve(row));
    }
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
    throw StateError('Unsupported view node');
  }
}
