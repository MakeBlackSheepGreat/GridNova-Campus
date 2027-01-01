part of '../declarative_views.dart';

/// v2 内容型节点渲染器：文本、标签、条件、换行、进度、分段条、条形图、段落。
///
/// 这些分支原先写在 `_DeclarativePageState._build` 的 if 链里。渲染器只通过
/// [V2RenderEnv] 取数据与回调，样式数值与交互语义与迁移前逐行一致。

/// 文本：样式档位决定字号/字重/行高，声明值优先。
Widget renderV2Text(
  V2RenderEnv env,
  V2TextSpec node,
  Map<String, Object?>? row,
) {
  final scheme = Theme.of(env.context).colorScheme;
  var colorName = node.color;
  final colorField = node.colorField;
  if (colorField != null) {
    final rawValue = row != null && row[colorField] != null
        ? row[colorField]
        : env.data[colorField];
    final value = (rawValue ?? '').toString().trim();
    if (value.isNotEmpty) colorName = value;
  }
  final color = env.toneColor(colorName, text: true);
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
  return env.fixedTextScaling(
    node.disableTextScaling,
    Text(
      env.resolveRef(node.value, row),
      textAlign: switch (node.align) {
        'center' => TextAlign.center,
        'end' => TextAlign.end,
        _ => TextAlign.start,
      },
      style: TextStyle(
        fontSize: node.fontSize ?? size,
        fontWeight: weight,
        // 声明了 lineHeight 就用声明值（基准 36px 主绩点要 height:1），
        // 未声明仍走各样式原有的固定行高，旧插件渲染不变。
        height:
            node.lineHeight ??
            switch (node.style) {
              'cardTitle' => 1.35,
              'tiny' => 1.5,
              'small' => 1.65,
              'bannerTitle' => 1.35,
              'tileTitle' => 1.35,
              'micro' => 1.35,
              _ => 1.35,
            },
        letterSpacing: node.letterSpacing,
        fontFeatures: node.tabularFigures
            ? const [FontFeature.tabularFigures()]
            : null,
        color: color == scheme.onSurface ? null : color,
      ),
      maxLines: node.maxLines,
      overflow: node.maxLines == null ? null : TextOverflow.ellipsis,
    ),
  );
}

/// 标签：左对齐小胶囊，空文本不渲染。
Widget renderV2Tag(V2RenderEnv env, V2TagSpec node, Map<String, Object?>? row) {
  final label = env.resolveRef(node.label, row).trim();
  if (label.isEmpty) return const SizedBox.shrink();
  var tone = node.tone;
  final toneField = node.toneField;
  if (toneField != null) {
    final raw = row != null && row[toneField] != null
        ? row[toneField]
        : env.data[toneField];
    final value = (raw ?? '').toString().trim();
    if (value.isNotEmpty) tone = value;
  }
  final fillTone = env.toneColor(tone, text: false);
  final textTone = env.toneColor(tone, text: true);
  return Align(
    alignment: Alignment.centerLeft,
    widthFactor: 1,
    child: Container(
      padding: EdgeInsets.symmetric(
        horizontal: node.paddingHorizontal,
        vertical: node.paddingVertical,
      ),
      decoration: BoxDecoration(
        color: fillTone.withValues(alpha: node.backgroundAlpha),
        // 插件声明的 tag.radius 按原值生效（缺省 3），下限 0、上限 G20；
        // 曾一律画 kCardRadius，导致声明 4/5 的徽标全部被顶到 20。
        borderRadius: BorderRadius.circular(v2DeclaredRadius(node.radius)),
      ),
      child: Text(
        label,
        // 与徽标/分段一致：1.0 + even 才让中文字在胶囊里视觉居中。
        style: TextStyle(
          fontSize: node.fontSize,
          height: 1.0,
          leadingDistribution: TextLeadingDistribution.even,
          fontWeight: switch (node.fontWeight) {
            'w400' => FontWeight.w400,
            'w500' => FontWeight.w500,
            'w700' => FontWeight.w700,
            _ => FontWeight.w600,
          },
          color: textTone,
        ),
      ),
    ),
  );
}

/// 条件渲染：开关 / 变量 / 分段选择三者之一命中才渲染子节点，多子节点间隔 12。
Widget renderV2When(
  V2RenderEnv env,
  V2WhenSpec node,
  Map<String, Object?>? row,
) {
  final bool matches;
  if (node.toggleId != null) {
    final value = env.ui.toggles[node.toggleId!] ?? false;
    matches = value == node.toggleEquals;
  } else if (node.varName != null) {
    final value = row != null && row[node.varName!] != null
        ? row[node.varName!]
        : env.data[node.varName!];
    bool equalsExpected(Object? expected) =>
        value == expected ||
        (value != null &&
            expected != null &&
            value.toString() == expected.toString());
    final notExpected = node.varNotEquals;
    matches = notExpected != null
        ? !equalsExpected(notExpected)
        : equalsExpected(node.varEquals);
  } else {
    final selected = env.ui.segments['id:${node.segment}'] ?? 0;
    matches = selected == node.equals;
  }
  if (!matches) return const SizedBox.shrink();
  return env.gapColumn([
    for (final child in node.children) env.buildChild(child, row),
  ], node.children.length > 1 ? 12 : 0);
}

