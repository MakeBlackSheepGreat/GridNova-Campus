part of '../declarative_views.dart';

/// v2 复合节点渲染器：开关、弹层触发、分段选择、折叠、受管分区、日历、点击热区。
///
/// 与内容/样式渲染器同一套规则：只通过 [V2RenderEnv] 取数据与回调。需要弹层
/// 宿主（对话框、表单、底部面板、管理）的节点把打开动作转发给 env 回调，宿主
/// 实现与生命周期仍留在页面 State。

/// 受管分区的组标题：小图标 + 大写字距的弱化标题。
class V2ManagedSectionHeader extends StatelessWidget {
  const V2ManagedSectionHeader({
    super.key,
    required this.title,
    required this.icon,
  });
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
          Icon(v2IconData(icon), size: 14, color: muted),
          const SizedBox(width: kIconTextGapTight),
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

/// 开关：可只留图标，也可带长按提示的方块；种子模式优先于普通动作。
Widget renderV2Toggle(
  V2RenderEnv env,
  V2ToggleSpec node,
  Map<String, Object?>? row,
) {
  final on = node.valueVar.isEmpty
      ? (env.ui.toggles[node.id] ?? false)
      : v2BoolValue(env.rootData[node.valueVar], fallback: false);
  final label = env.resolveRef(
    on ? (node.altLabel ?? node.label) : node.label,
    row,
  );
  void toggle() {
    final next = !on;
    env.setState(() {
      env.ui.toggles[node.id] = next;
      if (node.valueVar.isNotEmpty) {
        env.ui.localVarOverrides[node.valueVar] = next;
      }
    });
    if (node.valueVar.isNotEmpty) {
      env.runSeededControlAction(node.action, {node.valueVar: next});
    }
  }

  if (node.iconOnly) {
    if (node.icon != null) {
      final scheme = Theme.of(env.context).colorScheme;
      return Align(
        alignment: Alignment.centerLeft,
        child: IconButton(
          onPressed: toggle,
          tooltip: label,
          visualDensity: VisualDensity.compact,
          iconSize: 20,
          color: on ? scheme.error : scheme.onSurfaceVariant,
          icon: Icon(
            env.iconData(on ? (node.activeIcon ?? node.icon!) : node.icon!),
          ),
        ),
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: IconButton(
        onPressed: toggle,
        tooltip: label,
        visualDensity: VisualDensity.compact,
        iconSize: 20,
        icon: Icon(
          on ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        ),
      ),
    );
  }
  if (node.icon != null) {
    final scheme = Theme.of(env.context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Tooltip(
        message: label,
        child: InkWell(
          onTap: toggle,
          borderRadius: BorderRadius.circular(kCardRadius),
          child: Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on
                  ? scheme.error.withValues(alpha: 0.12)
                  : scheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(kCardRadius),
              border: Border.all(color: on ? scheme.error : scheme.outline),
            ),
            child: Icon(
              env.iconData(on ? (node.activeIcon ?? node.icon!) : node.icon!),
              size: 17,
              color: on ? scheme.error : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
  return Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: toggle,
      icon: Icon(
        on ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        size: 18,
      ),
      label: Text(
        label,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.fade,
      ),
    ),
  );
}

/// 对话框触发器：声明 triggerIcon 时用带前置图标的描边按钮。
Widget renderV2Dialog(
  V2RenderEnv env,
  V2DialogSpec node,
  Map<String, Object?>? row,
) {
  final useAlt =
      node.altLabel != null &&
      node.altWhen != null &&
      (row?.containsKey(node.altWhen!) == true
              ? row![node.altWhen!]
              : env.data[node.altWhen!]) ==
          true;
  final label = env.resolveRef(useAlt ? node.altLabel! : node.label, row);
  final triggerIcon = node.triggerIcon;
  return Align(
    alignment: Alignment.centerLeft,
    // 声明 triggerIcon 时用 OutlinedButton.icon（基准的触发器形态：前置图标
    // + 文案）；未声明时仍是纯文字按钮，布局与既有页面完全一致。
    child: triggerIcon == null
        ? OutlinedButton(
            onPressed: () => env.openDialog(node, row),
            child: Text(label),
          )
        : OutlinedButton.icon(
            onPressed: () => env.openDialog(node, row),
            icon: Icon(env.iconData(triggerIcon), size: 17),
            label: Text(label),
          ),
  );
}

/// 表单弹层触发器：surface/neutral 走描边样式，其余走实心主色。
Widget renderV2FormSheet(
  V2RenderEnv env,
  V2FormSheetSpec node,
  Map<String, Object?>? row,
) {
  final scheme = Theme.of(env.context).colorScheme;
  final label = env.resolveRef(node.label, row);
  var iconName = node.icon;
  if (node.iconField != null) {
    final raw = row != null && row[node.iconField!] != null
        ? row[node.iconField!]
        : env.data[node.iconField!];
    final value = raw?.toString().trim() ?? '';
    if (value.isNotEmpty) iconName = value;
  }
  void onTap() => env.openFormSheet(node, row);
  final outlined = node.tone == 'surface' || node.tone == 'neutral';
  if (outlined) {
    final style = OutlinedButton.styleFrom(minimumSize: const Size(0, 44));
    if (iconName == null) {
      return OutlinedButton(onPressed: onTap, style: style, child: Text(label));
    }
    return OutlinedButton.icon(
      onPressed: onTap,
      style: style,
      icon: Icon(env.iconData(iconName), size: 17),
      label: Text(label),
    );
  }
  final color = env.toneColor(node.tone, text: true);
  final foreground = node.tone == 'accent' || node.tone == 'primary'
      ? scheme.onPrimary
      : Colors.white;
  final style = FilledButton.styleFrom(
    backgroundColor: color,
    foregroundColor: foreground,
    minimumSize: const Size(0, 44),
  );
  if (iconName == null) {
    return FilledButton(onPressed: onTap, style: style, child: Text(label));
  }
  return FilledButton.icon(
    onPressed: onTap,
    style: style,
    icon: Icon(env.iconData(iconName), size: 17),
    label: Text(label),
  );
}

/// 底部面板触发器：row 形态是整行可点条目，其余是描边按钮。
Widget renderV2Sheet(
  V2RenderEnv env,
  V2SheetSpec node,
  Map<String, Object?>? row,
) {
  if (node.variant == 'row') {
    final scheme = Theme.of(env.context).colorScheme;
    final muted = scheme.onSurfaceVariant.withValues(alpha: 0.72);
    final subtitle = node.subtitle == null
        ? ''
        : env.resolveRef(node.subtitle!, row);
    return InkWell(
      onTap: () => env.openSheet(node),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
        child: Row(
          children: [
            Icon(
              env.iconData(node.icon),
              size: 19,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: kIconTextGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    env.resolveRef(node.label, row),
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
            Icon(env.iconData(node.trailingIcon), size: 18, color: muted),
          ],
        ),
      ),
    );
  }
  return Align(
    alignment: Alignment.centerLeft,
    child: OutlinedButton(
      onPressed: () => env.openSheet(node),
      child: Text(env.resolveRef(node.label, row)),
    ),
  );
}

/// 管理入口：右对齐的「调节」文字按钮。
Widget renderV2Manage(
  V2RenderEnv env,
  V2ManageSpec node,
  Map<String, Object?>? row,
) {
  return Align(
    alignment: Alignment.centerRight,
    child: TextButton.icon(
      onPressed: () => env.openManage(node),
      icon: const Icon(Icons.tune_rounded, size: 17),
      label: Text(node.label),
    ),
  );
}

/// 点击热区：整块可点，种子模式带上行内变量。
Widget renderV2Tap(V2RenderEnv env, V2TapSpec node, Map<String, Object?>? row) {
  final seeded = env.seededAction;
  final onTap = seeded != null
      ? () {
          final seedValues = <String, Object?>{
            for (final entry in node.seed.entries)
              entry.key: (row != null && row[entry.value] != null)
                  ? row[entry.value]
                  : env.data[entry.value],
          };
          seeded(node.action, seedValues);
        }
      : !env.hasActionHandler
      ? null
      : () => env.dispatchAction(node.action);
  return InkWell(
    // tap.radius 缺省 0（直角热区）；声明值走统一口径：下限 0、上限 G20。
    borderRadius: BorderRadius.circular(v2DeclaredRadius(node.radius)),
    onTap: onTap,
    child: env.gapColumn([
      for (final child in node.children) env.buildChild(child, row),
    ], 0),
  );
}

/// 分段选择：等分选项，选中项用主色填充；topInset 扣掉顶栏高度。
Widget renderV2Segmented(
  V2RenderEnv env,
  V2SegmentedSpec node,
  Map<String, Object?>? row,
) {
  final key = v2SegmentKey(node);
  final selected = (env.ui.segments[key] ?? node.selected).clamp(
    0,
    node.options.length - 1,
  );
  final scheme = Theme.of(env.context).colorScheme;
  final active = scheme.primary;
  final segmentedCard = Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.75),
      borderRadius: BorderRadius.circular(kCardRadius),
      border: Border.all(color: scheme.outline.withValues(alpha: 0.24)),
    ),
    child: Row(
      children: [
        for (var i = 0; i < node.options.length; i++)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                env.setState(() => env.ui.segments[key] = i);
                if (i != selected) env.segmentAction(node, i);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(vertical: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected == i ? active : Colors.transparent,
                  borderRadius: BorderRadius.circular(kCardRadius),
                ),
                child: Text(
                  node.options[i],
                  // height 1.0 + even：行盒与字号同高，且上下留白各半。否则中文
                  // 字体的 ascent/descent 比例会让字整体偏上，看着不在胶囊正中。
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.0,
                    leadingDistribution: TextLeadingDistribution.even,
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
  if (node.topInset <= 0) return segmentedCard;
  return Padding(
    padding: EdgeInsets.only(top: topBarInset(env.context) + node.topInset),
    child: segmentedCard,
  );
}

/// 日历：可用日期圆点/文字标记，选中态与今日各自高亮。
Widget renderV2Calendar(
  V2RenderEnv env,
  V2CalendarSpec node,
  Map<String, Object?>? row,
) {
  final rawMarks = node.marks.isEmpty ? null : env.data[node.marks];
  final marks = <Map<String, Object?>>[
    if (rawMarks is List)
      for (final item in rawMarks)
        if (item is Map)
          {for (final entry in item.entries) entry.key.toString(): entry.value},
  ];
  return _V2CalendarView(
    key: ValueKey('calendar-${node.id}'),
    month: env.resolveRef(node.month, row),
    marks: marks,
    markLabels: node.markLabels,
  );
}

/// 折叠节点：flat 形态是标题+展开箭头行，否则是带边框的折叠卡片。
Widget renderV2Collapsible(
  V2RenderEnv env,
  V2CollapsibleSpec node,
  Map<String, Object?>? row,
) {
  final expanded = env.ui.expanded[node] ?? node.initiallyExpanded;
  final scheme = Theme.of(env.context).colorScheme;
  final dark = Theme.of(env.context).brightness == Brightness.dark;
  final countNode = env.collectionForCount(
    node.collectionSortFor.isNotEmpty ? env.pageRoot : node,
    node.collectionSortFor.isNotEmpty ? node.collectionSortFor : node.countFrom,
  );
  final countView = countNode == null
      ? null
      : v2CollectionView(countNode, env.rootData, env.ui);
  final scope = countView == null
      ? row
      : <String, Object?>{
          ...?row,
          'count': countView.rows.length,
          'filteredCount': countView.rows.length,
          'groups': countView.groupKeys.length,
          'query': countView.query,
        };
  if (node.flat) {
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () =>
                      env.setState(() => env.ui.expanded[node] = !expanded),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            env.resolveRef(node.title, scope),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (node.subtitle != null) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              env.resolveRef(node.subtitle!, scope),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant.withValues(
                                  alpha: 0.85,
                                ),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: 4),
                        Icon(
                          expanded
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (countNode != null && countNode.sorts.isNotEmpty) ...[
                const SizedBox(width: 8),
                buildV2CollectionSortMenu(env, countNode),
              ],
            ],
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: env.gapColumn([
                for (final child in node.children) env.buildChild(child, row),
              ], 8),
            ),
        ],
      ),
    );
  }
  // 折叠卡片与标题热区共用同一圆角：声明值按原值生效，
  // 缺省回落 kCardRadius（与声明该字段之前的硬编码一致）。
  final collapsedRadius = v2DeclaredRadius(node.radius);
  return Container(
    decoration: BoxDecoration(
      color: scheme.surfaceContainerLowest.withValues(
        alpha: dark ? 0.82 : 0.92,
      ),
      borderRadius: BorderRadius.circular(collapsedRadius),
      border: Border.all(color: scheme.outline.withValues(alpha: 0.24)),
    ),
    child: Column(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(collapsedRadius),
          onTap: () => env.setState(() => env.ui.expanded[node] = !expanded),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 15, 14, 15),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        env.resolveRef(node.title, scope),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (node.subtitle != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            env.resolveRef(node.subtitle!, scope),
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
            child: env.gapColumn([
              for (final child in node.children) env.buildChild(child, row),
            ], 12),
          ),
      ],
    ),
  );
}

