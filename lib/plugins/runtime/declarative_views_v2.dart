part of 'declarative_views.dart';

/// v2 富 UI 节点：布局、总览指标、进度、徽标、分段栏、折叠区与按钮。
class V2ColumnSpec extends ViewNode {
  const V2ColumnSpec({required this.children, this.gap = 12});
  final List<ViewNode> children;
  final double gap;
}

class V2RowSpec extends ViewNode {
  const V2RowSpec({
    required this.children,
    this.gap = 8,
    this.alignment = 'start',
  });
  final List<ViewNode> children;
  final double gap;
  final String alignment;
}

class V2PanelSpec extends ViewNode {
  const V2PanelSpec({
    required this.children,
    this.tone = 'surface',
    this.padding = 16,
  });
  final List<ViewNode> children;
  final String tone;
  final double padding;
}

class V2TextSpec extends ViewNode {
  const V2TextSpec(
    this.value, {
    this.style = 'body',
    this.color = 'onSurface',
    this.align = 'start',
  });
  final ValueRef value;
  final String style;
  final String color;
  final String align;
}

class V2MetricSpec extends ViewNode {
  const V2MetricSpec({
    required this.label,
    required this.value,
    this.caption,
    this.trailing,
    this.tone = 'accent',
  });
  final ValueRef label;
  final ValueRef value;
  final ValueRef? caption;
  final ValueRef? trailing;
  final String tone;
}

class V2ProgressSpec extends ViewNode {
  const V2ProgressSpec({
    this.value = 0,
    this.valueRef,
    this.label,
    this.trailing,
    this.tone = 'accent',
  });
  final double value;
  final ValueRef? valueRef;
  final ValueRef? label;
  final ValueRef? trailing;
  final String tone;
}

class V2BadgeSpec extends ViewNode {
  const V2BadgeSpec({required this.label, this.tone = 'accent'});
  final ValueRef label;
  final String tone;
}

class V2DividerSpec extends ViewNode {
  const V2DividerSpec();
}

class V2SpacerSpec extends ViewNode {
  const V2SpacerSpec(this.height);
  final double height;
}

class V2CollapsibleSpec extends ViewNode {
  const V2CollapsibleSpec({
    required this.title,
    this.subtitle,
    required this.children,
    this.initiallyExpanded = false,
  });
  final ValueRef title;
  final ValueRef? subtitle;
  final List<ViewNode> children;
  final bool initiallyExpanded;
}

class V2SegmentedSpec extends ViewNode {
  const V2SegmentedSpec({
    required this.options,
    this.selected = 0,
    this.id = '',
  });
  final List<String> options;
  final int selected;
  final String id;
}

class V2ButtonSpec extends ViewNode {
  const V2ButtonSpec({
    required this.label,
    this.action = '',
    this.tone = 'accent',
    this.enabled = true,
  });
  final ValueRef label;
  final String action;
  final String tone;
  final bool enabled;
}

const Set<String> _v2Tones = {
  'surface',
  'warm',
  'primary',
  'accent',
  'success',
  'warning',
  'danger',
  'neutral',
};
const Set<String> _v2TextStyles = {
  'display',
  'headline',
  'title',
  'subtitle',
  'body',
  'caption',
  'label',
};
const Set<String> _v2Alignments = {'start', 'center', 'end'};

double _number(Object? raw, String path, {double? min, double? max}) {
  if (raw is! num || !raw.isFinite) {
    throw PluginFailure('VIEW_INVALID', '$path 须为有限数字');
  }
  final value = raw.toDouble();
  if ((min != null && value < min) || (max != null && value > max)) {
    throw PluginFailure('VIEW_INVALID', '$path 超出范围');
  }
  return value;
}

String _tone(Object? raw, String path) {
  final value = _textOr(raw, 'surface', path);
  if (!_v2Tones.contains(value)) {
    throw PluginFailure('VIEW_INVALID', '$path 色调无效');
  }
  return value;
}

List<ViewNode> _v2Children(
  Object? raw,
  String path,
  int depth,
  int Function() count,
  String version,
) {
  if (raw is! List || raw.isEmpty || raw.length > 128) {
    throw PluginFailure('VIEW_INVALID', '$path 须为 1..128 项节点数组');
  }
  return [
    for (var i = 0; i < raw.length; i++)
      DeclarativeViews._node(raw[i], '$path[$i]', depth + 1, count, 2),
  ];
}

