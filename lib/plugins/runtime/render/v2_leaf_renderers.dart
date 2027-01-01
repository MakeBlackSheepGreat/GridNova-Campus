part of '../declarative_views.dart';

/// v2 叶子与容器节点渲染器：图标、徽标、留白、分隔线、内距容器。
///
/// 这些节点原先写在 _DeclarativePageState._build 的 if 链里（一个 4150 行的
/// State），每加一种节点都要改中央类；迁到渲染表后新增节点只需登记一个渲染器。
///
/// 图标：可选带方框底。
Widget renderV2Icon(V2RenderEnv env, V2IconSpec node) {
  final color = env.toneColor(node.tone, text: true);
  final icon = Icon(env.iconData(node.name), size: node.size, color: color);
  if (!node.boxed) return icon;
  return Container(
    width: 38,
    height: 38,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: 0.28)),
    ),
    alignment: Alignment.center,
    child: icon,
  );
}

/// 徽标：左对齐的小胶囊。
Widget renderV2Badge(
  V2RenderEnv env,
  V2BadgeSpec node,
  Map<String, Object?>? row,
) {
  final tone = env.resolveToneField(node.toneField, node.tone, row);
  final color = env.toneColor(tone, text: true);
  // status 尺寸对齐 v5.1.1 数据源页的状态胶囊：内边距 6/2、圆角 4、9.5px、无描边。
  final compact = node.size == 'status';
  return Align(
    alignment: Alignment.centerLeft,
    child: Container(
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2)
          : const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(compact ? 4 : 20),
        border: compact
            ? null
            : Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Text(
        node.label.resolve(row),
        style: TextStyle(
          fontSize: compact ? 9.5 : 11.5,
          // 1.0 + even 才能视觉居中；1.2 会把中文字往上/下推半个 leading。
          height: 1.0,
          leadingDistribution: TextLeadingDistribution.even,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    ),
  );
}

/// 留白。
Widget renderV2Spacer(V2RenderEnv env, V2SpacerSpec node) =>
    SizedBox(height: node.height);

/// 分隔线：横/竖两种朝向，保留 thickness / indent / endIndent。
Widget renderV2Divider(
  V2RenderEnv env,
  V2DividerSpec node,
  Map<String, Object?>? row,
) {
  final color = env.dividerColor(node, row);
  if (node.orientation == 'vertical') {
    return SizedBox(
      width: node.thickness,
      height: node.height,
      child: ColoredBox(color: color),
    );
  }
  return Divider(
    height: node.height ?? node.thickness,
    thickness: node.thickness,
    indent: node.indent,
    endIndent: node.endIndent,
    color: color,
  );
}

/// 内距容器：四边内距 + 子节点纵向堆叠（无间隔）。
Widget renderV2Padding(
  V2RenderEnv env,
  V2PaddingSpec node,
  Map<String, Object?>? row,
) {
  return Padding(
    padding: EdgeInsets.fromLTRB(node.left, node.top, node.right, node.bottom),
    child: env.gapColumn([
      for (final child in node.children) env.buildChild(child, row),
    ], 0),
  );
}

/// 纵向列：子节点按 gap 堆叠，align 决定交叉轴对齐。
Widget renderV2Column(
  V2RenderEnv env,
  V2ColumnSpec node,
  Map<String, Object?>? row,
) {
  return env.gapColumn(
    [for (final child in node.children) env.buildChild(child, row)],
    node.gap,
    align: node.align,
  );
}

/// 横向行：flex 为 0 的槽位按自然宽度，图标与竖向分隔线不参与等分。
Widget renderV2Row(V2RenderEnv env, V2RowSpec node, Map<String, Object?>? row) {
  final children = <Widget>[
    for (var i = 0; i < node.children.length; i++)
      if (node.children[i] is V2IconSpec ||
          (node.children[i] is V2DividerSpec &&
              (node.children[i] as V2DividerSpec).orientation == 'vertical'))
        env.buildChild(node.children[i], row)
      else if (i < node.flex.length && node.flex[i] == 0)
        IntrinsicWidth(child: env.buildChild(node.children[i], row))
      else
        Expanded(
          flex: i < node.flex.length ? node.flex[i] : 1,
          child: env.buildChild(node.children[i], row),
        ),
  ];
  return env.fixedTextScaling(
    node.disableTextScaling,
    Row(
      mainAxisAlignment: switch (node.mainAxisAlignment) {
        'center' => MainAxisAlignment.center,
        'end' => MainAxisAlignment.end,
        _ => MainAxisAlignment.start,
      },
      crossAxisAlignment: switch (node.alignment) {
        'center' => CrossAxisAlignment.center,
        'end' => CrossAxisAlignment.end,
        _ => CrossAxisAlignment.start,
      },
      children: env.withGaps(children, node.gap),
    ),
  );
}