/// 受管分区：按页面变量排定顺序、隐藏，逐段渲染标题 + 内容。
Widget renderV2ManagedSections(
  V2RenderEnv env,
  V2ManagedSectionsSpec node,
  Map<String, Object?>? row,
) {
  final defaultIds = [for (final item in node.items) item.id];
  final ordered = v2VisibleSectionOrder(
    defaultIds,
    env.data[node.orderField],
    env.data[node.pinnedField],
  );
  final hidden = v2StringList(env.data[node.hiddenField]).toSet();
  final byId = {for (final item in node.items) item.id: item};
  final visible = <Widget>[];
  for (final id in ordered) {
    if (hidden.contains(id)) continue;
    final section = byId[id];
    if (section == null) continue;
    final children = <Widget>[
      for (final child in section.children) env.buildChild(child, row),
    ];
    visible.add(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V2ManagedSectionHeader(title: section.title, icon: section.icon),
          if (children.isNotEmpty) env.gapColumn(children, 12),
        ],
      ),
    );
  }
  return env.gapColumn(visible, 8);
}

/// 集合的本地搜索/筛选/排序结果，供集合自身与折叠标题计数共用。
typedef V2CollectionViewData = ({
  String key,
  String query,
  int filterIndex,
  int sortIndex,
  List<Map<String, Object?>> rows,
  List<String> groupKeys,
  Map<String, List<Map<String, Object?>>> groups,
});