/// 换行容器：子节点按 spacing / runSpacing 自动换行。
Widget renderV2Wrap(
  V2RenderEnv env,
  V2WrapSpec node,
  Map<String, Object?>? row,
) {
  return Wrap(
    spacing: node.spacing,
    runSpacing: node.runSpacing,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [for (final child in node.children) env.buildChild(child, row)],
  );
}

/// 进度条：可选标题行 + 圆角进度条。
Widget renderV2Progress(
  V2RenderEnv env,
  V2ProgressSpec node,
  Map<String, Object?>? row,
) {
  final color = env.toneColor(node.tone, text: true);
  final scheme = Theme.of(env.context).colorScheme;
  final raw = node.valueRef == null
      ? node.value
      : double.tryParse(env.resolveRef(node.valueRef!, row)) ?? node.value;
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
                  env.resolveRef(node.label!, row),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            if (node.trailing != null)
              Text(
                env.resolveRef(node.trailing!, row),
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
        borderRadius: BorderRadius.circular(
          node.height == 8 ? 6 : node.height / 2,
        ),
        child: LinearProgressIndicator(
          value: progressValue,
          minHeight: node.height,
          backgroundColor: scheme.onSurface.withValues(alpha: 0.10),
          color: color,
        ),
      ),
    ],
  );
}

/// 多段进度条：按比例切 flex，空数据画空轨。
Widget renderV2SegmentBar(
  V2RenderEnv env,
  V2SegmentBarSpec node,
  Map<String, Object?>? row,
) {
  final scheme = Theme.of(env.context).colorScheme;
  final flexes = <int>[];
  var totalFlex = 0;
  for (final item in node.items) {
    final raw = double.tryParse(env.resolveRef(item.value, row).trim()) ?? 0.0;
    final safe = raw.isFinite ? raw.clamp(0.0, 1.0) : 0.0;
    // 原来是 *10 取整，段宽只有 10% 一档：学分进度那种 56.5/24.1/12.0/7.4
    // 的比例会被渲成 60/20/10/10，看着和旁边的图例数字对不上。改成 *1000 后
    // 分辨率是 0.1%，8 段最多 8000 flex，不会有溢出风险。
    final flex = (safe * 1000).round();
    flexes.add(flex);
    totalFlex += flex;
  }
  final radius = BorderRadius.circular(node.height / 2);
  // 段色：声明 alpha 时取 tone 的透明变体（基准四段进度条用 0.2 表示
  // 「未得」段，v5.1.1 `credit_page.dart:582-590`）；未声明时保持原色不变。
  Color segmentColor(int index) {
    final base = env.toneColor(node.items[index].tone, text: false);
    final alpha = node.items[index].alpha;
    return alpha == null ? base : base.withValues(alpha: alpha);
  }

  final Widget track;
  if (totalFlex <= 0) {
    track = Container(
      key: const ValueKey('segmentBar-empty'),
      height: node.height,
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.10),
        borderRadius: radius,
      ),
    );
  } else {
    track = ClipRRect(
      borderRadius: radius,
      child: Row(
        children: [
          for (var index = 0; index < node.items.length; index++)
            if (flexes[index] > 0)
              Expanded(
                flex: flexes[index],
                child: Container(
                  key: ValueKey('segmentBar-$index'),
                  height: node.height,
                  color: segmentColor(index),
                ),
              ),
        ],
      ),
    );
  }
  if (node.label == null && node.trailing == null) return track;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          if (node.label != null)
            Expanded(
              child: Text(
                env.resolveRef(node.label!, row),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ),
          if (node.trailing != null)
            Text(
              env.resolveRef(node.trailing!, row),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      track,
    ],
  );
}

/// 横向条形图：左侧 92 宽标签 + 比例条 + 右侧 28 宽数值；max 缺省取本组最大值。
Widget renderV2Bars(
  V2RenderEnv env,
  V2BarsSpec node,
  Map<String, Object?>? row,
) {
  final scheme = Theme.of(env.context).colorScheme;
  final values = <double>[
    for (final item in node.items)
      double.tryParse(env.resolveRef(item.value, row)) ?? 0.0,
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
                  env.resolveRef(node.items[index].label, row),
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
                        borderRadius: BorderRadius.circular(kCardRadius),
                      ),
                    ),
                    FractionallySizedBox(
                      widthFactor: v2BarRatio(
                        values[index],
                        node.items[index].max == null
                            ? autoMax
                            : double.tryParse(
                                    env.resolveRef(node.items[index].max!, row),
                                  ) ??
                                  autoMax,
                      ),
                      child: Container(
                        height: 8,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: BorderRadius.circular(kCardRadius),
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
                  env.resolveRef(node.items[index].value, row),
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

/// 段落列表：绑定数组，逐项渲染「小标题 + 正文」或纯正文。
Widget renderV2Paragraphs(
  V2RenderEnv env,
  V2ParagraphsSpec node,
  Map<String, Object?>? row,
) {
  final scheme = Theme.of(env.context).colorScheme;
  final raw = env.data[node.bind];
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
                        borderRadius: BorderRadius.circular(kCardRadius),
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