ViewNode _parseV2Node(
  Map<String, Object?> node,
  String path,
  int depth,
  int Function() count,
  String version,
) {
  final type = node['type'];
  switch (type) {
    case 'column':
      _keys(node, const {'type', 'children', 'gap'}, path);
      return V2ColumnSpec(
        children: List.unmodifiable(
          _v2Children(
            node['children'],
            '$path.children',
            depth,
            count,
            version,
          ),
        ),
        gap: node['gap'] == null
            ? 12
            : _number(node['gap'], '$path.gap', min: 0, max: 40),
      );
    case 'row':
      _keys(node, const {'type', 'children', 'gap', 'alignment'}, path);
      final alignment = _textOr(node['alignment'], 'start', '$path.alignment');
      if (!_v2Alignments.contains(alignment)) {
        throw PluginFailure('VIEW_INVALID', '$path.alignment 无效');
      }
      return V2RowSpec(
        children: List.unmodifiable(
          _v2Children(
            node['children'],
            '$path.children',
            depth,
            count,
            version,
          ),
        ),
        gap: node['gap'] == null
            ? 8
            : _number(node['gap'], '$path.gap', min: 0, max: 40),
        alignment: alignment,
      );
    case 'panel':
      _keys(node, const {'type', 'children', 'tone', 'padding'}, path);
      return V2PanelSpec(
        children: List.unmodifiable(
          _v2Children(
            node['children'],
            '$path.children',
            depth,
            count,
            version,
          ),
        ),
        tone: _tone(node['tone'], '$path.tone'),
        padding: node['padding'] == null
            ? 16
            : _number(node['padding'], '$path.padding', min: 0, max: 32),
      );
    case 'styledText':
      _keys(node, const {'type', 'value', 'style', 'color', 'align'}, path);
      final style = _textOr(node['style'], 'body', '$path.style');
      final color = _textOr(node['color'], 'onSurface', '$path.color');
      final align = _textOr(node['align'], 'start', '$path.align');
      if (!_v2TextStyles.contains(style)) {
        throw PluginFailure('VIEW_INVALID', '$path.style 无效');
      }
      if (!_v2Alignments.contains(align)) {
        throw PluginFailure('VIEW_INVALID', '$path.align 无效');
      }
      if (color != 'onSurface' && !_v2Tones.contains(color)) {
        throw PluginFailure('VIEW_INVALID', '$path.color 无效');
      }
      return V2TextSpec(
        _valueRef(node['value'], '$path.value', required: true)!,
        style: style,
        color: color,
        align: align,
      );
    case 'metric':
      _keys(node, const {
        'type',
        'label',
        'value',
        'caption',
        'trailing',
        'tone',
      }, path);
      return V2MetricSpec(
        label: _valueRef(node['label'], '$path.label', required: true)!,
        value: _valueRef(node['value'], '$path.value', required: true)!,
        caption: _valueRef(node['caption'], '$path.caption', required: false),
        trailing: _valueRef(
          node['trailing'],
          '$path.trailing',
          required: false,
        ),
        tone: _tone(node['tone'], '$path.tone'),
      );
    case 'progress':
      _keys(node, const {'type', 'value', 'label', 'trailing', 'tone'}, path);
      final rawValue = node['value'];
      final double value;
      final ValueRef? valueRef;
      if (rawValue is num) {
        value = _number(rawValue, '$path.value', min: 0, max: 1);
        valueRef = null;
      } else {
        valueRef = _valueRef(rawValue, '$path.value', required: true);
        value = 0;
      }
      return V2ProgressSpec(
        value: value,
        valueRef: valueRef,
        label: _valueRef(node['label'], '$path.label', required: false),
        trailing: _valueRef(
          node['trailing'],
          '$path.trailing',
          required: false,
        ),
        tone: _tone(node['tone'], '$path.tone'),
      );
    case 'badge':
      _keys(node, const {'type', 'label', 'tone'}, path);
      return V2BadgeSpec(
        label: _valueRef(node['label'], '$path.label', required: true)!,
        tone: _tone(node['tone'], '$path.tone'),
      );
    case 'divider':
      _keys(node, const {'type'}, path);
      return const V2DividerSpec();
    case 'spacer':
      _keys(node, const {'type', 'height'}, path);
      return V2SpacerSpec(
        node['height'] == null
            ? 12
            : _number(node['height'], '$path.height', min: 0, max: 64),
      );
    case 'collapsible':
      _keys(node, const {
        'type',
        'title',
        'subtitle',
        'children',
        'initiallyExpanded',
      }, path);
      final expanded = node['initiallyExpanded'];
      if (expanded != null && expanded is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.initiallyExpanded 须为布尔值');
      }
      return V2CollapsibleSpec(
        title: _valueRef(node['title'], '$path.title', required: true)!,
        subtitle: _valueRef(
          node['subtitle'],
          '$path.subtitle',
          required: false,
        ),
        children: List.unmodifiable(
          _v2Children(
            node['children'],
            '$path.children',
            depth,
            count,
            version,
          ),
        ),
        initiallyExpanded: expanded == true,
      );
    case 'segmented':
      _keys(node, const {'type', 'options', 'selected', 'id'}, path);
      final rawOptions = node['options'];
      if (rawOptions is! List ||
          rawOptions.length < 2 ||
          rawOptions.length > 8) {
        throw PluginFailure('VIEW_INVALID', '$path.options 须为 2..8 项文本数组');
      }
      final options = <String>[];
      for (var i = 0; i < rawOptions.length; i++) {
        final option = rawOptions[i];
        if (option is! String || option.isEmpty || option.length > 32) {
          throw PluginFailure('VIEW_INVALID', '$path.options[$i] 无效');
        }
        options.add(option);
      }
      final selected = node['selected'] ?? 0;
      if (selected is! int || selected < 0 || selected >= options.length) {
        throw PluginFailure('VIEW_INVALID', '$path.selected 无效');
      }
      final rawId = node['id'];
      final id = rawId == null ? '' : _identifier(rawId, '$path.id');
      return V2SegmentedSpec(
        options: List.unmodifiable(options),
        selected: selected,
        id: id,
      );
    case 'button':
      _keys(node, const {'type', 'label', 'action', 'tone', 'enabled'}, path);
      final enabled = node['enabled'];
      if (enabled != null && enabled is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.enabled 须为布尔值');
      }
      final rawAction = node['action'];
      final action = rawAction == null
          ? ''
          : _identifier(rawAction, '$path.action');
      final tone = _tone(node['tone'] ?? 'accent', '$path.tone');
      return V2ButtonSpec(
        label: _valueRef(node['label'], '$path.label', required: true)!,
        action: action,
        tone: tone,
        enabled: enabled != false,
      );
    default:
      throw PluginFailure('VIEW_TYPE_UNSUPPORTED', '未知视图节点：$type');
  }
}