V2CollectionViewData v2CollectionView(
  V2CollectionSpec node,
  Map<String, Object?> dataMap,
  V2InteractionState ui,
) {
  final key = node.id.isEmpty
      ? 'node:${identityHashCode(node)}'
      : 'id:${node.id}';
  final queryRaw = (ui.queries[key] ?? '').trim();
  final query = queryRaw.toLowerCase();
  final filterIndex = ui.collectionFilters[key] ?? -1;
  final sortIndex = ui.collectionSorts[key] ?? -1;
  final raw = dataMap[node.bind];
  var rows = raw is List
      ? raw.whereType<Map>().map((e) => e.cast<String, Object?>()).toList()
      : <Map<String, Object?>>[];
  if (node.localFilterSort && query.isNotEmpty) {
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
  if (node.localFilterSort &&
      filterIndex >= 0 &&
      filterIndex < node.filters.length) {
    final filter = node.filters[filterIndex];
    rows = rows
        .where(
          (row) =>
              row[filter.field] == filter.value ||
              row[filter.field]?.toString() == filter.value.toString(),
        )
        .toList();
  }
  if (node.localFilterSort && sortIndex >= 0 && sortIndex < node.sorts.length) {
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
  return (
    key: key,
    query: queryRaw,
    filterIndex: filterIndex,
    sortIndex: sortIndex,
    rows: rows,
    groupKeys: groupKeys,
    groups: groups,
  );
}

String v2CollectionEmptyText(
  V2CollectionSpec node,
  Map<String, Object?> dataMap,
) {
  for (final variant in node.emptyVariants) {
    if (variant.varName == null) continue;
    final value = dataMap[variant.varName];
    if (variant.nonEmpty) {
      if ((value ?? '').toString().trim().isNotEmpty) return variant.text;
    } else if (value == variant.equals ||
        (value?.toString() == variant.equals?.toString())) {
      return variant.text;
    }
  }
  return node.emptyText;
}

/// 集合排序菜单：默认项 + 声明项，勾选态跟随当前排序。
Widget buildV2CollectionSortMenu(V2RenderEnv env, V2CollectionSpec node) {
  final key = node.id.isEmpty
      ? 'node:${identityHashCode(node)}'
      : 'id:${node.id}';
  final rawSortIndex = env.ui.collectionSorts[key] ?? -1;
  final sortIndex = rawSortIndex >= 0 && rawSortIndex < node.sorts.length
      ? rawSortIndex
      : -1;
  final sortActive = sortIndex >= 0;
  final accentColor = env.toneColor('accent', text: true);
  final label = node.sortInactiveText != null
      ? (sortActive ? node.sorts[sortIndex].label : node.sortInactiveText!)
      : '${node.sortActivePrefix}${sortActive ? node.sorts[sortIndex].label : node.sortDefaultLabel}';
  final compactSort = node.sortAccentActive;
  final scheme = Theme.of(env.context).colorScheme;
  final menuChild = Container(
    padding: compactSort
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
        : const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    // chip 统一 40 高；装饰底板用 kDecorRadius，文字垂直居中。
    constraints: compactSort
        ? const BoxConstraints(minHeight: kChipHeight)
        : null,
    alignment: Alignment.center,
    decoration: compactSort
        ? BoxDecoration(
            color: sortActive
                ? accentColor.withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(kDecorRadius),
            border: Border.all(
              color: sortActive ? accentColor : scheme.outline,
            ),
          )
        : null,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          node.sortMenuIcon == 'swapVert'
              ? Icons.swap_vert_rounded
              : Icons.sort_rounded,
          size: compactSort ? 14 : 18,
          color: compactSort
              ? (sortActive ? accentColor : scheme.onSurfaceVariant)
              : scheme.onSurfaceVariant,
        ),
        SizedBox(width: compactSort ? 3 : 6),
        Text(
          label,
          style: TextStyle(
            fontSize: compactSort ? 11.5 : null,
            fontWeight: compactSort && sortActive
                ? FontWeight.w600
                : FontWeight.w400,
            color: compactSort
                ? (sortActive ? accentColor : scheme.onSurfaceVariant)
                : null,
          ),
        ),
      ],
    ),
  );
  return PopupMenuButton<int>(
    tooltip: node.sortTooltip,
    initialValue: sortIndex,
    onSelected: (value) {
      env.setState(() {
        env.ui.collectionSorts[key] = value;
        if (node.sortVar.isNotEmpty) {
          env.ui.localVarOverrides[node.sortVar] = value < 0
              ? node.sortDefaultValue
              : (node.sorts[value].value ?? node.sorts[value].field);
        }
      });
      if (node.sortVar.isNotEmpty) {
        env.runSeededControlAction(node.sortAction, {
          node.sortVar: value < 0
              ? node.sortDefaultValue
              : (node.sorts[value].value ?? node.sorts[value].field),
        });
      }
    },
    itemBuilder: (_) => [
      PopupMenuItem<int>(
        value: -1,
        height: node.sortItemHeight ?? kMinInteractiveDimension,
        // 默认顺序也要有勾选态，否则用户看不出当前是哪一档排序。
        child: node.sortShowCheck
            ? Row(
                children: [
                  Expanded(
                    child: Text(
                      node.sortDefaultLabel,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  if (sortIndex < 0)
                    Icon(Icons.check_rounded, size: 15, color: accentColor),
                ],
              )
            : Text(node.sortDefaultLabel),
      ),
      for (var i = 0; i < node.sorts.length; i++)
        PopupMenuItem<int>(
          value: i,
          height: node.sortItemHeight ?? kMinInteractiveDimension,
          child: node.sortShowCheck
              ? Row(
                  children: [
                    Expanded(
                      child: Text(
                        node.sorts[i].label,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    if (sortIndex == i)
                      Icon(Icons.check_rounded, size: 15, color: accentColor),
                  ],
                )
              : Text(node.sorts[i].label),
        ),
    ],
    child: menuChild,
  );
}

/// 集合分组标题：主色竖条 + 组名 + 计数。
class V2CollectionGroupHeader extends StatelessWidget {
  const V2CollectionGroupHeader({
    super.key,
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
              borderRadius: BorderRadius.circular(kCardRadius),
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

/// 集合：本地搜索 / 筛选 / 排序菜单 + 列表或分组列表。
Widget renderV2Collection(
  V2RenderEnv env,
  V2CollectionSpec node,
  Map<String, Object?>? row,
) {
  final view = v2CollectionView(node, env.data, env.ui);
  final key = view.key;
  final queryRaw = view.query;
  final filterIndex = view.filterIndex;
  final rows = view.rows;
  final groupKeys = view.groupKeys;
  final groups = view.groups;
  final statsRow = <String, Object?>{
    'count': view.rows.length,
    'filteredCount': view.rows.length,
    'groups': view.groupKeys.length,
    'query': view.query,
  };
  if (rows.isEmpty && node.hideWhenEmpty) {
    return const SizedBox.shrink();
  }
  final controller = env.ui.queryControllers.putIfAbsent(
    key,
    () => TextEditingController(),
  );
  final scheme = Theme.of(env.context).colorScheme;
  final searchField = SizedBox(
    height: node.searchHeight,
    child: TextField(
      controller: controller,
      style: const TextStyle(fontSize: 13),
      decoration: InputDecoration(
        isDense: true,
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
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
                ),
                onPressed: () {
                  controller.clear();
                  env.setState(() {
                    env.ui.queries[key] = '';
                    env.ui.localVarOverrides[node.searchVar] = '';
                  });
                  env.runSeededControlAction(
                    node.searchAction,
                    {node.searchVar: ''},
                    debounceMs: node.debounceMs,
                    debounceKey: key,
                  );
                },
              ),
        filled: true,
        fillColor: Color.alphaBlend(
          scheme.onSurface.withValues(alpha: 0.08),
          scheme.surface,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(
            v2DeclaredRadius(node.searchRadius),
          ),
          borderSide: BorderSide(color: scheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(
            v2DeclaredRadius(node.searchRadius),
          ),
          borderSide: BorderSide(color: scheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(
            v2DeclaredRadius(node.searchRadius),
          ),
          borderSide: BorderSide(color: scheme.primary),
        ),
      ),
      onChanged: (value) {
        env.setState(() {
          env.ui.queries[key] = value;
          env.ui.localVarOverrides[node.searchVar] = value;
        });
        env.runSeededControlAction(
          node.searchAction,
          {node.searchVar: value},
          debounceMs: node.debounceMs,
          debounceKey: key,
        );
      },
    ),
  );
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (node.searchHint != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: node.searchTrailing.isEmpty
              ? searchField
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: searchField),
                    for (final child in node.searchTrailing) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        fit: FlexFit.loose,
                        child: env.buildChild(child, statsRow),
                      ),
                    ],
                  ],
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
                  onSelected: (_) {
                    env.setState(() {
                      env.ui.collectionFilters[key] = -1;
                      if (node.filterVar.isNotEmpty) {
                        env.ui.localVarOverrides[node.filterVar] =
                            node.filterAllValue;
                      }
                    });
                    if (node.filterVar.isNotEmpty) {
                      env.runSeededControlAction(node.filterAction, {
                        node.filterVar: node.filterAllValue,
                      });
                    }
                  },
                ),
                for (var i = 0; i < node.filters.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(node.filters[i].label),
                      selected: filterIndex == i,
                      onSelected: (_) {
                        final next = filterIndex == i ? -1 : i;
                        env.setState(() {
                          env.ui.collectionFilters[key] = next;
                          if (node.filterVar.isNotEmpty) {
                            env.ui.localVarOverrides[node.filterVar] = next < 0
                                ? node.filterAllValue
                                : node.filters[i].value;
                          }
                        });
                        if (node.filterVar.isNotEmpty) {
                          env.runSeededControlAction(node.filterAction, {
                            node.filterVar: next < 0
                                ? node.filterAllValue
                                : node.filters[i].value,
                          });
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      if (node.sorts.isNotEmpty && !node.hideSortMenu)
        Align(
          alignment: Alignment.centerLeft,
          child: buildV2CollectionSortMenu(env, node),
        ),
      if (node.searchTrailing.isNotEmpty && node.searchHint == null)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final child in node.searchTrailing)
              env.buildChild(child, statsRow),
          ],
        ),
      if (node.header.isNotEmpty)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final child in node.header) env.buildChild(child, statsRow),
          ],
        ),
      if (node.sorts.isNotEmpty ||
          node.header.isNotEmpty ||
          node.searchTrailing.isNotEmpty ||
          node.searchHint != null)
        const SizedBox(height: 6),
      if (rows.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Center(
            child: Text(
              v2CollectionEmptyText(node, env.data)
                  .replaceAll('{{query}}', queryRaw)
                  .replaceAll('{{count}}', rows.length.toString()),
            ),
          ),
        )
      else if (node.groupField != null)
        for (final groupKey in groupKeys) ...[
          V2CollectionGroupHeader(
            label: groupKey,
            countText: env.resolveRef(node.groupCountTemplate!, {
              'value': groupKey,
              'count': groups[groupKey]!.length,
            }),
          ),
          for (final row in groups[groupKey]!)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: env.buildChild(node.item, row),
            ),
          const SizedBox(height: 6),
        ]
      else
        Padding(
          padding: EdgeInsets.fromLTRB(
            node.listPaddingLeft,
            node.listPaddingTop,
            node.listPaddingRight,
            node.listPaddingBottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final row in rows)
                Padding(
                  padding: EdgeInsets.only(bottom: node.itemBottomPadding),
                  child: env.buildChild(node.item, row),
                ),
            ],
          ),
        ),
    ],
  );
}

