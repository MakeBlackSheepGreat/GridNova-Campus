part of '../declarative_views.dart';

/// v2 样式型节点渲染器：面板、指标、筹码、链接、开关行、动作行、按钮、下拉。
///
/// 与内容型渲染器同一套规则：只通过 [V2RenderEnv] 取数据与回调，节点契约、
/// 样式数值与交互语义保持迁移前的逐行等价。

/// 行内小徽标：动作行/开关行的角标（8.5 号字紧贴标题）。
class V2InlineBadge extends StatelessWidget {
  const V2InlineBadge({super.key, required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(kBadgeRadius),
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

/// 面板：色调底 + 边框 + 可选渐变；子节点全空时整块不画。
Widget renderV2Panel(
  V2RenderEnv env,
  V2PanelSpec node,
  Map<String, Object?>? row,
) {
  final scheme = Theme.of(env.context).colorScheme;
  final dark = Theme.of(env.context).brightness == Brightness.dark;
  final tone = env.resolveToneField(node.toneField, node.tone, row);
  final (Color fill, Color border) = switch (tone) {
    // 旧版 warm 是固定暖米色，不跟随主题种子色；用户切到雾蓝后
    // 页面底色与卡片会留下琥珀色，和主题直接冲突。
    // 现在 warm 走主题容器色，弱于 hero 一档，保留「提示卡」层级。
    'warm' => (
      Color.alphaBlend(
        scheme.primaryContainer.withValues(alpha: dark ? 0.75 : 0.85),
        scheme.surface,
      ),
      Color.alphaBlend(
        scheme.primary.withValues(alpha: 0.28),
        scheme.primaryContainer,
      ),
    ),
    'hero' => (
      scheme.primaryContainer,
      Color.alphaBlend(
        scheme.primary.withValues(alpha: 0.35),
        scheme.primaryContainer,
      ),
    ),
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
    // 基准口径：`surface`（默认 tone）用不透明的 `surfaceContainer`，
    // 与基准版本一致；旧实现落成 surfaceContainerLowest + 0.92 alpha，
    // 半透明底叠在渐变背景上会发灰、和基准差一档。
    // `card` 仍走上面的 onSurface 8% 混合，不改，避免影响其它插件。
    _ => (scheme.surfaceContainer, scheme.outline.withValues(alpha: 0.22)),
  };
  final gradient = node.gradient
      ? LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: v2PanelGradient(scheme, dark, tone),
        )
      : null;
  final borderTone = env.resolveToneField(node.borderToneField, '', row);
  final borderColor =
      borderTone.isEmpty ||
          borderTone == 'card' ||
          borderTone == 'surface' ||
          borderTone == 'neutral'
      ? border
      : env
            .toneColor(borderTone, text: true)
            .withValues(
              // 声明了 borderAlpha 就深浅色一律按声明值走；未声明时沿用
              // 宿主按主题写死的两级（深色 0.45 / 浅色 0.26）。基准「成绩行卡」
              // 的 0.4 是深浅色同一个值，只能靠插件声明拿到。
              alpha: node.borderAlpha ?? (dark ? 0.45 : 0.26),
            );
  // 空内容不渲染空框：子节点全是「未命中分支」这类空占位时，整块面板连同
  // 边框和底色一起不画；否则 partial / success 这类没有正文的状态会留下
  // 一块只有底色、没有任何文字的空白卡。
  final content = <Widget>[];
  for (final child in node.children) {
    final built = env.buildChild(child, row);
    if (!v2IsBlankViewWidget(built)) content.add(built);
  }
  if (content.isEmpty) return const SizedBox.shrink();
  return Container(
    padding: EdgeInsets.fromLTRB(
      node.paddingLeft ?? node.padding,
      node.padding,
      // 右侧同理：基准有「左 14 / 右 12」这类不对称内距，未声明时回落 padding。
      node.paddingRight ?? node.padding,
      node.padding,
    ),
    decoration: BoxDecoration(
      color: gradient == null ? fill : null,
      gradient: gradient,
      borderRadius: BorderRadius.circular(v2DeclaredRadius(node.radius)),
      border: Border.all(color: borderColor),
    ),
    child: env.gapColumn(content, node.gap),
  );
}

/// 指标：小标签 + 大数值 + 可选尾注/说明。
Widget renderV2Metric(
  V2RenderEnv env,
  V2MetricSpec node,
  Map<String, Object?>? row,
) {
  final scheme = Theme.of(env.context).colorScheme;
  return env.fixedTextScaling(
    node.disableTextScaling,
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          env.resolveRef(node.label, row),
          style: TextStyle(
            fontSize: 12.5,
            color: env
                .toneColor('onSurface', text: true)
                .withValues(alpha: 0.72),
          ),
        ),
        const SizedBox(height: 2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Text(
                env.resolveRef(node.value, row),
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                  color: env.toneColor(node.tone, text: true),
                ),
              ),
            ),
            if (node.trailing != null)
              Text(
                env.resolveRef(node.trailing!, row),
                style: TextStyle(
                  fontSize: 12,
                  color: env.toneColor(node.tone, text: true),
                ),
              ),
          ],
        ),
        if (node.caption != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              env.resolveRef(node.caption!, row),
              style: TextStyle(
                fontSize: 12.5,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.78),
              ),
            ),
          ),
      ],
    ),
  );
}

