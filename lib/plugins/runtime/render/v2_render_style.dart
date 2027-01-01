part of '../declarative_views.dart';

/// v2 渲染层共用的纯函数：圆角钳制、比例、色调梯度、分组求和、分段键。
///
/// 这些函数原先散在 `_DeclarativePageState`（4150 行的 State）里，渲染器搬到
/// part 文件后无法再调私有方法，所以把纯计算部分收在这里：一处实现，State 里
/// 保留同名私有方法做一行委托，既有调用点与渲染结果都不变。

IconData v2IconData(String name) => kV2IconData[name] ?? Icons.circle_outlined;

/// 布尔兜底：接受 bool / num / 'true' / '1' 这类声明值。
bool v2BoolValue(Object? raw, {bool fallback = false}) {
  if (raw is bool) return raw;
  if (raw is num) return raw != 0;
  if (raw is String) {
    final value = raw.trim().toLowerCase();
    if (value == 'true' || value == '1') return true;
    if (value == 'false' || value == '0' || value.isEmpty) return false;
  }
  return fallback;
}

/// 插件声明的圆角值在渲染期的落地规则：**上限 G20、下限 0**。
///
/// 所有声明式圆角都走这里，不允许各自写死常量：
/// `panel.radius`、`collection.searchRadius`、`select.triggerRadius`/
/// `menuRadius`、`tag.radius`、`tap.radius`、`collapsible.radius`。
/// 声明值按原值生效，但用 `min(声明值, kCardRadius)` 钳住上限，不突破
/// 全站 G20；未声明（null）时回落 `kCardRadius`，旧插件不写该字段仍是 G20
/// （`tag`/`tap` 的缺省由各自的 spec 给 3/0，因此永远不是 null）。
/// 声明 0 是合法的直角请求，负值按解析期已拒绝，这里再兜一次底。
double v2DeclaredRadius(double? declared) {
  if (declared == null) return kCardRadius;
  if (declared <= 0) return 0;
  return declared > kCardRadius ? kCardRadius : declared;
}

/// 条形比例：max 非正、NaN、无穷或负数都归零，超过 1 截到 1。
double v2BarRatio(double value, double max) {
  if (max <= 0) return 0;
  final ratio = value / max;
  if (ratio.isNaN || ratio.isInfinite || ratio < 0) return 0;
  if (ratio > 1) return 1;
  return ratio;
}

/// 面板渐变的两端色；只有 hero / primary / accent 走主题容器色，其余中性。
List<Color> v2PanelGradient(ColorScheme scheme, bool dark, String tone) {
  if (tone == 'hero') {
    return dark
        ? [
            Color.alphaBlend(
              scheme.primaryContainer.withValues(alpha: 0.55),
              scheme.surface,
            ),
            scheme.surfaceContainer,
          ]
        : [
            scheme.primaryContainer,
            Color.alphaBlend(
              scheme.primaryContainer.withValues(alpha: 0.65),
              scheme.surface,
            ),
          ];
  }
  if (tone == 'accent' || tone == 'primary') {
    return [
      Color.alphaBlend(
        scheme.primaryContainer.withValues(alpha: dark ? 0.55 : 0.72),
        scheme.surface,
      ),
      scheme.surfaceContainer,
    ];
  }
  return [
    Color.alphaBlend(
      scheme.onSurface.withValues(alpha: dark ? 0.10 : 0.06),
      scheme.surfaceContainerHighest,
    ),
    scheme.surfaceContainerLowest,
  ];
}

/// 节点是否渲染成零尺寸占位：未命中的 `when`、被过滤掉的空分支以及内容全空的
/// panel 都用 `SizedBox.shrink` 表示「这里什么都没有」，布局时一律当空内容处理。
bool v2IsBlankViewWidget(Widget widget) =>
    widget is SizedBox &&
    widget.width == 0 &&
    widget.height == 0 &&
    widget.child == null;

/// 可选提示：未声明时原样返回子树，渲染树与声明前一致。
Widget v2WithTooltip(String? message, Widget child) =>
    message == null ? child : Tooltip(message: message, child: child);

/// 字符串列表归一：List 取非空项、String 按逗号切分，其余返回空表。
List<String> v2StringList(Object? raw) {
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

List<String> v2OrderedIds(List<String> defaultIds, Object? rawOrder) {
  final known = defaultIds.toSet();
  final ordered = <String>[];
  for (final id in v2StringList(rawOrder)) {
    if (known.contains(id) && !ordered.contains(id)) ordered.add(id);
  }
  for (final id in defaultIds) {
    if (!ordered.contains(id)) ordered.add(id);
  }
  return ordered;
}

/// 受管分区的显示顺序：先按声明顺序，再按 pinned 置顶。
List<String> v2VisibleSectionOrder(
  List<String> defaultIds,
  Object? rawOrder,
  Object? rawPinned,
) {
  final ordered = v2OrderedIds(defaultIds, rawOrder);
  final pinned = v2StringList(rawPinned).toSet();
  return [
    ...ordered.where(pinned.contains),
    ...ordered.where((id) => !pinned.contains(id)),
  ];
}

/// 分组求和：非数值按 0 计。
double v2GroupFieldSum(List<Map<String, Object?>> rows, String field) {
  var sum = 0.0;
  for (final row in rows) {
    final value = row[field];
    sum += value is num
        ? value.toDouble()
        : double.tryParse(value?.toString() ?? '') ?? 0;
  }
  return sum;
}

String v2FormatGroupSum(
  double value, {
  required int decimals,
  required bool trimZeros,
}) {
  final safe = value.isFinite ? value : 0.0;
  var text = safe.toStringAsFixed(decimals);
  if (trimZeros && text.contains('.')) {
    text = text.replaceFirst(RegExp(r'\.?0+$'), '');
  }
  if (text == '-0') return '0';
  return text;
}

/// 分段选择键：声明了 `id` 时跨重建稳定，否则按节点实例区分。
String v2SegmentKey(V2SegmentedSpec node) =>
    node.id.isEmpty ? 'node:${identityHashCode(node)}' : 'id:${node.id}';