/// 分组集合：维度分段 + 分组筛选筹码 + 逐组折叠列表。
Widget renderV2GroupedCollection(
  V2RenderEnv env,
  V2GroupedCollectionSpec node,
  Map<String, Object?>? row,
) {
  final theme = Theme.of(env.context);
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
  final dimIndex = node.showControls
      ? (env.ui.groupedDimensions[key] ?? node.defaultDimension).clamp(
          0,
          node.dimensions.length - 1,
        )
      : node.defaultDimension;
  final dimension = node.dimensions[dimIndex];
  final raw = env.pageData[node.bind];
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
  final filter = node.showControls ? env.ui.groupedFilters[key] : null;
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
      borderRadius: BorderRadius.circular(kCardRadius),
      border: Border.all(color: border),
    ),
    child: Row(
      children: [
        for (var i = 0; i < node.dimensions.length; i++)
          Expanded(
            child: Semantics(
              container: true,
              button: true,
              inMutuallyExclusiveGroup: true,
              selected: i == dimIndex,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (i == dimIndex) return;
                  env.setState(() {
                    env.ui.groupedDimensions[key] = i;
                    env.ui.groupedFilters[key] = null;
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == dimIndex ? scheme.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(kCardRadius),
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
          ),
      ],
    ),
  );

  Widget chip(String label, String? value) {
    final selected = filter == value;
    final color = selected ? scheme.primary : scheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(right: 7),
      child: Semantics(
        container: true,
        button: true,
        inMutuallyExclusiveGroup: true,
        selected: selected,
        child: GestureDetector(
          onTap: () => env.setState(() => env.ui.groupedFilters[key] = value),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            constraints: const BoxConstraints(minHeight: kChipHeight),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected
                  ? scheme.primary.withValues(alpha: 0.14)
                  : cardFill,
              borderRadius: BorderRadius.circular(kDecorRadius),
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
      ),
    );
  }

  final sections = <Widget>[];
  for (final group in groupKeys) {
    final groupRows = groups[group]!;
    final expandedKey = '$key|$dimIndex|$group';
    final expanded = env.ui.groupedExpanded.putIfAbsent(
      expandedKey,
      // expandAll：分组值来自数据（性质/学期），作者无法在 initialExpanded 里
      // 枚举，而 v5.1.1 是全部铺开显示的，默认折叠会看起来像「没有课程」。
      () => node.expandAll || node.initialExpanded.contains(group),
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
        .replaceAll(
          '{{sum}}',
          v2FormatGroupSum(
            sum,
            decimals: node.sumDecimals,
            trimZeros: node.sumTrimZeros,
          ),
        )
        .replaceAll('{{count}}', groupRows.length.toString());
    final summaryText = node.summaryTemplate
        ?.replaceAll('{{count}}', groupRows.length.toString())
        .replaceAll('{{group}}', group)
        .replaceAllMapped(
          RegExp(r'\{\{sumOf\.([A-Za-z_][A-Za-z0-9_]{0,63})\}\}'),
          (match) => v2FormatGroupSum(
            v2GroupFieldSum(groupRows, match.group(1)!),
            decimals: node.sumDecimals,
            trimZeros: node.sumTrimZeros,
          ),
        )
        .replaceAll(
          '{{sum}}',
          v2FormatGroupSum(
            sum,
            decimals: node.sumDecimals,
            trimZeros: node.sumTrimZeros,
          ),
        );
    final dotColor = env.toneColor(
      dimension.tones[group] ?? 'neutral',
      text: true,
    );
    sections.add(
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          children: [
            Semantics(
              container: true,
              button: true,
              expanded: expanded,
              child: InkWell(
                borderRadius: BorderRadius.circular(kCardRadius),
                onTap: () => env.setState(
                  () => env.ui.groupedExpanded[expandedKey] = !expanded,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: cardFill,
                    borderRadius: BorderRadius.circular(kCardRadius),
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
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              flex: summaryText == null ? 1 : 3,
                              child: Text(
                                group,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 7),
                            if (summaryText == null)
                              Text(
                                countText,
                                style: TextStyle(fontSize: 10.5, color: muted),
                              )
                            else
                              Flexible(
                                flex: 2,
                                child: Text(
                                  summaryText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (summaryText == null)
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
            ),
            if (expanded) ...[
              const SizedBox(height: 6),
              for (final row in groupRows)
                Padding(
                  padding: const EdgeInsets.only(left: 6, bottom: 5),
                  child: env.buildChild(node.item, row),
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
      if (node.showControls) ...[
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
      ],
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

class _V2CalendarView extends StatefulWidget {
  const _V2CalendarView({
    super.key,
    required this.month,
    required this.marks,
    this.markLabels = false,
  });

  final String month;
  final List<Map<String, Object?>> marks;
  final bool markLabels;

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
    final markByDate = <String, Map<String, Object?>>{};
    for (final mark in widget.marks) {
      final date = (mark['date'] ?? '').toString();
      if (date.isEmpty) continue;
      markByDate[date] = mark;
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
      final mark = markByDate[dateKey];
      final tone = mark == null ? null : (mark['tone'] ?? 'accent').toString();
      final markLabel = widget.markLabels
          ? (mark?['label'] ?? '').toString().trim()
          : '';
      final selected = _selected == dateKey;
      final isToday = dateKey == todayKey;
      final markColor = tone == null
          ? scheme.primary
          : _markColor(scheme, tone);
      cells.add(
        InkWell(
          borderRadius: BorderRadius.circular(kCardRadius),
          onTap: () => setState(() => _selected = dateKey),
          child: Container(
            margin: widget.markLabels
                ? EdgeInsets.zero
                : const EdgeInsets.all(2),
            decoration: widget.markLabels
                ? null
                : BoxDecoration(
                    color: selected
                        ? scheme.primaryContainer
                        : isToday
                        ? scheme.primary.withValues(alpha: 0.12)
                        : null,
                    border: isToday ? Border.all(color: scheme.primary) : null,
                    borderRadius: BorderRadius.circular(kCardRadius),
                  ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.markLabels)
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isToday
                          ? scheme.primary
                          : markLabel.isNotEmpty
                          ? markColor.withValues(alpha: 0.13)
                          : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '$day',
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1,
                        fontWeight: isToday || markLabel.isNotEmpty
                            ? FontWeight.w700
                            : FontWeight.w400,
                        color: isToday
                            ? Colors.white
                            : markLabel.isNotEmpty
                            ? markColor
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  Text(
                    '$day',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: tone == null
                          ? FontWeight.w400
                          : FontWeight.w700,
                      color: tone == null
                          ? (isToday ? scheme.primary : scheme.onSurface)
                          : markColor,
                    ),
                  ),
                if (widget.markLabels)
                  SizedBox(
                    height: 10,
                    child: markLabel.isNotEmpty
                        ? Center(
                            child: Text(
                              markLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 8,
                                height: 1.2,
                                fontWeight: FontWeight.w600,
                                color: markColor,
                              ),
                            ),
                          )
                        : tone != null
                        ? Center(
                            child: Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: markColor,
                              ),
                            ),
                          )
                        : null,
                  )
                else ...[
                  const SizedBox(height: 3),
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tone == null ? Colors.transparent : markColor,
                    ),
                  ),
                ],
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
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent: widget.markLabels ? 40 : 44,
          ),
          children: cells,
        ),
      ],
    );
  }
}