/// 筹码行：固定 40 高的装饰底板，圆角恒为 kDecorRadius（协议里没有 radius）。
Widget renderV2Chips(
  V2RenderEnv env,
  V2ChipsSpec node,
  Map<String, Object?>? row,
) {
  final color = env.toneColor(node.tone, text: true);
  return Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final item in node.items)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          constraints: const BoxConstraints(minHeight: kChipHeight),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            // 刻意不接声明圆角：chips 节点在协议里没有 radius 字段
            // （解析期 `_keys` 只接受 type/items/tone，多写即 VIEW_INVALID），
            // 底板统一恒为 kDecorRadius(10)。它是 40 高的装饰件，套 G20
            // 会被压成药丸。要自定义圆角请用 `tag.radius`/`tap.radius`/
            // `panel.radius`（解析期 0..32，渲染期钳到 G20），
            // 不要在这里加隐式兜底。
            borderRadius: BorderRadius.circular(kDecorRadius),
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

/// 链接：card 形态是整块可点卡片，其余是文字按钮。
Widget renderV2Link(
  V2RenderEnv env,
  V2LinkSpec node,
  Map<String, Object?>? row,
) {
  if (node.variant == 'card') {
    final scheme = Theme.of(env.context).colorScheme;
    final accent = env.toneColor(node.tone, text: true);
    return InkWell(
      borderRadius: BorderRadius.circular(kCardRadius),
      onTap: () => env.openLink(
        env.resolveRef(node.url, row),
        reportFailure: node.reportFailure,
        builtIn: node.target == 'builtIn',
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(kCardRadius),
          border: Border.all(color: accent.withValues(alpha: 0.30)),
        ),
        child: Row(
          children: [
            Icon(env.iconData(node.icon), size: 18, color: accent),
            const SizedBox(width: kIconTextGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    env.resolveRef(node.label, row),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  ),
                  if (node.subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      env.resolveRef(node.subtitle!, row),
                      style: TextStyle(
                        fontSize: 10,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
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
      onPressed: () => env.openLink(
        env.resolveRef(node.url, row),
        reportFailure: node.reportFailure,
        builtIn: node.target == 'builtIn',
      ),
      icon: const Icon(Icons.open_in_new_rounded, size: 16),
      label: Text(env.resolveRef(node.label, row)),
    ),
  );
}

/// 开关行：图标 + 标题/副标题 + 开关；未接动作时开关置灰。
Widget renderV2SwitchRow(
  V2RenderEnv env,
  V2SwitchRowSpec node,
  Map<String, Object?>? row,
) {
  final scheme = Theme.of(env.context).colorScheme;
  final muted = scheme.onSurfaceVariant.withValues(alpha: 0.72);
  final label = env.resolveRef(node.label, row);
  final subtitle = node.subtitle == null
      ? ''
      : env.resolveRef(node.subtitle!, row);
  final badge = node.badge == null ? '' : env.resolveRef(node.badge!, row);
  final value = node.valueField == null
      ? node.value
      : env.resolveBoolField(node.valueField, row, fallback: node.value);
  final enabled =
      node.enabled &&
      env.resolveBoolField(node.enabledField, row, fallback: true);
  final iconTone = env.resolveToneField(node.iconToneField, node.iconTone, row);
  final badgeTone = env.resolveToneField(
    node.badgeToneField,
    node.badgeTone,
    row,
  );
  final iconColor = env.toneColor(iconTone, text: true);
  final badgeColor = env.toneColor(badgeTone, text: true);
  var iconName = node.icon;
  if (node.iconField != null) {
    final raw = row != null && row[node.iconField!] != null
        ? row[node.iconField!]
        : env.data[node.iconField!];
    final value = raw?.toString().trim() ?? '';
    if (value.isNotEmpty) iconName = value;
  }
  final canAct =
      node.action.isNotEmpty &&
      (env.hasActionHandler || env.seededAction != null);
  void onChanged(bool next) {
    final seed = <String, Object?>{
      for (final entry in node.seed.entries)
        entry.key: row != null && row[entry.value] != null
            ? row[entry.value]
            : env.data[entry.value],
      node.valueKey: next,
    };
    final seeded = env.seededAction;
    if (seeded != null) {
      unawaited(seeded(node.action, seed));
    } else {
      env.dispatchAction(node.action);
    }
  }

  return Row(
    children: [
      if (iconName != null) ...[
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(kCardRadius),
            border: Border.all(color: iconColor.withValues(alpha: 0.28)),
          ),
          alignment: Alignment.center,
          child: Icon(env.iconData(iconName), size: 18, color: iconColor),
        ),
        const SizedBox(width: kIconTextGap),
      ],
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 7,
              runSpacing: 3,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                  ),
                ),
                if (badge.isNotEmpty)
                  V2InlineBadge(label: badge, color: badgeColor),
              ],
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: muted),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(width: 8),
      Switch.adaptive(
        value: value,
        onChanged: enabled && canAct ? onChanged : null,
      ),
    ],
  );
}

/// 动作行：可选 URL（含 tel）与动作二选一，右侧带尾注/图标。
Widget renderV2ActionRow(
  V2RenderEnv env,
  V2ActionRowSpec node,
  Map<String, Object?>? row,
) {
  final scheme = Theme.of(env.context).colorScheme;
  final muted = scheme.onSurfaceVariant.withValues(alpha: 0.72);
  final label = env.resolveRef(node.label, row);
  final subtitle = node.subtitle == null
      ? ''
      : env.resolveRef(node.subtitle!, row);
  final badge = node.badge == null ? '' : env.resolveRef(node.badge!, row);
  final trailingText = node.trailingText == null
      ? ''
      : env.resolveRef(node.trailingText!, row);
  final iconColor = node.iconTone == 'neutral'
      ? scheme.onSurfaceVariant
      : env.toneColor(node.iconTone, text: true);
  final trailingColor = env.toneColor(node.trailingTone, text: true);
  void onTap() {
    final rawUrl = node.url == null
        ? ''
        : env.resolveRef(node.url!, row).trim();
    if (rawUrl.isNotEmpty) {
      env.openActionRowUrl(rawUrl, builtIn: node.target == 'builtIn');
      return;
    }
    if (node.action.isNotEmpty) env.dispatchAction(node.action);
  }

  return v2WithTooltip(
    node.tooltip,
    InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
        child: Row(
          children: [
            Icon(env.iconData(node.icon), size: 19, color: iconColor),
            const SizedBox(width: kIconTextGap),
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
                        V2InlineBadge(
                          label: badge,
                          color: env.toneColor(node.badgeTone, text: true),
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
                env.iconData(node.trailingIcon!),
                size: node.trailingIcon == 'openInNew' ? 15 : 18,
                color: muted.withValues(
                  alpha: node.trailingIcon == 'openInNew' ? 0.6 : 0.72,
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// 按钮：加载态换成 15 的小圈，surface/neutral 走描边样式。
Widget renderV2Button(
  V2RenderEnv env,
  V2ButtonSpec node,
  Map<String, Object?>? row,
) {
  final seeded = env.seededAction;
  final canSeed = node.seed.isNotEmpty && seeded != null;
  final loading =
      node.loading ||
      env.resolveBoolField(node.loadingField, row, fallback: false);
  final enabled =
      node.enabled &&
      env.resolveBoolField(node.enabledField, row, fallback: true) &&
      !env.resolveBoolField(node.disabledField, row, fallback: false) &&
      !loading &&
      node.action.isNotEmpty &&
      (env.hasActionHandler || seeded != null);
  final scheme = Theme.of(env.context).colorScheme;
  final color = env.toneColor(node.tone, text: true);
  final outlined = node.tone == 'surface' || node.tone == 'neutral';
  final foreground = node.tone == 'accent' || node.tone == 'primary'
      ? scheme.onPrimary
      : Colors.white;
  final label = env.resolveRef(node.label, row);
  final leading = loading
      ? SizedBox(
          width: 15,
          height: 15,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: outlined ? scheme.onSurfaceVariant : foreground,
          ),
        )
      : node.icon == null
      ? null
      : Icon(env.iconData(node.icon!), size: 17);
  final onTap = !enabled
      ? null
      : canSeed
      ? () {
          final seedValues = <String, Object?>{
            for (final entry in node.seed.entries)
              entry.key: (row != null && row[entry.value] != null)
                  ? row[entry.value]
                  : env.data[entry.value],
          };
          seeded(node.action, seedValues);
        }
      : () {
          if (env.hasActionHandler) {
            env.dispatchAction(node.action);
          } else {
            seeded?.call(node.action, const {});
          }
        };
  final minimumSize = node.height == null ? null : Size(0, node.height!);
  if (outlined) {
    final style = OutlinedButton.styleFrom(minimumSize: minimumSize);
    if (leading == null) {
      return v2WithTooltip(
        node.tooltip,
        OutlinedButton(onPressed: onTap, style: style, child: Text(label)),
      );
    }
    return v2WithTooltip(
      node.tooltip,
      OutlinedButton.icon(
        onPressed: onTap,
        style: style,
        icon: leading,
        label: Text(label),
      ),
    );
  }
  final style = FilledButton.styleFrom(
    backgroundColor: color,
    foregroundColor: foreground,
    minimumSize: minimumSize,
  );
  if (leading == null) {
    return v2WithTooltip(
      node.tooltip,
      FilledButton(onPressed: onTap, style: style, child: Text(label)),
    );
  }
  return v2WithTooltip(
    node.tooltip,
    FilledButton.icon(
      onPressed: onTap,
      style: style,
      icon: leading,
      label: Text(label),
    ),
  );
}

/// 下拉：紧凑胶囊与输入框两种形态，声明 menuOffset 时改走带 offset 的弹出菜单。
Widget renderV2Select(
  V2RenderEnv env,
  V2SelectSpec node,
  Map<String, Object?>? row,
) {
  final options = <({String value, String label})>[];
  final rawOptions = env.data[node.bind];
  if (node.options.isNotEmpty) {
    for (final option in node.options) {
      options.add((value: option, label: option));
    }
  } else if (rawOptions is List) {
    for (final raw in rawOptions) {
      if (raw is! Map) continue;
      final value = raw[node.valueField]?.toString() ?? '';
      final label = raw[node.labelField]?.toString() ?? '';
      if (label.isEmpty) continue;
      options.add((value: value, label: label));
    }
  }
  final rawSelected = (env.data[node.selected] ?? '').toString();
  final selected = options.any((option) => option.value == rawSelected)
      ? rawSelected
      : options.isEmpty
      ? ''
      : options.first.value;
  final seeded = env.seededAction;
  void onSelected(String? value) {
    if (value == null) return;
    env.setState(() => env.ui.localVarOverrides[node.seedField] = value);
    if (node.action.isNotEmpty && seeded != null) {
      void invoke() {
        if (!env.isMounted()) return;
        seeded(node.action, {node.seedField: value});
      }

      if (node.debounceMs > 0) {
        final timerKey = 'select:${node.seedField}';
        env.ui.controlDebounceTimers.remove(timerKey)?.cancel();
        env.ui.controlDebounceTimers[timerKey] = Timer(
          Duration(milliseconds: node.debounceMs),
          invoke,
        );
      } else {
        invoke();
      }
    } else if (node.action.isNotEmpty && env.hasActionHandler) {
      env.dispatchAction(node.action);
    }
  }

  // select 的形态参数（tooltip / 圆角 / 菜单偏移 / 勾选加粗）在紧凑与
  // 输入框两种形态下共用，这里统一算一次再各自套用。
  final scheme = Theme.of(env.context).colorScheme;
  final menuRadius = v2DeclaredRadius(node.menuRadius);
  final menuOffset = Offset(node.menuOffsetX ?? 0, node.menuOffsetY ?? 0);

  // 本 SDK fork 的 DropdownButton 没有 offset 参数（菜单只能贴着触发器），
  // 而基准要「菜单落在触发器下方 44」（Offset(0,44)）。所以只在声明了
  // menuOffsetX/Y 时改走带 offset/shape 的 PopupMenuButton；未声明仍走
  // 原 DropdownButton，既有插件与既有断言的渲染路径完全不变。
  final hasMenuOffset = node.menuOffsetX != null || node.menuOffsetY != null;
  final selectedLabel = options.isEmpty
      ? ''
      : options
            .firstWhere(
              (option) => option.value == selected,
              orElse: () => options.first,
            )
            .label;

  Widget menuItem(String value, String label) {
    if (!node.checkBold) {
      return Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    }
    final picked = value == selected;
    return Row(
      children: [
        Icon(
          Icons.check_rounded,
          size: 16,
          // 未选中项留同宽透明位，避免勾选出现时整列文案左右跳。
          color: picked ? scheme.primary : Colors.transparent,
        ),
        const SizedBox(width: kIconTextGapTight),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: picked ? FontWeight.w600 : FontWeight.w400,
              color: picked ? scheme.primary : null,
            ),
          ),
        ),
      ],
    );
  }

  if (node.compact) {
    final active =
        node.label != null &&
        node.label!.isNotEmpty &&
        rawSelected.isNotEmpty &&
        rawSelected != '全部' &&
        rawSelected != '全部修读记录';
    final trigger = Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: 34,
          maxHeight: 40,
          maxWidth: node.maxWidth ?? (node.icon != null ? 188 : 118),
        ),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: node.icon != null ? 11 : 9,
            vertical: 3,
          ),
          decoration: BoxDecoration(
            color: node.icon != null
                ? scheme.surfaceContainer
                : (active
                      ? scheme.primary.withValues(alpha: 0.12)
                      : scheme.surfaceContainerLowest),
            borderRadius: BorderRadius.circular(
              // 外层分段容器圆角 G20、内距 3 → 内块取同心角。
              // 声明 triggerRadius 时按上限 G20 钳制后生效（基准 11）。
              node.triggerRadius == null
                  ? concentricRadius(3)
                  : v2DeclaredRadius(node.triggerRadius),
            ),
            border: Border.all(
              color: active
                  ? scheme.primary.withValues(alpha: 0.45)
                  : scheme.outline,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (node.icon != null) ...[
                Icon(
                  env.iconData(node.icon!),
                  size: 15,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: hasMenuOffset
                    ? PopupMenuButton<String>(
                        offset: menuOffset,
                        padding: EdgeInsets.zero,
                        // tooltip 由外层统一包，避免与胶囊级提示叠成两层。
                        tooltip: '',
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(menuRadius),
                        ),
                        itemBuilder: (menuContext) => [
                          for (final option in options)
                            PopupMenuItem<String>(
                              key: ValueKey<String>(
                                'v2-select-menu-item-${option.value}',
                              ),
                              value: option.value,
                              child: menuItem(option.value, option.label),
                            ),
                        ],
                        onSelected: onSelected,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                selectedLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: node.icon != null ? 13 : 12,
                                  fontWeight: FontWeight.w600,
                                  color: node.icon != null
                                      ? scheme.onSurface
                                      : (active
                                            ? scheme.primary
                                            : scheme.onSurfaceVariant),
                                ),
                              ),
                            ),
                            Icon(
                              Icons.arrow_drop_down_rounded,
                              size: 18,
                              color: active
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      )
                    : DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: options.isEmpty ? null : selected,
                          isDense: true,
                          isExpanded: true,
                          // 菜单宽度默认等于按钮宽，学期胶囊在紧凑行里会把菜单项也挤成省略。
                          menuWidth: 272,
                          borderRadius: BorderRadius.circular(menuRadius),
                          icon: Icon(
                            Icons.arrow_drop_down_rounded,
                            size: 18,
                            color: active
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                          items: [
                            for (final option in options)
                              DropdownMenuItem<String>(
                                value: option.value,
                                child: menuItem(option.value, option.label),
                              ),
                          ],
                          selectedItemBuilder: (context) => [
                            for (final option in options)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  option.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: node.icon != null ? 13 : 12,
                                    fontWeight: FontWeight.w600,
                                    color: node.icon != null
                                        ? scheme.onSurface
                                        : (active
                                              ? scheme.primary
                                              : scheme.onSurfaceVariant),
                                  ),
                                ),
                              ),
                          ],
                          onChanged: onSelected,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
    // tooltip 包住整个触发胶囊：长按/hover 提示「切换学期」这类语义。
    return node.tooltip == null
        ? trigger
        : Tooltip(message: node.tooltip!, child: trigger);
  }
  final field = InputDecorator(
    decoration: InputDecoration(
      // 声明 tooltip 后 label 只作提示文案，不再渲染成输入框浮动标签。
      labelText: node.tooltip == null ? node.label : null,
      border: OutlineInputBorder(
        borderRadius: node.triggerRadius == null
            ? const BorderRadius.all(Radius.circular(4))
            : BorderRadius.circular(v2DeclaredRadius(node.triggerRadius)),
      ),
      isDense: true,
      contentPadding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
    ),
    child: hasMenuOffset
        ? PopupMenuButton<String>(
            offset: menuOffset,
            padding: EdgeInsets.zero,
            tooltip: '',
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(menuRadius),
            ),
            itemBuilder: (menuContext) => [
              for (final option in options)
                PopupMenuItem<String>(
                  key: ValueKey<String>('v2-select-menu-item-${option.value}'),
                  value: option.value,
                  child: menuItem(option.value, option.label),
                ),
            ],
            onSelected: onSelected,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    selectedLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(Icons.arrow_drop_down_rounded, size: 20),
              ],
            ),
          )
        : DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: options.isEmpty ? null : selected,
              isExpanded: true,
              borderRadius: BorderRadius.circular(menuRadius),
              items: [
                for (final option in options)
                  DropdownMenuItem(
                    value: option.value,
                    child: menuItem(option.value, option.label),
                  ),
              ],
              // 勾选加粗只作用于展开菜单；闭合态保持原样纯文案，不把勾带进按钮。
              selectedItemBuilder: node.checkBold
                  ? (context) => [
                      for (final option in options)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            option.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ]
                  : null,
              onChanged: options.isEmpty
                  ? null
                  : (value) {
                      if (value == null) return;
                      env.setState(
                        () => env.ui.localVarOverrides[node.seedField] = value,
                      );
                      if (node.action.isNotEmpty && seeded != null) {
                        void invoke() {
                          if (!env.isMounted()) return;
                          seeded(node.action, {node.seedField: value});
                        }

                        if (node.debounceMs > 0) {
                          final timerKey = 'select:${node.seedField}';
                          env.ui.controlDebounceTimers
                              .remove(timerKey)
                              ?.cancel();
                          env.ui.controlDebounceTimers[timerKey] = Timer(
                            Duration(milliseconds: node.debounceMs),
                            invoke,
                          );
                        } else {
                          invoke();
                        }
                      } else if (node.action.isNotEmpty &&
                          env.hasActionHandler) {
                        env.dispatchAction(node.action);
                      }
                    },
            ),
          ),
  );
  final triggerField = node.tooltip == null
      ? field
      : Tooltip(message: node.tooltip!, child: field);
  if (node.maxWidth == null) return triggerField;
  return Align(
    alignment: Alignment.centerLeft,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: node.maxWidth!),
      child: triggerField,
    ),
  );
}
