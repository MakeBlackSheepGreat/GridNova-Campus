part of 'declarative_views.dart';

/// v2 富 UI 节点：布局、总览指标、进度、徽标、分段栏、折叠区与按钮。
class V2ColumnSpec extends ViewNode {
  const V2ColumnSpec({
    required this.children,
    this.gap = 12,
    this.align = 'stretch',
  });
  final List<ViewNode> children;
  final double gap;
  final String align;
}

class V2RowSpec extends ViewNode {
  const V2RowSpec({
    required this.children,
    this.gap = 8,
    this.alignment = 'start',
    this.mainAxisAlignment = 'start',
    this.flex = const [],
    this.disableTextScaling = false,
  });
  final List<ViewNode> children;
  final double gap;
  final String alignment;
  final String mainAxisAlignment;
  final List<int> flex;
  final bool disableTextScaling;
}

class V2PanelSpec extends ViewNode {
  const V2PanelSpec({
    required this.children,
    this.tone = 'surface',
    this.toneField,
    this.borderToneField,
    this.gradient = false,
    this.padding = 16,
    this.paddingLeft,
    this.paddingRight,
    this.radius,
    this.gap = 12,
    this.borderAlpha,
  });
  final List<ViewNode> children;
  final String tone;
  final String? toneField;
  final String? borderToneField;
  final bool gradient;
  final double padding;
  final double? paddingLeft;

  /// 右内边距；null 表示未声明，渲染期回落 [padding]。
  ///
  /// 基准里「成绩行卡 14/14」「日期块 14/12」都是左右不同值，只给
  /// [paddingLeft] 时右侧会被 [padding] 顶掉，所以补这个对称项。
  final double? paddingRight;

  /// 插件声明的圆角；null 表示未声明，渲染期回落宿主 G20。
  ///
  /// 解析期只校验 0..32 的范围（越界拒绝），真正的「上限 G20」钳制
  /// 放在渲染期做，这样 22/30 这类声明能被接受并收敛到 20，而不是
  /// 让插件整页解析失败。
  final double? radius;
  final double gap;

  /// 边框透明度（0..1）；null 表示未声明，渲染期沿用宿主按明暗主题写死的
  /// 0.45（深色）/ 0.26（浅色）。
  ///
  /// 基准里「成绩行卡」这类边框是深浅色一致的固定 0.4（exams_page.dart 的
  /// withValues(alpha: 0.4)），宿主只按 tone 推导永远拿不到这个值。声明后
  /// 深浅色都按声明值走，不再按主题插值。
  final double? borderAlpha;
}

class V2TextSpec extends ViewNode {
  const V2TextSpec(
    this.value, {
    this.style = 'body',
    this.color = 'onSurface',
    this.colorField,
    this.align = 'start',
    this.maxLines,
    this.fontSize,
    this.letterSpacing,
    this.lineHeight,
    this.tabularFigures = false,
    this.disableTextScaling = false,
  });
  final ValueRef value;
  final String style;
  final String color;
  final String? colorField;
  final String align;
  final int? maxLines;
  final double? fontSize;
  final bool disableTextScaling;

  /// 字距（px）；null 表示未声明，沿用样式默认值。
  ///
  /// 大号数字在基准里用负字距（-1.2）收紧，避免 36px 主指标左右发虚。
  final double? letterSpacing;

  /// 行高倍数；null 表示未声明，沿用各样式原有的固定行高。
  final double? lineHeight;

  /// 是否启用等宽数字（FontFeature.tabularFigures）。
  ///
  /// 基准的分数/绩点/日期都用等宽数字，否则数字变化时整行会随字形宽度抖动。
  final bool tabularFigures;
}

class V2MetricSpec extends ViewNode {
  const V2MetricSpec({
    required this.label,
    required this.value,
    this.caption,
    this.trailing,
    this.tone = 'accent',
    this.disableTextScaling = false,
  });
  final ValueRef label;
  final ValueRef value;
  final ValueRef? caption;
  final ValueRef? trailing;
  final String tone;
  final bool disableTextScaling;
}

class V2ProgressSpec extends ViewNode {
  const V2ProgressSpec({
    this.value = 0,
    this.valueRef,
    this.label,
    this.trailing,
    this.tone = 'accent',
    this.height = 8,
  });
  final double value;
  final ValueRef? valueRef;
  final ValueRef? label;
  final ValueRef? trailing;
  final String tone;
  final double height;
}

class V2BadgeSpec extends ViewNode {
  const V2BadgeSpec({
    required this.label,
    this.tone = 'accent',
    this.toneField,
    this.size = 'default',
  });
  final ValueRef label;
  final String tone;
  final String? toneField;

  /// `status` 为 v5.1.1 数据源页那种状态胶囊：9.5px、圆角 4、无描边。
  final String size;
}

class V2DividerSpec extends ViewNode {
  const V2DividerSpec({
    this.orientation = 'horizontal',
    this.indent = 0,
    this.endIndent = 0,
    this.thickness = 1,
    this.height,
    this.tone,
    this.toneField,
    this.alpha,
  });
  final String orientation;
  final double indent;
  final double endIndent;
  final double thickness;
  final double? height;
  final String? tone;
  final String? toneField;
  final double? alpha;
}

class V2SpacerSpec extends ViewNode {
  const V2SpacerSpec(this.height);
  final double height;
}

class V2PaddingSpec extends ViewNode {
  const V2PaddingSpec({
    required this.children,
    this.left = 0,
    this.right = 0,
    this.top = 0,
    this.bottom = 0,
  });
  final List<ViewNode> children;
  final double left;
  final double right;
  final double top;
  final double bottom;
}

class V2BarsSpec extends ViewNode {
  const V2BarsSpec({required this.items});
  final List<V2BarItemSpec> items;
}

class V2BarItemSpec {
  const V2BarItemSpec({required this.label, required this.value, this.max});
  final ValueRef label;
  final ValueRef value;
  final ValueRef? max;
}

class V2SegmentBarSpec extends ViewNode {
  const V2SegmentBarSpec({
    required this.items,
    this.height = 10,
    this.label,
    this.trailing,
  });
  final List<V2SegmentBarItemSpec> items;
  final double height;
  final ValueRef? label;
  final ValueRef? trailing;
}

class V2SegmentBarItemSpec {
  const V2SegmentBarItemSpec({
    required this.value,
    this.tone = 'accent',
    this.alpha,
  });
  final ValueRef value;
  final String tone;

  /// 段色不透明度覆盖；null 表示用 tone 原色（基准的四段进度条用 0.2
  /// 表示「未得」段，见 v5.1.1 `credit_page.dart:582-590`）。
  final double? alpha;
}

class V2DialogSpec extends ViewNode {
  const V2DialogSpec({
    required this.label,
    this.title,
    this.icon,
    this.iconTone = 'accent',
    this.triggerIcon,
    this.fields = const [],
    this.children = const [],
    this.action = '',
    this.confirmLabel = '确定',
    this.cancelLabel = '取消',
    this.tone = 'accent',
    this.closeOnConfirm = false,
    this.seed = const {},
    this.successMessage,
    this.altLabel,
    this.altWhen,
  });
  final ValueRef label;
  final ValueRef? title;

  /// 对话框头部图标名（走 [kV2IconData] 白名单）；缺省不渲染图标，
  /// 标题与内容布局保持既有形态。
  final String? icon;

  /// 头部图标语义色；默认 accent，与对话框确认按钮的主色一致。
  final String iconTone;

  /// 触发器（打开对话框的那个按钮）的前置图标名；缺省保持纯文字按钮。
  ///
  /// 基准 `sources_page.dart` 的对话框触发器是 `OutlinedButton.icon`（前置图标 +
  /// 文案）。与头部 [icon] 分开：头部图标说「这个对话框是关于什么的」，触发器图标
  /// 说「这个按钮会做什么」，多数场景只需要其中一个。
  final String? triggerIcon;
  final List<V2DialogFieldSpec> fields;
  final List<ViewNode> children;
  final String action;
  final String confirmLabel;
  final String cancelLabel;
  final String tone;
  final bool closeOnConfirm;
  final Map<String, String> seed;
  final String? successMessage;
  final ValueRef? altLabel;
  final String? altWhen;
}

class V2DialogFieldSpec {
  const V2DialogFieldSpec({
    required this.name,
    required this.label,
    required this.defaultValue,
    required this.keyboard,
    this.min,
    this.max,
    this.help,
    this.errorText,
    this.rangeErrorText,
    this.exclusiveMin = false,
  });
  final String name;
  final String label;
  final ValueRef defaultValue;
  final String keyboard;
  final ValueRef? min;
  final ValueRef? max;
  final ValueRef? help;
  final String? errorText;
  final String? rangeErrorText;
  final bool exclusiveMin;
}

class V2SheetSpec extends ViewNode {
  const V2SheetSpec({
    required this.label,
    this.title,
    required this.children,
    this.variant = 'button',
    this.subtitle,
    this.icon = 'expandMore',
    this.trailingIcon = 'expandMore',
    this.maxLines = 1,
  });
  final ValueRef label;
  final ValueRef? title;
  final List<ViewNode> children;
  final String variant;
  final ValueRef? subtitle;
  final String icon;
  final String trailingIcon;
  final int maxLines;
}

class V2LinkSpec extends ViewNode {
  const V2LinkSpec({
    required this.label,
    required this.url,
    this.tone = 'accent',
    this.subtitle,
    this.variant = 'button',
    this.icon = 'openInNew',
    this.reportFailure = true,
    this.target = 'external',
  });
  final ValueRef label;
  final ValueRef url;
  final String tone;
  final ValueRef? subtitle;
  final String variant;
  final String icon;
  final bool reportFailure;
  final String target;
}

class V2IconSpec extends ViewNode {
  const V2IconSpec({
    required this.name,
    this.size = 18,
    this.tone = 'neutral',
    this.boxed = false,
  });
  final String name;
  final double size;
  final String tone;
  final bool boxed;
}

class V2ParagraphsSpec extends ViewNode {
  const V2ParagraphsSpec({required this.bind, this.emptyText = '暂无内容'});
  final String bind;
  final String emptyText;
}

class V2CalendarSpec extends ViewNode {
  const V2CalendarSpec({
    required this.month,
    this.marks = '',
    this.id = '',
    this.markLabels = false,
  });
  final ValueRef month;
  final String marks;
  final String id;
  final bool markLabels;
}

class V2ToggleSpec extends ViewNode {
  const V2ToggleSpec({
    required this.id,
    required this.label,
    this.altLabel,
    this.action = '',
    this.valueVar = '',
    this.iconOnly = false,
    this.icon,
    this.activeIcon,
  });
  final String id;
  final ValueRef label;
  final ValueRef? altLabel;
  final String action;
  final String valueVar;
  final bool iconOnly;
  final String? icon;
  final String? activeIcon;
}

class V2CollapsibleSpec extends ViewNode {
  const V2CollapsibleSpec({
    required this.title,
    this.subtitle,
    required this.children,
    this.initiallyExpanded = false,
    this.countFrom = '',
    this.trailing = const [],
    this.collectionSortFor = '',
    this.flat = false,
    this.subtitleInline = false,
    this.radius,
  });
  final ValueRef title;
  final ValueRef? subtitle;
  final List<ViewNode> children;
  final bool initiallyExpanded;
  final List<ViewNode> trailing;
  final String collectionSortFor;
  final bool flat;

  /// 副标题是否与标题同一行。
  ///
  /// **解析期接受、渲染期暂不分支**（1.19.0 起就登记在协议里，但两个渲染
  /// 分支都没读它：`flat` 形态无论如何都同行，非 `flat` 形态无论如何都分行）。
  /// 刻意先不接，原因是它有两条互斥语义都讲得通——「非 flat 卡片里副标题
  /// 并到标题同一行」与「作为 flat 形态的开关」——需要先与 v5.1.1 基准对拍
  /// 定稿；猜一个语义接上去会让插件声明的意图被错误解释。定稿后再在渲染期
  /// 分支，不要在这里给隐式默认行为。
  final bool subtitleInline;

  /// 标题/副标题里的 `{{count}}` 取哪个集合的过滤后行数；空则取第一个后代集合。
  final String countFrom;

  /// 折叠卡片的圆角；null 表示未声明，渲染期回落宿主 G20。
  ///
  /// 与 `panel.radius` 同一口径：解析期只校验 0..32（越界拒绝），
  /// 真正的「上限 G20、下限 0」钳制放在渲染期 `_v2DeclaredRadius` 里做。
  /// 未声明时折叠卡片仍是 kCardRadius，与 1.34.0 之前的硬编码一致；
  /// `flat: true` 的无卡片形态不画底板，声明该字段也不产生视觉效果。
  final double? radius;
}

class V2SegmentedSpec extends ViewNode {
  const V2SegmentedSpec({
    required this.options,
    this.selected = 0,
    this.id = '',
    this.topInset = 0,
    this.pullRefreshActions = const {},
    this.segmentActions = const {},
  });
  final List<String> options;
  final int selected;
  final String id;
  final double topInset;

  /// 分段切换时要执行的动作：分段文案 -> 动作 id。
  ///
  /// 用于「切到评价就加载评价」这类按需加载：一次切换只触发一次，且与
  /// `pullRefreshActions` 一样只允许只读动作。
  final Map<String, String> segmentActions;

  /// 分段级下拉刷新：分段文案 -> 该分段下拉要执行的动作。
  ///
  /// 成绩/考试这种同一页两个分段各绑不同同步范围的页面用它；未声明的分段
  /// 回落到页面级 [PageDefinition.pullRefreshAction]。键必须是 [options] 里的
  /// 文案；引用是否已绑定在解析期由 `DeclarativeViews.parse` 统一校验。
  final Map<String, V2SegmentPullSpec> pullRefreshActions;
}

/// 单个分段的下拉刷新声明：动作 id + 可选静默跳过条件。
class V2SegmentPullSpec {
  const V2SegmentPullSpec({required this.action, this.skipField});

  /// 下拉时执行的动作 id，须已在该页面 `actions` 或 `sourceSync` 中绑定。
  final String action;

  /// 静默跳过条件：该页面变量为 false 时下拉什么都不做，也不弹错误。
  ///
  /// 基准里下拉开关关闭时分段下拉不应触发流程（此前只能靠断言失败中止，
  /// 会弹错误提示）。变量缺省或非布尔时按「不跳过」处理。
  final String? skipField;
}

class V2SelectSpec extends ViewNode {
  const V2SelectSpec({
    required this.label,
    this.bind = '',
    required this.valueField,
    required this.labelField,
    required this.selected,
    this.action = '',
    required this.seedField,
    this.options = const [],
    this.debounceMs = 0,
    this.compact = false,
    this.icon,
    this.maxWidth,
    this.tooltip,
    this.triggerRadius,
    this.menuRadius,
    this.menuOffsetX,
    this.menuOffsetY,
    this.checkBold = false,
  });
  final String? label;
  final String bind;
  final List<String> options;
  final String valueField;
  final String labelField;
  final String selected;
  final String action;
  final String seedField;
  final int debounceMs;
  final bool compact;
  final String? icon;
  final double? maxWidth;

  /// 触发器长按/hover 提示；声明后 [label] 只作为提示文案，不再渲染浮动标签。
  ///
  /// 基准的学期选择器是「触发胶囊 + tooltip 切换学期」，没有输入框形态，
  /// 所以一旦声明 tooltip，InputDecoration.labelText 这条旧语义就停用。
  final String? tooltip;

  /// 触发器圆角；null 表示未声明，保持既有形态（紧凑回落同心角、非紧凑回落描边框默认值）。
  final double? triggerRadius;

  /// 展开菜单圆角；null 回落 kCardRadius（与历史硬编码等价）。
  final double? menuRadius;

  /// 菜单相对触发器的水平偏移；null 视为 0。
  final double? menuOffsetX;

  /// 菜单相对触发器的垂直偏移；null 视为 0。
  final double? menuOffsetY;

  /// 菜单项是否给当前选中项加勾选图标与加粗；默认 false 保持既有渲染。
  final bool checkBold;
}

class V2ButtonSpec extends ViewNode {
  const V2ButtonSpec({
    required this.label,
    this.action = '',
    this.tone = 'accent',
    this.enabled = true,
    this.seed = const {},
    this.icon,
    this.enabledField,
    this.disabledField,
    this.loading = false,
    this.loadingField,
    this.height,
    this.tooltip,
  });
  final ValueRef label;
  final String action;
  final String tone;
  final bool enabled;
  final Map<String, String> seed;
  final String? icon;
  final String? enabledField;
  final String? disabledField;
  final bool loading;
  final String? loadingField;
  final double? height;

  /// 长按/hover 提示（桌面端 hover、移动端长按）；缺省不包 Tooltip，
  /// 按钮渲染与声明前完全一致。
  final String? tooltip;
}

class V2TapSpec extends ViewNode {
  const V2TapSpec({
    required this.action,
    required this.children,
    this.seed = const {},
    this.radius = 0,
  });
  final String action;
  final List<ViewNode> children;
  final Map<String, String> seed;

  /// 点击热区圆角；缺省 0（直角热区，与声明前的 InkWell 行为一致）。
  ///
  /// 解析期校验 0..32，渲染期交给 `_v2DeclaredRadius`：下限 0、上限 G20。
  /// 该值只影响 InkWell 的水波纹裁剪轮廓，不画底板；要底板圆角请用
  /// 子节点里的 `panel.radius`。
  final double radius;
}

class V2ManageItemSpec {
  const V2ManageItemSpec({required this.id, required this.label});
  final String id;
  final String label;
}

class V2ManageSpec extends ViewNode {
  const V2ManageSpec({
    required this.label,
    required this.title,
    required this.hint,
    required this.action,
    required this.orderField,
    required this.pinnedField,
    required this.hiddenField,
    required this.items,
    this.failureText,
  });
  final String label;
  final String title;
  final String hint;
  final String action;
  final String orderField;
  final String pinnedField;
  final String hiddenField;
  final List<V2ManageItemSpec> items;

  /// 保存失败时展示的逐字文案（H-26）；未声明时沿用宿主现状。
  ///
  /// 保存本身由 [action] 指向的动作完成：动作返回失败后宿主优先展示本条声明，
  /// 因而基准里的「综合页设置保存失败，请重试」不再只能靠制品断言兜底。
  /// 解析期校验 1..80 字，渲染期只做展示，不参与动作编排。
  final String? failureText;
}

class V2ManagedSectionSpec {
  const V2ManagedSectionSpec({
    required this.id,
    required this.title,
    required this.icon,
    required this.children,
  });
  final String id;
  final String title;
  final String icon;
  final List<ViewNode> children;
}

class V2ManagedSectionsSpec extends ViewNode {
  const V2ManagedSectionsSpec({
    required this.orderField,
    required this.pinnedField,
    required this.hiddenField,
    required this.items,
  });
  final String orderField;
  final String pinnedField;
  final String hiddenField;
  final List<V2ManagedSectionSpec> items;
}

class V2ActionRowSpec extends ViewNode {
  const V2ActionRowSpec({
    required this.label,
    this.subtitle,
    this.icon = 'chevronRight',
    this.iconTone = 'neutral',
    this.badge,
    this.badgeTone = 'accent',
    this.trailingText,
    this.trailingTone = 'accent',
    this.trailingIcon,
    this.url,
    this.action = '',
    this.target = 'external',
    this.tooltip,
  });
  final ValueRef label;
  final ValueRef? subtitle;
  final String icon;
  final String iconTone;
  final ValueRef? badge;
  final String badgeTone;
  final ValueRef? trailingText;
  final String trailingTone;
  final String? trailingIcon;
  final ValueRef? url;
  final String action;
  final String target;

  /// 长按/hover 提示；缺省不包 Tooltip，行渲染与声明前完全一致。
  final String? tooltip;
}

class V2SwitchRowSpec extends ViewNode {
  const V2SwitchRowSpec({
    required this.label,
    this.subtitle,
    this.icon,
    this.iconField,
    this.iconTone = 'accent',
    this.iconToneField,
    this.badge,
    this.badgeTone = 'neutral',
    this.badgeToneField,
    this.value = false,
    this.valueField,
    this.enabled = true,
    this.enabledField,
    this.action = '',
    this.seed = const {},
    this.valueKey = 'value',
  });
  final ValueRef label;
  final ValueRef? subtitle;
  final String? icon;
  final String? iconField;
  final String iconTone;
  final String? iconToneField;
  final ValueRef? badge;
  final String badgeTone;
  final String? badgeToneField;
  final bool value;
  final String? valueField;
  final bool enabled;
  final String? enabledField;
  final String action;
  final Map<String, String> seed;
  final String valueKey;
}

class V2FormSheetSpec extends ViewNode {
  const V2FormSheetSpec({
    required this.label,
    this.icon,
    this.iconField,
    this.tone = 'accent',
    required this.title,
    this.subtitle,
    required this.fields,
    required this.actions,
    this.infoTextField,
    this.infoTone = 'success',
    this.errorTextField,
    this.errorTone = 'danger',
    this.progressField,
    this.progressTextField,
    this.progressTextTemplate = '{{completed}}/{{total}}',
    this.footerText,
  });
  final ValueRef label;
  final String? icon;
  final String? iconField;
  final String tone;
  final ValueRef title;
  final ValueRef? subtitle;
  final List<V2FormFieldSpec> fields;
  final List<V2FormActionSpec> actions;
  final String? infoTextField;
  final String infoTone;
  final String? errorTextField;
  final String errorTone;
  final String? progressField;
  final String? progressTextField;

  /// 进度文案模板：流程每走完一步，宿主把 `{{completed}}`/`{{total}}`/`{{step}}`
  /// 换成实时值写进 [progressTextField]。缺省只写「已完成/总数」，业务中文由
  /// 制品自己写在模板里（如 `提交中 {{completed}}/{{total}}`）。
  final String progressTextTemplate;
  final ValueRef? footerText;
}

class V2FormFieldSpec {
  const V2FormFieldSpec({
    required this.name,
    required this.label,
    required this.defaultValue,
    this.keyboard = 'text',
    this.maxLength,
    this.secret = false,
    this.prefixIcon,
    this.hint = '',
    this.action = '',
  });
  final String name;
  final String label;
  final ValueRef defaultValue;
  final String keyboard;
  final int? maxLength;
  final bool secret;
  final String? prefixIcon;
  final String hint;

  /// 与输入框同排的内联动作 id（如「获取动态码」）。
  ///
  /// 空串表示该字段独占整行。非空时解析期已校验它引用了本面板 `actions`
  /// 里声明的动作，且同一个动作只内联到一个字段；渲染期该字段变成
  /// `Expanded(输入框) + 右侧固定尺寸描边按钮`，该动作不再重复出现在整行
  /// 动作区。
  final String action;
}

class V2FormActionSpec {
  const V2FormActionSpec({
    this.label,
    required this.action,
    this.icon,
    this.tone = 'accent',
    this.enabledField,
    this.loadingField,
    this.labelField,
    this.seedFields = const {},
    this.closeOnSuccess = false,
    this.closeOnSuccessField,
    this.countdownSeconds,
    this.countdownLabel,
    this.width,
    this.height,
    this.loadingText,
  });
  final ValueRef? label;
  final String action;
  final String? icon;
  final String tone;
  final String? enabledField;
  final String? loadingField;
  final String? labelField;
  final Map<String, String> seedFields;
  final bool closeOnSuccess;
  final String? closeOnSuccessField;
  final int? countdownSeconds;
  final String? countdownLabel;

  /// 内联到字段右侧时的按钮宽高；null 表示未声明，内联默认 116×52，
  /// 整行动作始终忽略这两个值（整行按钮恒为 48 高、撑满宽度）。
  final double? width;
  final double? height;

  /// 内联按钮执行期间 spinner 旁的文案；null 表示执行期间只显示 spinner。
  final String? loadingText;
}

class V2ChipsSpec extends ViewNode {
  const V2ChipsSpec({required this.items, this.tone = 'accent'});
  final List<String> items;
  final String tone;
}

class V2TagSpec extends ViewNode {
  const V2TagSpec({
    required this.label,
    this.tone = 'accent',
    this.toneField,
    this.radius = 3,
    this.fontSize = 8.5,
    this.fontWeight = 'w600',
    this.backgroundAlpha = 0.13,
    this.paddingHorizontal = 4,
    this.paddingVertical = 1,
  });
  final ValueRef label;
  final String tone;
  final String? toneField;

  /// 徽标底板圆角；缺省 3（小字号徽标的小圆角，非 G20）。
  ///
  /// 解析期校验 0..32，渲染期按 `_v2DeclaredRadius` 落地（下限 0、
  /// 上限 G20），与 `panel.radius`/`tap.radius`/`collapsible.radius` 同口径。
  /// 宿主曾长期忽略该字段、一律画 kCardRadius，导致插件声明的 4/5 圆角失效。
  final double radius;
  final double fontSize;
  final String fontWeight;
  final double backgroundAlpha;
  final double paddingHorizontal;
  final double paddingVertical;
}

class V2WrapSpec extends ViewNode {
  const V2WrapSpec({
    required this.children,
    this.spacing = 8,
    this.runSpacing = 6,
  });
  final List<ViewNode> children;
  final double spacing;
  final double runSpacing;
}

class V2GroupedDimensionSpec {
  const V2GroupedDimensionSpec({
    required this.label,
    required this.field,
    this.order = const [],
    this.tones = const {},
  });
  final String label;
  final String field;
  final List<String> order;
  final Map<String, String> tones;
}

class V2GroupedCollectionSpec extends ViewNode {
  const V2GroupedCollectionSpec({
    required this.bind,
    required this.id,
    required this.dimensions,
    required this.item,
    this.defaultDimension = 0,
    this.initialExpanded = const [],
    this.expandAll = false,
    this.countTemplate = '{{count}} 门',
    this.sumField = 'credit',
    this.sumTemplate = '{{sum}} 分',
    this.emptyText = '这个筛选下没有课程',
    this.filterAllLabel = '全部',
    this.showControls = true,
    this.sumDecimals = 1,
    this.sumTrimZeros = false,
    this.summaryTemplate,
  });
  final String bind;
  final String id;
  final List<V2GroupedDimensionSpec> dimensions;
  final int defaultDimension;
  final List<String> initialExpanded;

  /// 所有分组默认展开。
  ///
  /// initialExpanded 只能写死具体分组名，而学分这类页面的分组值来自数据
  /// （性质/学期），作者无法预知；v5.1.1 在这里是所有分组直接铺开显示，
  /// 声明式默认全折叠会让人只看到几个标题就以为「没有课程」。
  final bool expandAll;
  final String countTemplate;
  final String sumField;
  final String sumTemplate;
  final String emptyText;
  final String filterAllLabel;
  final bool showControls;
  final int sumDecimals;
  final bool sumTrimZeros;
  final String? summaryTemplate;
  final ViewNode item;
}

const Set<String> _v2Tones = {
  'surface',
  'card',
  'warm',
  'hero',
  'heroSecondary',
  'heroTertiary',
  'primary',
  'accent',
  'success',
  'warning',
  'danger',
  'neutral',
  'muted',
};
const Set<String> _v2TextStyles = {
  'display',
  'headline',
  'title',
  'subtitle',
  'body',
  'caption',
  'label',
  'cardTitle',
  'meta',
  'tiny',
  'small',
  'bannerTitle',
  'tileTitle',
  'micro',
};
const Set<String> _v2Alignments = {'start', 'center', 'end'};

/// v2 图标名的唯一真源：解析期白名单与渲染期字形映射共用本表。
///
/// 历史问题是白名单（本文件）与字形映射（`declarative_page.dart` 的
/// `_v2IconData`）各维护一份名单，新增图标必须同时改两处；漏改的后果是
/// 「解析期接受但渲染成兜底圆点」或「字形有映射但解析期拒绝」。现在解析只查
/// [kV2IconData] 的键、渲染只查同一张表的取值，结构上不会再不同步。
const Map<String, IconData> kV2IconData = {
  'addTask': Icons.add_task_rounded,
  'apps': Icons.apps_outlined,
  'autoAwesome': Icons.auto_awesome_outlined,
  'calculate': Icons.calculate_outlined,
  'call': Icons.call_outlined,
  'callOutlined': Icons.call_outlined,
  'checkCircle': Icons.check_circle_outline_rounded,
  // 完成态实心勾（基准培养方案空态与完成标记用 48px 实心勾，与描边版并存）。
  'checkCircleFilled': Icons.check_circle,
  'chevronRight': Icons.chevron_right_rounded,
  'close': Icons.close_rounded,
  'cloudDownload': Icons.cloud_download_outlined,
  'compareArrows': Icons.compare_arrows_rounded,
  'description': Icons.description_outlined,
  'descriptionOutlined': Icons.description_outlined,
  'directionsBus': Icons.directions_bus_outlined,
  'directionsBusOutlined': Icons.directions_bus_outlined,
  'dragHandle': Icons.drag_handle_rounded,
  'edit': Icons.edit_outlined,
  'errorOutline': Icons.error_outline_rounded,
  'event': Icons.event_outlined,
  'eventAvailable': Icons.event_available_rounded,
  'eventBusy': Icons.event_busy_outlined,
  'eventNote': Icons.event_note_outlined,
  'expandMore': Icons.expand_more_rounded,
  'groups': Icons.groups_2_outlined,
  'historyEdu': Icons.history_edu_outlined,
  'info': Icons.info_outline_rounded,
  'insightsOutlined': Icons.insights_outlined,
  'link': Icons.link_rounded,
  'login': Icons.login_rounded,
  'locationOn': Icons.location_on_outlined,
  'locationOnOutlined': Icons.location_on_outlined,
  'localHospital': Icons.local_hospital_outlined,
  'localPhone': Icons.local_phone_outlined,
  'logout': Icons.logout_rounded,
  'menuBook': Icons.menu_book_outlined,
  'notifications': Icons.notifications_outlined,
  'openInNew': Icons.open_in_new_rounded,
  'password': Icons.password_rounded,
  'personOff': Icons.person_off_outlined,
  'phone': Icons.phone_outlined,
  'phoneAndroid': Icons.phone_android_rounded,
  'pictureAsPdf': Icons.picture_as_pdf_outlined,
  'place': Icons.place_outlined,
  'pushPin': Icons.push_pin,
  'pushPinOutlined': Icons.push_pin_outlined,
  'refresh': Icons.refresh_rounded,
  'ruleFolder': Icons.rule_folder_outlined,
  'schedule': Icons.schedule_outlined,
  'school': Icons.school_outlined,
  'science': Icons.science_outlined,
  'search': Icons.search_rounded,
  'sms': Icons.sms_outlined,
  'tune': Icons.tune_rounded,
  'verifiedUser': Icons.verified_user_rounded,
  'visibility': Icons.visibility_outlined,
  'visibilityOff': Icons.visibility_off_outlined,
  'warningAmber': Icons.warning_amber_rounded,
  'wifiOff': Icons.wifi_off_outlined,
  'wifiTethering': Icons.wifi_tethering_rounded,
};

final Set<String> _v2IconNames = kV2IconData.keys.toSet();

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

/// 可选的按钮/行提示文案：缺省返回 null（不包 Tooltip），声明时要求 1..80 字。
String? _optionalTooltip(Object? raw, String path) {
  if (raw == null) return null;
  if (raw is! String || raw.trim().isEmpty || raw.length > 80) {
    throw PluginFailure('VIEW_INVALID', '$path 须为 1..80 字字符串');
  }
  return raw;
}

String _dividerOrientation(Map<String, Object?> node, String path) {
  final raw = node['orientation'];
  final alias = node['direction'];
  if (raw != null && alias != null && raw != alias) {
    throw PluginFailure(
      'VIEW_INVALID',
      '$path.orientation 与 $path.direction 冲突',
    );
  }
  final value = _textOr(raw ?? alias, 'horizontal', '$path.orientation');
  if (value != 'horizontal' && value != 'vertical') {
    throw PluginFailure(
      'VIEW_INVALID',
      '$path.orientation 须为 horizontal/vertical',
    );
  }
  return value;
}

String _tagFontWeight(Object? raw, String path) {
  final value = _textOr(raw, 'w600', path);
  if (!_tagFontWeights.contains(value)) {
    throw PluginFailure('VIEW_INVALID', '$path 须为 w400/w500/w600/w700');
  }
  return value;
}

const Set<String> _tagFontWeights = {'w400', 'w500', 'w600', 'w700'};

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
      _keys(node, const {'type', 'children', 'gap', 'align'}, path);
      final columnAlign = node['align'] ?? 'stretch';
      if (columnAlign is! String ||
          !const {'stretch', 'start', 'center', 'end'}.contains(columnAlign)) {
        throw PluginFailure(
          'VIEW_INVALID',
          '$path.align 仅支持 stretch/start/center/end',
        );
      }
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
        align: columnAlign,
      );
    case 'row':
      _keys(node, const {
        'type',
        'children',
        'gap',
        'alignment',
        'mainAxisAlignment',
        'flex',
        'disableTextScaling',
      }, path);
      final alignment = _textOr(node['alignment'], 'start', '$path.alignment');
      if (!_v2Alignments.contains(alignment)) {
        throw PluginFailure('VIEW_INVALID', '$path.alignment 无效');
      }
      final mainAxisAlignment = _textOr(
        node['mainAxisAlignment'],
        'start',
        '$path.mainAxisAlignment',
      );
      if (!_v2Alignments.contains(mainAxisAlignment)) {
        throw PluginFailure('VIEW_INVALID', '$path.mainAxisAlignment 无效');
      }
      final disableTextScaling = node['disableTextScaling'] ?? false;
      if (disableTextScaling is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.disableTextScaling 须为布尔值');
      }
      final children = List<ViewNode>.unmodifiable(
        _v2Children(node['children'], '$path.children', depth, count, version),
      );
      final flex = <int>[];
      final rawFlex = node['flex'];
      if (rawFlex != null) {
        if (rawFlex is! List || rawFlex.length != children.length) {
          throw PluginFailure('VIEW_INVALID', '$path.flex 须与 children 等长');
        }
        for (var i = 0; i < rawFlex.length; i++) {
          final value = rawFlex[i];
          if (value is! int || value < 0 || value > 8) {
            throw PluginFailure('VIEW_INVALID', '$path.flex[$i] 须为 0..8');
          }
          flex.add(value);
        }
      }
      return V2RowSpec(
        children: children,
        gap: node['gap'] == null
            ? 8
            : _number(node['gap'], '$path.gap', min: 0, max: 40),
        alignment: alignment,
        mainAxisAlignment: mainAxisAlignment,
        flex: List.unmodifiable(flex),
        disableTextScaling: disableTextScaling,
      );
    case 'panel':
      _keys(node, const {
        'type',
        'children',
        'tone',
        'toneField',
        'borderToneField',
        'gradient',
        'padding',
        'paddingLeft',
        'paddingRight',
        'radius',
        'gap',
        'borderAlpha',
      }, path);
      final rawGradient = node['gradient'] ?? false;
      if (rawGradient is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.gradient 须为布尔值');
      }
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
        toneField: node['toneField'] == null
            ? null
            : _identifier(node['toneField'], '$path.toneField'),
        borderToneField: node['borderToneField'] == null
            ? null
            : _identifier(node['borderToneField'], '$path.borderToneField'),
        gradient: rawGradient,
        padding: node['padding'] == null
            ? 16
            : _number(node['padding'], '$path.padding', min: 0, max: 32),
        paddingLeft: node['paddingLeft'] == null
            ? null
            : _number(
                node['paddingLeft'],
                '$path.paddingLeft',
                min: 0,
                max: 32,
              ),
        paddingRight: node['paddingRight'] == null
            ? null
            : _number(
                node['paddingRight'],
                '$path.paddingRight',
                min: 0,
                max: 32,
              ),
        radius: node['radius'] == null
            ? null
            : _number(node['radius'], '$path.radius', min: 0, max: 32),
        gap: node['gap'] == null
            ? 12
            : _number(node['gap'], '$path.gap', min: 0, max: 32),
        borderAlpha: node['borderAlpha'] == null
            ? null
            : _number(node['borderAlpha'], '$path.borderAlpha', min: 0, max: 1),
      );
    case 'styledText':
      _keys(node, const {
        'type',
        'value',
        'style',
        'color',
        'align',
        'maxLines',
        'fontSize',
        'letterSpacing',
        'lineHeight',
        'tabularFigures',
        'disableTextScaling',
      }, path);
      final style = _textOr(node['style'], 'body', '$path.style');
      final align = _textOr(node['align'], 'start', '$path.align');
      var color = 'onSurface';
      String? colorField;
      final rawColor = node['color'];
      if (rawColor is Map) {
        final ref = _valueRef(rawColor, '$path.color', required: true)!;
        if (ref.field == null) {
          throw PluginFailure('VIEW_INVALID', '$path.color 仅支持 {field: …}');
        }
        colorField = ref.field;
      } else {
        color = _textOr(rawColor, 'onSurface', '$path.color');
      }
      if (!_v2TextStyles.contains(style)) {
        throw PluginFailure('VIEW_INVALID', '$path.style 无效');
      }
      if (!_v2Alignments.contains(align)) {
        throw PluginFailure('VIEW_INVALID', '$path.align 无效');
      }
      if (color != 'onSurface' && !_v2Tones.contains(color)) {
        throw PluginFailure('VIEW_INVALID', '$path.color 无效');
      }
      final maxLines = node['maxLines'];
      if (maxLines != null &&
          (maxLines is! int || maxLines < 1 || maxLines > 8)) {
        throw PluginFailure('VIEW_INVALID', '$path.maxLines 须为 1..8 整数');
      }
      final disableTextScaling = node['disableTextScaling'] ?? false;
      if (disableTextScaling is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.disableTextScaling 须为布尔值');
      }
      final tabularFigures = node['tabularFigures'] ?? false;
      if (tabularFigures is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.tabularFigures 须为布尔值');
      }
      return V2TextSpec(
        _valueRef(node['value'], '$path.value', required: true)!,
        style: style,
        color: color,
        colorField: colorField,
        align: align,
        maxLines: maxLines as int?,
        fontSize: node['fontSize'] == null
            ? null
            : _number(node['fontSize'], '$path.fontSize', min: 6, max: 48),
        // 负字距是基准收字的要求（36px 主绩点 -1.2），下限放宽到 -4；
        // 行高只接受 0.8..2 的倍数，低于 0.8 会裁字、高于 2 已经不是排版微调。
        letterSpacing: node['letterSpacing'] == null
            ? null
            : _number(
                node['letterSpacing'],
                '$path.letterSpacing',
                min: -4,
                max: 8,
              ),
        lineHeight: node['lineHeight'] == null
            ? null
            : _number(node['lineHeight'], '$path.lineHeight', min: 0.8, max: 2),
        tabularFigures: tabularFigures,
        disableTextScaling: disableTextScaling,
      );
    case 'metric':
      _keys(node, const {
        'type',
        'label',
        'value',
        'caption',
        'trailing',
        'tone',
        'disableTextScaling',
      }, path);
      final disableTextScaling = node['disableTextScaling'] ?? false;
      if (disableTextScaling is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.disableTextScaling 须为布尔值');
      }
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
        disableTextScaling: disableTextScaling,
      );
    case 'progress':
      _keys(node, const {
        'type',
        'value',
        'label',
        'trailing',
        'tone',
        'height',
      }, path);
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
        height: node['height'] == null
            ? 8
            : _number(node['height'], '$path.height', min: 1, max: 12),
      );
    case 'badge':
      _keys(node, const {'type', 'label', 'tone', 'toneField', 'size'}, path);
      final size = node['size'] == null
          ? 'default'
          : _textOr(node['size'], 'default', '$path.size');
      if (size != 'default' && size != 'status') {
        throw PluginFailure('VIEW_INVALID', '$path.size 只支持 default 或 status');
      }
      return V2BadgeSpec(
        label: _valueRef(node['label'], '$path.label', required: true)!,
        tone: _tone(node['tone'], '$path.tone'),
        toneField: node['toneField'] == null
            ? null
            : _identifier(node['toneField'], '$path.toneField'),
        size: size,
      );
    case 'divider':
      _keys(node, const {
        'type',
        'orientation',
        'direction',
        'indent',
        'endIndent',
        'thickness',
        'height',
        'tone',
        'toneField',
        'alpha',
      }, path);
      final orientation = _dividerOrientation(node, path);
      final double? height;
      if (node['height'] == null) {
        if (orientation == 'vertical') {
          throw PluginFailure('VIEW_INVALID', '$path.height 竖向分隔线须显式声明高度');
        }
        height = null;
      } else {
        height = _number(node['height'], '$path.height', min: 1, max: 240);
      }
      return V2DividerSpec(
        orientation: orientation,
        indent: node['indent'] == null
            ? 0
            : _number(node['indent'], '$path.indent', min: 0, max: 64),
        endIndent: node['endIndent'] == null
            ? 0
            : _number(node['endIndent'], '$path.endIndent', min: 0, max: 64),
        thickness: node['thickness'] == null
            ? 1
            : _number(node['thickness'], '$path.thickness', min: 0.1, max: 8),
        height: height,
        tone: node['tone'] == null ? null : _tone(node['tone'], '$path.tone'),
        toneField: node['toneField'] == null
            ? null
            : _identifier(node['toneField'], '$path.toneField'),
        alpha: node['alpha'] == null
            ? null
            : _number(node['alpha'], '$path.alpha', min: 0, max: 1),
      );
    case 'bars':
      _keys(node, const {'type', 'items'}, path);
      final rawItems = node['items'];
      if (rawItems is! List || rawItems.isEmpty || rawItems.length > 12) {
        throw PluginFailure('VIEW_INVALID', '$path.items 须为 1..12 项数组');
      }
      final items = <V2BarItemSpec>[];
      for (var i = 0; i < rawItems.length; i++) {
        final itemPath = '$path.items[$i]';
        final item = _obj(rawItems[i], itemPath);
        _keys(item, const {'label', 'value', 'max'}, itemPath);
        items.add(
          V2BarItemSpec(
            label: _valueRef(item['label'], '$itemPath.label', required: true)!,
            value: _valueRef(item['value'], '$itemPath.value', required: true)!,
            max: _valueRef(item['max'], '$itemPath.max', required: false),
          ),
        );
      }
      return V2BarsSpec(items: List.unmodifiable(items));
    case 'segmentBar':
      _keys(node, const {'type', 'items', 'height', 'label', 'trailing'}, path);
      final rawSegments = node['items'];
      if (rawSegments is! List ||
          rawSegments.isEmpty ||
          rawSegments.length > 8) {
        throw PluginFailure('VIEW_INVALID', '$path.items 须为 1..8 项分段数组');
      }
      final segments = <V2SegmentBarItemSpec>[];
      for (var i = 0; i < rawSegments.length; i++) {
        final itemPath = '$path.items[$i]';
        final item = _obj(rawSegments[i], itemPath);
        _keys(item, const {'value', 'tone', 'alpha'}, itemPath);
        final rawValue = item['value'];
        segments.add(
          V2SegmentBarItemSpec(
            value: rawValue is num
                ? ValueRef.literal(
                    _number(
                      rawValue,
                      '$itemPath.value',
                      min: 0,
                      max: 1,
                    ).toString(),
                  )
                : _valueRef(rawValue, '$itemPath.value', required: true)!,
            tone: item['tone'] == null
                ? 'accent'
                : _tone(item['tone'], '$itemPath.tone'),
            alpha: item['alpha'] == null
                ? null
                : _number(item['alpha'], '$itemPath.alpha', min: 0, max: 1),
          ),
        );
      }
      return V2SegmentBarSpec(
        items: List.unmodifiable(segments),
        height: node['height'] == null
            ? 10
            : _number(node['height'], '$path.height', min: 4, max: 24),
        label: _valueRef(node['label'], '$path.label', required: false),
        trailing: _valueRef(
          node['trailing'],
          '$path.trailing',
          required: false,
        ),
      );
    case 'dialog':
      _keys(node, const {
        'type',
        'label',
        'title',
        'fields',
        'children',
        'action',
        'confirmLabel',
        'cancelLabel',
        'tone',
        'closeOnConfirm',
        'seed',
        'successMessage',
        'altLabel',
        'altWhen',
        'icon',
        'iconTone',
        'triggerIcon',
      }, path);
      final rawClose = node['closeOnConfirm'];
      if (rawClose != null && rawClose is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.closeOnConfirm 须为布尔值');
      }
      final rawFields = node['fields'];
      final fields = <V2DialogFieldSpec>[];
      if (rawFields != null) {
        if (rawFields is! List || rawFields.length > 8) {
          throw PluginFailure('VIEW_INVALID', '$path.fields 须为不超过 8 项数组');
        }
        for (var i = 0; i < rawFields.length; i++) {
          final fieldPath = '$path.fields[$i]';
          final field = _obj(rawFields[i], fieldPath);
          _keys(field, const {
            'name',
            'label',
            'default',
            'keyboard',
            'min',
            'max',
            'help',
            'errorText',
            'rangeErrorText',
            'exclusiveMin',
          }, fieldPath);
          final name = field['name'];
          final label = field['label'];
          final defaultValue = _valueRef(
            field['default'] ?? '',
            '$fieldPath.default',
            required: true,
          )!;
          final keyboard = _textOr(
            field['keyboard'],
            'text',
            '$fieldPath.keyboard',
          );
          if (name is! String ||
              !RegExp(r'^[a-z][a-zA-Z0-9]{0,31}$').hasMatch(name) ||
              label is! String ||
              label.isEmpty ||
              label.length > 40 ||
              (defaultValue.literal != null &&
                  defaultValue.literal!.length > 64) ||
              !const {
                'text',
                'number',
                'decimal',
                'date',
                'time',
              }.contains(keyboard)) {
            throw PluginFailure('VIEW_INVALID', '$fieldPath 无效');
          }
          final minValue = _valueRef(
            field['min'],
            '$fieldPath.min',
            required: false,
          );
          final maxValue = _valueRef(
            field['max'],
            '$fieldPath.max',
            required: false,
          );
          final help = _valueRef(
            field['help'],
            '$fieldPath.help',
            required: false,
          );
          final rawExclusiveMin = field['exclusiveMin'];
          if (rawExclusiveMin != null && rawExclusiveMin is! bool) {
            throw PluginFailure(
              'VIEW_INVALID',
              '$fieldPath.exclusiveMin 须为布尔值',
            );
          }
          final errorText = field['errorText'];
          final rangeErrorText = field['rangeErrorText'];
          if ((errorText != null &&
                  (errorText is! String ||
                      errorText.isEmpty ||
                      errorText.length > 80)) ||
              (rangeErrorText != null &&
                  (rangeErrorText is! String ||
                      rangeErrorText.isEmpty ||
                      rangeErrorText.length > 80))) {
            throw PluginFailure(
              'VIEW_INVALID',
              '$fieldPath.errorText/rangeErrorText 须为 1..80 字字符串',
            );
          }
          fields.add(
            V2DialogFieldSpec(
              name: name,
              label: label,
              defaultValue: defaultValue,
              keyboard: keyboard,
              min: minValue,
              max: maxValue,
              help: help,
              errorText: errorText as String?,
              rangeErrorText: rangeErrorText as String?,
              exclusiveMin: rawExclusiveMin == true,
            ),
          );
        }
      }
      final rawChildren = node['children'];
      final children = rawChildren == null
          ? const <ViewNode>[]
          : List<ViewNode>.unmodifiable(
              _v2Children(rawChildren, '$path.children', depth, count, version),
            );
      final rawAction = node['action'];
      final action = rawAction == null
          ? ''
          : _identifier(rawAction, '$path.action');
      final seed = <String, String>{};
      final rawSeed = node['seed'];
      if (rawSeed != null) {
        if (rawSeed is! Map || rawSeed.length > 8) {
          throw PluginFailure('VIEW_INVALID', '$path.seed 须为不超过 8 项对象');
        }
        for (final entry in rawSeed.entries) {
          final key = entry.key.toString();
          if (!RegExp(r'^[a-z][a-zA-Z0-9]{0,31}$').hasMatch(key)) {
            throw PluginFailure('VIEW_INVALID', '$path.seed 变量名无效');
          }
          seed[key] = _identifier(entry.value, '$path.seed.$key');
        }
      }
      final altWhen = node['altWhen'] == null
          ? null
          : _identifier(node['altWhen'], '$path.altWhen');
      if ((altWhen == null) != (node['altLabel'] == null)) {
        throw PluginFailure('VIEW_INVALID', '$path.altLabel 与 altWhen 须同时提供');
      }
      final altLabel = node['altLabel'] == null
          ? null
          : _valueRef(node['altLabel'], '$path.altLabel', required: true);
      String? icon;
      if (node['icon'] != null) {
        icon = _textOr(node['icon'], 'accent', '$path.icon');
        if (!_v2IconNames.contains(icon)) {
          throw PluginFailure('VIEW_INVALID', '$path.icon 无效');
        }
      }
      String? triggerIcon;
      if (node['triggerIcon'] != null) {
        final value = node['triggerIcon'];
        if (value is! String || !_v2IconNames.contains(value)) {
          throw PluginFailure('VIEW_INVALID', '$path.triggerIcon 无效');
        }
        triggerIcon = value;
      }
      return V2DialogSpec(
        label: _valueRef(node['label'], '$path.label', required: true)!,
        title: _valueRef(node['title'], '$path.title', required: false),
        icon: icon,
        iconTone: _tone(node['iconTone'] ?? 'accent', '$path.iconTone'),
        triggerIcon: triggerIcon,
        fields: List.unmodifiable(fields),
        children: children,
        action: action,
        confirmLabel: _textOr(node['confirmLabel'], '确定', '$path.confirmLabel'),
        cancelLabel: _textOr(node['cancelLabel'], '取消', '$path.cancelLabel'),
        tone: _tone(node['tone'] ?? 'accent', '$path.tone'),
        closeOnConfirm: rawClose == true,
        seed: Map.unmodifiable(seed),
        successMessage:
            _textOr(node['successMessage'], '', '$path.successMessage').isEmpty
            ? null
            : _textOr(node['successMessage'], '', '$path.successMessage'),
        altLabel: altLabel,
        altWhen: altWhen,
      );
    case 'sheet':
      _keys(node, const {
        'type',
        'label',
        'title',
        'children',
        'variant',
        'subtitle',
        'icon',
        'trailingIcon',
        'maxLines',
      }, path);
      final variant = _textOr(node['variant'], 'button', '$path.variant');
      if (variant != 'button' && variant != 'row') {
        throw PluginFailure('VIEW_INVALID', '$path.variant 仅支持 button/row');
      }
      final icon = _textOr(node['icon'], 'expandMore', '$path.icon');
      final trailingIcon = _textOr(
        node['trailingIcon'],
        'expandMore',
        '$path.trailingIcon',
      );
      if (!_v2IconNames.contains(icon)) {
        throw PluginFailure('VIEW_INVALID', '$path.icon 无效');
      }
      if (!_v2IconNames.contains(trailingIcon)) {
        throw PluginFailure('VIEW_INVALID', '$path.trailingIcon 无效');
      }
      final maxLines = node['maxLines'];
      if (maxLines != null &&
          (maxLines is! int || maxLines < 1 || maxLines > 4)) {
        throw PluginFailure('VIEW_INVALID', '$path.maxLines 须为 1..4 整数');
      }
      return V2SheetSpec(
        label: _valueRef(node['label'], '$path.label', required: true)!,
        title: _valueRef(node['title'], '$path.title', required: false),
        variant: variant,
        subtitle: _valueRef(
          node['subtitle'],
          '$path.subtitle',
          required: false,
        ),
        icon: icon,
        trailingIcon: trailingIcon,
        maxLines: (maxLines as int?) ?? 1,
        children: List.unmodifiable(
          _v2Children(
            node['children'],
            '$path.children',
            depth,
            count,
            version,
          ),
        ),
      );
    case 'actionRow':
      _keys(node, const {
        'type',
        'label',
        'subtitle',
        'icon',
        'iconTone',
        'badge',
        'badgeTone',
        'trailingText',
        'trailingTone',
        'trailingIcon',
        'url',
        'action',
        'target',
        'tooltip',
      }, path);
      final icon = _textOr(node['icon'], 'chevronRight', '$path.icon');
      if (!_v2IconNames.contains(icon)) {
        throw PluginFailure('VIEW_INVALID', '$path.icon 无效');
      }
      String? trailingIcon;
      if (node['trailingIcon'] != null) {
        trailingIcon = _textOr(
          node['trailingIcon'],
          'chevronRight',
          '$path.trailingIcon',
        );
        if (!_v2IconNames.contains(trailingIcon)) {
          throw PluginFailure('VIEW_INVALID', '$path.trailingIcon 无效');
        }
      }
      final url = _valueRef(node['url'], '$path.url', required: false);
      if (url?.literal != null &&
          !(url!.literal!.startsWith('http://') ||
              url.literal!.startsWith('https://') ||
              url.literal!.startsWith('tel:'))) {
        throw PluginFailure('VIEW_INVALID', '$path.url 仅支持 http(s) 或 tel: 地址');
      }
      final target = _textOr(node['target'], 'external', '$path.target');
      if (target != 'external' && target != 'builtIn') {
        throw PluginFailure(
          'VIEW_INVALID',
          '$path.target 仅支持 builtIn 或 external',
        );
      }
      final rawAction = node['action'];
      final action = rawAction == null
          ? ''
          : _identifier(rawAction, '$path.action');
      return V2ActionRowSpec(
        label: _valueRef(node['label'], '$path.label', required: true)!,
        subtitle: _valueRef(
          node['subtitle'],
          '$path.subtitle',
          required: false,
        ),
        icon: icon,
        iconTone: _tone(node['iconTone'] ?? 'neutral', '$path.iconTone'),
        badge: _valueRef(node['badge'], '$path.badge', required: false),
        badgeTone: _tone(node['badgeTone'] ?? 'accent', '$path.badgeTone'),
        trailingText: _valueRef(
          node['trailingText'],
          '$path.trailingText',
          required: false,
        ),
        trailingTone: _tone(
          node['trailingTone'] ?? 'accent',
          '$path.trailingTone',
        ),
        trailingIcon: trailingIcon,
        url: url,
        action: action,
        target: target,
        tooltip: _optionalTooltip(node['tooltip'], '$path.tooltip'),
      );
    case 'switchRow':
      _keys(node, const {
        'type',
        'label',
        'subtitle',
        'icon',
        'iconField',
        'iconTone',
        'iconToneField',
        'badge',
        'badgeTone',
        'badgeToneField',
        'value',
        'valueField',
        'enabled',
        'enabledField',
        'action',
        'seed',
        'valueKey',
      }, path);
      String? icon;
      if (node['icon'] != null) {
        icon = _textOr(node['icon'], '', '$path.icon');
        if (!_v2IconNames.contains(icon)) {
          throw PluginFailure('VIEW_INVALID', '$path.icon 无效');
        }
      }
      final rawValue = node['value'] ?? false;
      if (rawValue is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.value 须为布尔值');
      }
      final rawEnabled = node['enabled'] ?? true;
      if (rawEnabled is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.enabled 须为布尔值');
      }
      final rawAction = node['action'];
      final action = rawAction == null
          ? ''
          : _identifier(rawAction, '$path.action');
      final seed = <String, String>{};
      final rawSeed = node['seed'];
      if (rawSeed != null) {
        if (rawSeed is! Map || rawSeed.length > 8) {
          throw PluginFailure('VIEW_INVALID', '$path.seed 须为不超过 8 项对象');
        }
        for (final entry in rawSeed.entries) {
          final key = entry.key.toString();
          if (!RegExp(r'^[a-z][a-zA-Z0-9]{0,31}$').hasMatch(key)) {
            throw PluginFailure('VIEW_INVALID', '$path.seed 变量名无效');
          }
          seed[key] = _identifier(entry.value, '$path.seed.$key');
        }
      }
      return V2SwitchRowSpec(
        label: _valueRef(node['label'], '$path.label', required: true)!,
        subtitle: _valueRef(
          node['subtitle'],
          '$path.subtitle',
          required: false,
        ),
        icon: icon,
        iconField: node['iconField'] == null
            ? null
            : _identifier(node['iconField'], '$path.iconField'),
        iconTone: _tone(node['iconTone'] ?? 'accent', '$path.iconTone'),
        iconToneField: node['iconToneField'] == null
            ? null
            : _identifier(node['iconToneField'], '$path.iconToneField'),
        badge: _valueRef(node['badge'], '$path.badge', required: false),
        badgeTone: _tone(node['badgeTone'] ?? 'neutral', '$path.badgeTone'),
        badgeToneField: node['badgeToneField'] == null
            ? null
            : _identifier(node['badgeToneField'], '$path.badgeToneField'),
        value: rawValue,
        valueField: node['valueField'] == null
            ? null
            : _identifier(node['valueField'], '$path.valueField'),
        enabled: rawEnabled,
        enabledField: node['enabledField'] == null
            ? null
            : _identifier(node['enabledField'], '$path.enabledField'),
        action: action,
        seed: Map.unmodifiable(seed),
        valueKey: node['valueKey'] == null
            ? 'value'
            : _identifier(node['valueKey'], '$path.valueKey'),
      );
    case 'formSheet':
      _keys(node, const {
        'type',
        'label',
        'icon',
        'iconField',
        'tone',
        'title',
        'subtitle',
        'fields',
        'actions',
        'infoTextField',
        'infoTone',
        'errorTextField',
        'errorTone',
        'progressField',
        'progressTextField',
        'progressTextTemplate',
        'footerText',
      }, path);
      String? triggerIcon;
      if (node['icon'] != null) {
        triggerIcon = _textOr(node['icon'], '', '$path.icon');
        if (!_v2IconNames.contains(triggerIcon)) {
          throw PluginFailure('VIEW_INVALID', '$path.icon 无效');
        }
      }
      final rawFields = node['fields'];
      if (rawFields is! List || rawFields.isEmpty || rawFields.length > 8) {
        throw PluginFailure('VIEW_INVALID', '$path.fields 须为 1..8 项数组');
      }
      final fieldNames = <String>{};
      final fields = <V2FormFieldSpec>[];
      for (var i = 0; i < rawFields.length; i++) {
        final fieldPath = '$path.fields[$i]';
        final field = _obj(rawFields[i], fieldPath);
        _keys(field, const {
          'name',
          'label',
          'default',
          'keyboard',
          'maxLength',
          'secret',
          'prefixIcon',
          'hint',
          'action',
        }, fieldPath);
        final name = _identifier(field['name'], '$fieldPath.name');
        if (!fieldNames.add(name)) {
          throw PluginFailure('VIEW_INVALID', '$fieldPath.name 重复');
        }
        final fieldLabel = field['label'];
        if (fieldLabel is! String ||
            fieldLabel.isEmpty ||
            fieldLabel.length > 40) {
          throw PluginFailure('VIEW_INVALID', '$fieldPath.label 无效');
        }
        final defaultValue = _valueRef(
          field['default'] ?? '',
          '$fieldPath.default',
          required: true,
        )!;
        final keyboard = _textOr(
          field['keyboard'],
          'text',
          '$fieldPath.keyboard',
        );
        if (!const {'text', 'phone', 'number', 'otp'}.contains(keyboard)) {
          throw PluginFailure(
            'VIEW_INVALID',
            '$fieldPath.keyboard 仅支持 text/phone/number/otp',
          );
        }
        final maxLength = field['maxLength'];
        if (maxLength != null &&
            (maxLength is! int || maxLength < 1 || maxLength > 32)) {
          throw PluginFailure(
            'VIEW_INVALID',
            '$fieldPath.maxLength 须为 1..32 整数',
          );
        }
        final secret = field['secret'] ?? false;
        if (secret is! bool) {
          throw PluginFailure('VIEW_INVALID', '$fieldPath.secret 须为布尔值');
        }
        String? prefixIcon;
        if (field['prefixIcon'] != null) {
          prefixIcon = _textOr(
            field['prefixIcon'],
            '',
            '$fieldPath.prefixIcon',
          );
          if (!_v2IconNames.contains(prefixIcon)) {
            throw PluginFailure('VIEW_INVALID', '$fieldPath.prefixIcon 无效');
          }
        }
        final hint = _textOr(field['hint'], '', '$fieldPath.hint');
        if (hint.length > 80) {
          throw PluginFailure('VIEW_INVALID', '$fieldPath.hint 过长');
        }
        // 内联动作：字段渲染成「输入框 + 右侧按钮」，动作本身仍须在本面板
        // `actions` 里完整声明（文案、启用/加载条件、倒计时都在那边）。
        final inlineAction = field['action'] == null
            ? ''
            : _identifier(field['action'], '$fieldPath.action');
        fields.add(
          V2FormFieldSpec(
            name: name,
            label: fieldLabel,
            defaultValue: defaultValue,
            keyboard: keyboard,
            maxLength: maxLength as int?,
            secret: secret,
            prefixIcon: prefixIcon,
            hint: hint,
            action: inlineAction,
          ),
        );
      }
      final rawActions = node['actions'];
      if (rawActions is! List || rawActions.isEmpty || rawActions.length > 6) {
        throw PluginFailure('VIEW_INVALID', '$path.actions 须为 1..6 项数组');
      }
      final actions = <V2FormActionSpec>[];
      for (var i = 0; i < rawActions.length; i++) {
        final actionPath = '$path.actions[$i]';
        final action = _obj(rawActions[i], actionPath);
        _keys(action, const {
          'label',
          'action',
          'icon',
          'tone',
          'enabledField',
          'loadingField',
          'labelField',
          'seedFields',
          'closeOnSuccess',
          'closeOnSuccessField',
          'countdownSeconds',
          'countdownLabel',
          'width',
          'height',
          'loadingText',
        }, actionPath);
        final actionId = _identifier(action['action'], '$actionPath.action');
        final actionLabel = _valueRef(
          action['label'],
          '$actionPath.label',
          required: false,
        );
        final labelField = action['labelField'] == null
            ? null
            : _identifier(action['labelField'], '$actionPath.labelField');
        if (actionLabel == null && labelField == null) {
          throw PluginFailure(
            'VIEW_INVALID',
            '$actionPath.label 或 labelField 必填',
          );
        }
        String? actionIcon;
        if (action['icon'] != null) {
          actionIcon = _textOr(action['icon'], '', '$actionPath.icon');
          if (!_v2IconNames.contains(actionIcon)) {
            throw PluginFailure('VIEW_INVALID', '$actionPath.icon 无效');
          }
        }
        final seedFields = <String, String>{};
        final rawSeedFields = action['seedFields'];
        if (rawSeedFields != null) {
          if (rawSeedFields is! Map || rawSeedFields.length > 8) {
            throw PluginFailure(
              'VIEW_INVALID',
              '$actionPath.seedFields 须为不超过 8 项对象',
            );
          }
          for (final entry in rawSeedFields.entries) {
            final key = entry.key.toString();
            if (!RegExp(r'^[a-z][a-zA-Z0-9]{0,31}$').hasMatch(key)) {
              throw PluginFailure(
                'VIEW_INVALID',
                '$actionPath.seedFields 变量名无效',
              );
            }
            seedFields[key] = _identifier(
              entry.value,
              '$actionPath.seedFields.$key',
            );
          }
        }
        final rawClose = action['closeOnSuccess'] ?? false;
        if (rawClose is! bool) {
          throw PluginFailure(
            'VIEW_INVALID',
            '$actionPath.closeOnSuccess 须为布尔值',
          );
        }
        final rawCountdown = action['countdownSeconds'];
        if (rawCountdown != null &&
            (rawCountdown is! int || rawCountdown < 1 || rawCountdown > 600)) {
          throw PluginFailure(
            'VIEW_INVALID',
            '$actionPath.countdownSeconds 须为 1..600 整数',
          );
        }
        final countdownLabel = _textOr(
          action['countdownLabel'],
          '重新发送({{seconds}}s)',
          '$actionPath.countdownLabel',
        );
        if (countdownLabel.length > 80) {
          throw PluginFailure('VIEW_INVALID', '$actionPath.countdownLabel 过长');
        }
        final actionWidth = action['width'] == null
            ? null
            : _number(action['width'], '$actionPath.width', min: 56, max: 240);
        final actionHeight = action['height'] == null
            ? null
            : _number(action['height'], '$actionPath.height', min: 32, max: 88);
        final loadingText = action['loadingText'] == null
            ? null
            : _textOr(action['loadingText'], '', '$actionPath.loadingText');
        if (loadingText != null &&
            (loadingText.isEmpty || loadingText.length > 24)) {
          throw PluginFailure(
            'VIEW_INVALID',
            '$actionPath.loadingText 须为 1..24 字',
          );
        }
        actions.add(
          V2FormActionSpec(
            label: actionLabel,
            action: actionId,
            icon: actionIcon,
            tone: _tone(action['tone'] ?? 'accent', '$actionPath.tone'),
            enabledField: action['enabledField'] == null
                ? null
                : _identifier(
                    action['enabledField'],
                    '$actionPath.enabledField',
                  ),
            loadingField: action['loadingField'] == null
                ? null
                : _identifier(
                    action['loadingField'],
                    '$actionPath.loadingField',
                  ),
            labelField: labelField,
            seedFields: Map.unmodifiable(seedFields),
            closeOnSuccess: rawClose,
            closeOnSuccessField: action['closeOnSuccessField'] == null
                ? null
                : _identifier(
                    action['closeOnSuccessField'],
                    '$actionPath.closeOnSuccessField',
                  ),
            countdownSeconds: rawCountdown as int?,
            countdownLabel: countdownLabel,
            width: actionWidth,
            height: actionHeight,
            loadingText: loadingText,
          ),
        );
      }
      // 内联动作白名单：字段只能引用本面板已声明的动作，同一个动作只能内联到
      // 一个字段。少了这条校验，制品写错 id 会得到「输入框旁边永远是空槽」，
      // 而动作区里那条按钮又因为被内联而不再渲染。
      final inlineOwners = <String, String>{};
      for (var i = 0; i < fields.length; i++) {
        final inline = fields[i].action;
        if (inline.isEmpty) continue;
        if (!actions.any((entry) => entry.action == inline)) {
          throw PluginFailure(
            'VIEW_INVALID',
            '$path.fields[$i].action 须引用本面板已声明的动作：$inline',
          );
        }
        final owner = inlineOwners[inline];
        if (owner != null) {
          throw PluginFailure(
            'VIEW_INVALID',
            '$path.fields[$i].action 与字段 $owner 内联了同一个动作：$inline',
          );
        }
        inlineOwners[inline] = fields[i].name;
      }
      String? optionalField(String key) {
        final raw = node[key];
        return raw == null ? null : _identifier(raw, '$path.$key');
      }

      return V2FormSheetSpec(
        label: _valueRef(node['label'], '$path.label', required: true)!,
        icon: triggerIcon,
        iconField: optionalField('iconField'),
        tone: _tone(node['tone'] ?? 'accent', '$path.tone'),
        title: _valueRef(node['title'], '$path.title', required: true)!,
        subtitle: _valueRef(
          node['subtitle'],
          '$path.subtitle',
          required: false,
        ),
        fields: List.unmodifiable(fields),
        actions: List.unmodifiable(actions),
        infoTextField: optionalField('infoTextField'),
        infoTone: _tone(node['infoTone'] ?? 'success', '$path.infoTone'),
        errorTextField: optionalField('errorTextField'),
        errorTone: _tone(node['errorTone'] ?? 'danger', '$path.errorTone'),
        progressField: optionalField('progressField'),
        progressTextField: optionalField('progressTextField'),
        progressTextTemplate: _textOr(
          node['progressTextTemplate'],
          '{{completed}}/{{total}}',
          '$path.progressTextTemplate',
        ),
        footerText: _valueRef(
          node['footerText'],
          '$path.footerText',
          required: false,
        ),
      );
    // 刻意不提供 `radius`：chips 是 40 高的装饰件，底板恒为 kDecorRadius(10)，
    // 套 G20 会被压成药丸。需要自定义圆角的场景用 `tag.radius`/`tap.radius`
    // 或 `panel.radius`（解析期 0..32，渲染期钳到 G20）；这里接受多余键会让插件
    // 声明一个永远不生效的参数。
    case 'chips':
      _keys(node, const {'type', 'items', 'tone'}, path);
      final rawItems = node['items'];
      if (rawItems is! List || rawItems.isEmpty || rawItems.length > 32) {
        throw PluginFailure('VIEW_INVALID', '$path.items 须为 1..32 项数组');
      }
      final items = <String>[];
      for (var i = 0; i < rawItems.length; i++) {
        final item = rawItems[i];
        if (item is! String || item.isEmpty || item.length > 24) {
          throw PluginFailure('VIEW_INVALID', '$path.items[$i] 无效');
        }
        items.add(item);
      }
      return V2ChipsSpec(
        items: List.unmodifiable(items),
        tone: _tone(node['tone'] ?? 'accent', '$path.tone'),
      );
    case 'tag':
      _keys(node, const {
        'type',
        'label',
        'tone',
        'toneField',
        'radius',
        'fontSize',
        'fontWeight',
        'backgroundAlpha',
        'paddingHorizontal',
        'paddingVertical',
      }, path);
      var tone = 'accent';
      String? toneField;
      final rawTone = node['tone'];
      if (rawTone is Map) {
        final ref = _valueRef(rawTone, '$path.tone', required: true)!;
        if (ref.field == null) {
          throw PluginFailure('VIEW_INVALID', '$path.tone 仅支持 {field: …}');
        }
        toneField = ref.field;
      } else {
        tone = _tone(rawTone ?? 'accent', '$path.tone');
      }
      if (node['toneField'] != null) {
        if (toneField != null) {
          throw PluginFailure('VIEW_INVALID', '$path.tone 与 toneField 只能二选一');
        }
        toneField = _identifier(node['toneField'], '$path.toneField');
      }
      return V2TagSpec(
        label: _valueRef(node['label'], '$path.label', required: true)!,
        tone: tone,
        toneField: toneField,
        // 与 panel/tap/collapsible/searchRadius 同一口径：解析期 0..32，
        // 渲染期再由 _v2DeclaredRadius 钳到「下限 0、上限 G20」。
        // 旧实现只到 16，是为了让一个从不生效的字段不至于整页解析失败；
        // 该字段已经真正接上渲染，这里放宽到与其它圆角字段一致。
        radius: node['radius'] == null
            ? 3
            : _number(node['radius'], '$path.radius', min: 0, max: 32),
        fontSize: node['fontSize'] == null
            ? 8.5
            : _number(node['fontSize'], '$path.fontSize', min: 6, max: 24),
        fontWeight: _tagFontWeight(node['fontWeight'], '$path.fontWeight'),
        backgroundAlpha: node['backgroundAlpha'] == null
            ? 0.13
            : _number(
                node['backgroundAlpha'],
                '$path.backgroundAlpha',
                min: 0,
                max: 1,
              ),
        paddingHorizontal: node['paddingHorizontal'] == null
            ? 4
            : _number(
                node['paddingHorizontal'],
                '$path.paddingHorizontal',
                min: 0,
                max: 16,
              ),
        paddingVertical: node['paddingVertical'] == null
            ? 1
            : _number(
                node['paddingVertical'],
                '$path.paddingVertical',
                min: 0,
                max: 16,
              ),
      );
    case 'wrap':
      _keys(node, const {'type', 'children', 'spacing', 'runSpacing'}, path);
      return V2WrapSpec(
        children: List.unmodifiable(
          _v2Children(
            node['children'],
            '$path.children',
            depth,
            count,
            version,
          ),
        ),
        spacing: node['spacing'] == null
            ? 8
            : _number(node['spacing'], '$path.spacing', min: 0, max: 32),
        runSpacing: node['runSpacing'] == null
            ? 6
            : _number(node['runSpacing'], '$path.runSpacing', min: 0, max: 32),
      );
    case 'groupedCollection':
      _keys(node, const {
        'type',
        'bind',
        'id',
        'dimensions',
        'defaultDimension',
        'initialExpanded',
        'expandAll',
        'countTemplate',
        'sumField',
        'sumTemplate',
        'emptyText',
        'filterAllLabel',
        'showControls',
        'sumDecimals',
        'sumTrimZeros',
        'summaryTemplate',
        'item',
      }, path);
      final bind = _identifier(node['bind'], '$path.bind');
      final id = _identifier(node['id'], '$path.id');
      final rawDimensions = node['dimensions'];
      if (rawDimensions is! List ||
          rawDimensions.isEmpty ||
          rawDimensions.length > 6) {
        throw PluginFailure('VIEW_INVALID', '$path.dimensions 须为 1..6 项数组');
      }
      final dimensions = <V2GroupedDimensionSpec>[];
      for (var i = 0; i < rawDimensions.length; i++) {
        final dimPath = '$path.dimensions[$i]';
        final dim = _obj(rawDimensions[i], dimPath);
        _keys(dim, const {'label', 'field', 'order', 'tones'}, dimPath);
        final label = dim['label'];
        if (label is! String || label.isEmpty || label.length > 16) {
          throw PluginFailure('VIEW_INVALID', '$dimPath.label 无效');
        }
        final field = _identifier(dim['field'], '$dimPath.field');
        final order = <String>[];
        if (dim['order'] != null) {
          final rawOrder = dim['order'];
          if (rawOrder is! List || rawOrder.length > 16) {
            throw PluginFailure('VIEW_INVALID', '$dimPath.order 须为不超过 16 项数组');
          }
          for (var j = 0; j < rawOrder.length; j++) {
            final item = rawOrder[j];
            if (item is! String || item.isEmpty || item.length > 24) {
              throw PluginFailure('VIEW_INVALID', '$dimPath.order[$j] 无效');
            }
            order.add(item);
          }
        }
        final tones = <String, String>{};
        if (dim['tones'] != null) {
          final rawTones = dim['tones'];
          if (rawTones is! Map || rawTones.length > 16) {
            throw PluginFailure('VIEW_INVALID', '$dimPath.tones 须为不超过 16 项对象');
          }
          for (final entry in rawTones.entries) {
            final key = entry.key.toString();
            if (key.isEmpty || key.length > 24) {
              throw PluginFailure('VIEW_INVALID', '$dimPath.tones 键无效');
            }
            tones[key] = _tone(entry.value, '$dimPath.tones.$key');
          }
        }
        dimensions.add(
          V2GroupedDimensionSpec(
            label: label,
            field: field,
            order: List.unmodifiable(order),
            tones: Map.unmodifiable(tones),
          ),
        );
      }
      final rawDefault = node['defaultDimension'] ?? 0;
      if (rawDefault is! int ||
          rawDefault < 0 ||
          rawDefault >= dimensions.length) {
        throw PluginFailure('VIEW_INVALID', '$path.defaultDimension 无效');
      }
      final initialExpanded = <String>[];
      if (node['initialExpanded'] != null) {
        final rawExpanded = node['initialExpanded'];
        if (rawExpanded is! List || rawExpanded.length > 32) {
          throw PluginFailure(
            'VIEW_INVALID',
            '$path.initialExpanded 须为不超过 32 项数组',
          );
        }
        for (var i = 0; i < rawExpanded.length; i++) {
          final item = rawExpanded[i];
          if (item is! String || item.isEmpty || item.length > 24) {
            throw PluginFailure('VIEW_INVALID', '$path.initialExpanded[$i] 无效');
          }
          initialExpanded.add(item);
        }
      }
      String text(String key, String fallback) {
        final value = node[key] ?? fallback;
        if (value is! String || value.isEmpty || value.length > 80) {
          throw PluginFailure('VIEW_INVALID', '$path.$key 无效');
        }
        return value;
      }
      final showControls = node['showControls'] ?? true;
      if (showControls is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.showControls 须为布尔值');
      }
      final sumDecimals = node['sumDecimals'] ?? 1;
      if (sumDecimals is! int || sumDecimals < 0 || sumDecimals > 4) {
        throw PluginFailure('VIEW_INVALID', '$path.sumDecimals 须为 0..4 的整数');
      }
      final sumTrimZeros = node['sumTrimZeros'] ?? false;
      if (sumTrimZeros is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.sumTrimZeros 须为布尔值');
      }
      final expandAll = node['expandAll'] ?? false;
      if (expandAll is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.expandAll 须为布尔值');
      }
      String? summaryTemplate;
      if (node['summaryTemplate'] != null) {
        final rawSummary = node['summaryTemplate'];
        if (rawSummary is! String ||
            rawSummary.isEmpty ||
            rawSummary.length > 120) {
          throw PluginFailure(
            'VIEW_INVALID',
            '$path.summaryTemplate 须为 1..120 字符文本',
          );
        }
        final sumOfFields = <String>{};
        for (final match in RegExp(
          r'\{\{([^{}]*)\}\}',
        ).allMatches(rawSummary)) {
          final token = match.group(1)!;
          if (token == 'count' || token == 'sum' || token == 'group') continue;
          final field = token.startsWith('sumOf.')
              ? token.substring('sumOf.'.length)
              : '';
          if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,63}$').hasMatch(field)) {
            throw PluginFailure(
              'VIEW_INVALID',
              '$path.summaryTemplate 含未知占位符：{{$token}}',
            );
          }
          sumOfFields.add(field);
        }
        if (sumOfFields.length > 4) {
          throw PluginFailure(
            'VIEW_INVALID',
            '$path.summaryTemplate 的 sumOf 字段不得超过 4 个',
          );
        }
        summaryTemplate = rawSummary;
      }
      return V2GroupedCollectionSpec(
        bind: bind,
        id: id,
        dimensions: List.unmodifiable(dimensions),
        defaultDimension: rawDefault,
        initialExpanded: List.unmodifiable(initialExpanded),
        expandAll: expandAll,
        countTemplate: text('countTemplate', '{{count}} 门'),
        sumField: _identifier(node['sumField'], '$path.sumField'),
        sumTemplate: text('sumTemplate', '{{sum}} 分'),
        emptyText: text('emptyText', '这个筛选下没有课程'),
        filterAllLabel: text('filterAllLabel', '全部'),
        showControls: showControls,
        sumDecimals: sumDecimals,
        sumTrimZeros: sumTrimZeros,
        summaryTemplate: summaryTemplate,
        item: _parseV2Node(
          _obj(node['item'], '$path.item'),
          '$path.item',
          depth + 1,
          count,
          '2',
        ),
      );
    case 'link':
      _keys(node, const {
        'type',
        'label',
        'url',
        'tone',
        'subtitle',
        'variant',
        'icon',
        'reportFailure',
        'target',
      }, path);
      final url = _valueRef(node['url'], '$path.url', required: true)!;
      if (url.literal != null &&
          !(url.literal!.startsWith('http://') ||
              url.literal!.startsWith('https://'))) {
        throw PluginFailure('VIEW_INVALID', '$path.url 须为 http(s) 地址');
      }
      final target = _textOr(node['target'], 'external', '$path.target');
      if (target != 'external' && target != 'builtIn') {
        throw PluginFailure(
          'VIEW_INVALID',
          '$path.target 仅支持 builtIn 或 external',
        );
      }
      final variant = _textOr(node['variant'], 'button', '$path.variant');
      if (variant != 'button' && variant != 'card') {
        throw PluginFailure('VIEW_INVALID', '$path.variant 仅支持 button/card');
      }
      final icon = _textOr(node['icon'], 'openInNew', '$path.icon');
      if (!_v2IconNames.contains(icon)) {
        throw PluginFailure('VIEW_INVALID', '$path.icon 无效');
      }
      final rawReportFailure = node['reportFailure'];
      if (rawReportFailure != null && rawReportFailure is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.reportFailure 须为布尔值');
      }
      return V2LinkSpec(
        label: _valueRef(node['label'], '$path.label', required: true)!,
        url: url,
        tone: _tone(node['tone'] ?? 'accent', '$path.tone'),
        subtitle: _valueRef(
          node['subtitle'],
          '$path.subtitle',
          required: false,
        ),
        variant: variant,
        icon: icon,
        reportFailure: rawReportFailure != false,
        target: target,
      );
    case 'icon':
      _keys(node, const {'type', 'name', 'size', 'tone', 'boxed'}, path);
      final name = _textOr(node['name'], '', '$path.name');
      if (!_v2IconNames.contains(name)) {
        throw PluginFailure('VIEW_INVALID', '$path.name 无效');
      }
      final boxed = node['boxed'] ?? false;
      if (boxed is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.boxed 须为布尔值');
      }
      return V2IconSpec(
        name: name,
        // 上限 48：基准培养方案空态的完成态实心勾就是 48px；再大只是装饰，
        // 放开没有收益，仍守住「不鼓励拿 icon 当插图」这条线。
        size: node['size'] == null
            ? 18
            : _number(node['size'], '$path.size', min: 12, max: 48),
        tone: _tone(node['tone'] ?? 'neutral', '$path.tone'),
        boxed: boxed,
      );
    case 'paragraphs':
      _keys(node, const {'type', 'bind', 'emptyText'}, path);
      final bind = node['bind'];
      if (bind is! String ||
          !RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,31}$').hasMatch(bind)) {
        throw PluginFailure('VIEW_INVALID', '$path.bind 无效');
      }
      final emptyText = node['emptyText'];
      if (emptyText != null &&
          (emptyText is! String ||
              emptyText.isEmpty ||
              emptyText.length > 80)) {
        throw PluginFailure('VIEW_INVALID', '$path.emptyText 无效');
      }
      return V2ParagraphsSpec(
        bind: bind,
        emptyText: (emptyText as String?) ?? '暂无内容',
      );
    case 'calendar':
      _keys(node, const {'type', 'month', 'marks', 'id', 'markLabels'}, path);
      final rawMarks = node['marks'];
      final marks = rawMarks == null
          ? ''
          : _identifier(rawMarks, '$path.marks');
      final rawId = node['id'];
      final id = rawId == null ? '' : _identifier(rawId, '$path.id');
      final rawMarkLabels = node['markLabels'] ?? false;
      if (rawMarkLabels is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.markLabels 须为布尔值');
      }
      return V2CalendarSpec(
        month: _valueRef(node['month'], '$path.month', required: true)!,
        marks: marks,
        id: id,
        markLabels: rawMarkLabels,
      );
    case 'toggle':
      _keys(node, const {
        'type',
        'id',
        'label',
        'altLabel',
        'action',
        'valueVar',
        'iconOnly',
        'icon',
        'activeIcon',
      }, path);
      final iconOnly = node['iconOnly'] ?? false;
      if (iconOnly is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.iconOnly 须为布尔值');
      }
      String? optionalIcon(String key) {
        final raw = node[key];
        if (raw == null) return null;
        final value = _textOr(raw, '', '$path.$key');
        if (!_v2IconNames.contains(value)) {
          throw PluginFailure('VIEW_INVALID', '$path.$key 无效');
        }
        return value;
      }

      return V2ToggleSpec(
        id: _identifier(node['id'], '$path.id'),
        label: _valueRef(node['label'], '$path.label', required: true)!,
        altLabel: _valueRef(
          node['altLabel'],
          '$path.altLabel',
          required: false,
        ),
        action: node['action'] == null
            ? ''
            : _identifier(node['action'], '$path.action'),
        valueVar: node['valueVar'] == null
            ? ''
            : _variableRef(node['valueVar'], '$path.valueVar'),
        iconOnly: iconOnly,
        icon: optionalIcon('icon'),
        activeIcon: optionalIcon('activeIcon'),
      );
    case 'spacer':
      _keys(node, const {'type', 'height'}, path);
      return V2SpacerSpec(
        node['height'] == null
            ? 12
            : _number(node['height'], '$path.height', min: 0, max: 64),
      );
    case 'padding':
      _keys(node, const {
        'type',
        'left',
        'right',
        'top',
        'bottom',
        'children',
      }, path);
      double inset(String key) => node[key] == null
          ? 0
          : _number(node[key], '$path.$key', min: 0, max: 64);
      return V2PaddingSpec(
        left: inset('left'),
        right: inset('right'),
        top: inset('top'),
        bottom: inset('bottom'),
        children: List.unmodifiable(
          _v2Children(
            node['children'],
            '$path.children',
            depth,
            count,
            version,
          ),
        ),
      );
    case 'collapsible':
      _keys(node, const {
        'type',
        'title',
        'subtitle',
        'children',
        'initiallyExpanded',
        'countFrom',
        'trailing',
        'collectionSortFor',
        'flat',
        'subtitleInline',
        'radius',
      }, path);
      final expanded = node['initiallyExpanded'];
      if (expanded != null && expanded is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.initiallyExpanded 须为布尔值');
      }
      final flat = node['flat'] ?? false;
      final subtitleInline = node['subtitleInline'] ?? false;
      if (flat is! bool || subtitleInline is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.flat/subtitleInline 须为布尔值');
      }
      final rawCountFrom = node['countFrom'];
      final countFrom = rawCountFrom == null
          ? ''
          : _identifier(rawCountFrom, '$path.countFrom');
      final collectionSortFor = node['collectionSortFor'] == null
          ? ''
          : _identifier(node['collectionSortFor'], '$path.collectionSortFor');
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
        countFrom: countFrom,
        trailing: node['trailing'] == null
            ? const <ViewNode>[]
            : List<ViewNode>.unmodifiable(
                _v2Children(
                  node['trailing'],
                  '$path.trailing',
                  depth,
                  count,
                  version,
                ),
              ),
        collectionSortFor: collectionSortFor,
        flat: flat,
        subtitleInline: subtitleInline,
        // 与 panel.radius 同一口径：解析期只校验 0..32，上限 G20 在渲染期钳。
        radius: node['radius'] == null
            ? null
            : _number(node['radius'], '$path.radius', min: 0, max: 32),
      );
    case 'segmented':
      _keys(node, const {
        'type',
        'options',
        'selected',
        'id',
        'topInset',
        'pullRefreshActions',
        'segmentActions',
      }, path);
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
      // 分段级下拉刷新：键是分段文案，值是动作 id 或 {action, skipField}。
      // 引用是否已绑定由页面级解析统一校验（这里拿不到页面 actions）。
      final rawSegmentPulls = node['pullRefreshActions'];
      final segmentPulls = <String, V2SegmentPullSpec>{};
      if (rawSegmentPulls != null) {
        if (rawSegmentPulls is! Map ||
            rawSegmentPulls.isEmpty ||
            rawSegmentPulls.length > 8) {
          throw PluginFailure(
            'VIEW_INVALID',
            '$path.pullRefreshActions 须为 1..8 项对象',
          );
        }
        for (final entry in rawSegmentPulls.entries) {
          final label = entry.key.toString();
          if (!options.contains(label)) {
            throw PluginFailure(
              'VIEW_INVALID',
              '$path.pullRefreshActions 的键须为已声明的分段文案：$label',
            );
          }
          final entryPath = '$path.pullRefreshActions.$label';
          final rawPull = entry.value;
          String pullAction;
          String? skipField;
          if (rawPull is String) {
            pullAction = _identifier(rawPull, entryPath);
          } else if (rawPull is Map) {
            final pull = _obj(rawPull, entryPath);
            _keys(pull, const {'action', 'skipField'}, entryPath);
            pullAction = _identifier(pull['action'], '$entryPath.action');
            skipField = pull['skipField'] == null
                ? null
                : _identifier(pull['skipField'], '$entryPath.skipField');
          } else {
            throw PluginFailure(
              'VIEW_INVALID',
              '$entryPath 须为动作 id 或 {action, skipField}',
            );
          }
          if (segmentPulls.containsKey(label)) {
            throw PluginFailure(
              'VIEW_INVALID',
              '$path.pullRefreshActions 含重复分段：$label',
            );
          }
          segmentPulls[label] = V2SegmentPullSpec(
            action: pullAction,
            skipField: skipField,
          );
        }
      }
      // 分段切换动作：键是分段文案，值是动作 id；引用是否已绑定由页面级解析统一校验。
      final rawSegmentActions = node['segmentActions'];
      final segmentActions = <String, String>{};
      if (rawSegmentActions != null) {
        if (rawSegmentActions is! Map ||
            rawSegmentActions.isEmpty ||
            rawSegmentActions.length > 8) {
          throw PluginFailure(
            'VIEW_INVALID',
            '$path.segmentActions 须为 1..8 项对象',
          );
        }
        for (final entry in rawSegmentActions.entries) {
          final label = entry.key.toString();
          if (!options.contains(label)) {
            throw PluginFailure(
              'VIEW_INVALID',
              '$path.segmentActions 的键须为已声明的分段文案：$label',
            );
          }
          if (segmentActions.containsKey(label)) {
            throw PluginFailure(
              'VIEW_INVALID',
              '$path.segmentActions 含重复分段：$label',
            );
          }
          segmentActions[label] = _identifier(
            entry.value,
            '$path.segmentActions.$label',
          );
        }
      }
      return V2SegmentedSpec(
        options: List.unmodifiable(options),
        selected: selected,
        id: id,
        topInset: node['topInset'] == null
            ? 0
            : _number(node['topInset'], '$path.topInset', min: 0, max: 64),
        pullRefreshActions: Map.unmodifiable(segmentPulls),
        segmentActions: Map.unmodifiable(segmentActions),
      );
    case 'select':
      _keys(node, const {
        'type',
        'label',
        'bind',
        'options',
        'valueField',
        'labelField',
        'selected',
        'action',
        'seedField',
        'debounceMs',
        'compact',
        'icon',
        'maxWidth',
        'tooltip',
        'triggerRadius',
        'menuRadius',
        'menuOffsetX',
        'menuOffsetY',
        'checkBold',
      }, path);
      final compact = node['compact'] ?? false;
      if (compact is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.compact 须为布尔值');
      }
      String? selectIcon;
      if (node['icon'] != null) {
        selectIcon = _textOr(node['icon'], '', '$path.icon');
        if (!_v2IconNames.contains(selectIcon)) {
          throw PluginFailure('VIEW_INVALID', '$path.icon 无效');
        }
      }
      final label = node['label'];
      if (label != null &&
          (label is! String || label.isEmpty || label.length > 40)) {
        throw PluginFailure('VIEW_INVALID', '$path.label 无效');
      }
      final tooltip = node['tooltip'];
      if (tooltip != null &&
          (tooltip is! String || tooltip.isEmpty || tooltip.length > 40)) {
        throw PluginFailure('VIEW_INVALID', '$path.tooltip 无效');
      }
      final checkBold = node['checkBold'] ?? false;
      if (checkBold is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.checkBold 须为布尔值');
      }
      String identifier(String key) {
        final value = node[key];
        if (value is! String ||
            !RegExp(r'^[a-zA-Z][a-zA-Z0-9_.-]{0,63}$').hasMatch(value)) {
          throw PluginFailure('VIEW_INVALID', '$path.$key 无效');
        }
        return value;
      }
      final hasBind = node['bind'] != null;
      final rawOptions = node['options'];
      if (hasBind == (rawOptions != null)) {
        throw const PluginFailure(
          'VIEW_INVALID',
          'select 须且只须给 bind 或 options',
        );
      }
      final staticOptions = <String>[];
      if (rawOptions != null) {
        if (rawOptions is! List ||
            rawOptions.isEmpty ||
            rawOptions.length > 32) {
          throw const PluginFailure(
            'VIEW_INVALID',
            'select.options 须为 1..32 项文本数组',
          );
        }
        for (var i = 0; i < rawOptions.length; i++) {
          final option = rawOptions[i];
          if (option is! String || option.isEmpty || option.length > 32) {
            throw PluginFailure('VIEW_INVALID', '$path.options[$i] 无效');
          }
          staticOptions.add(option);
        }
      }
      final rawDebounce = node['debounceMs'] ?? 0;
      if (rawDebounce is! int || rawDebounce < 0 || rawDebounce > 2000) {
        throw PluginFailure('VIEW_INVALID', '$path.debounceMs 须为 0..2000 的整数');
      }
      final maxWidth = node['maxWidth'] == null
          ? null
          : _number(node['maxWidth'], '$path.maxWidth', min: 24, max: 1200);
      return V2SelectSpec(
        label: label as String?,
        bind: hasBind ? identifier('bind') : '',
        options: List.unmodifiable(staticOptions),
        valueField: identifier('valueField'),
        labelField: identifier('labelField'),
        selected: identifier('selected'),
        action: node['action'] == null
            ? ''
            : _identifier(node['action'], '$path.action'),
        seedField: identifier('seedField'),
        debounceMs: rawDebounce,
        compact: compact,
        icon: selectIcon,
        maxWidth: maxWidth,
        tooltip: tooltip as String?,
        // 两个圆角与 panel.radius 同一口径：解析期只校验 0..32，上限 G20 在渲染期钳。
        triggerRadius: node['triggerRadius'] == null
            ? null
            : _number(
                node['triggerRadius'],
                '$path.triggerRadius',
                min: 0,
                max: 32,
              ),
        menuRadius: node['menuRadius'] == null
            ? null
            : _number(node['menuRadius'], '$path.menuRadius', min: 0, max: 32),
        menuOffsetX: node['menuOffsetX'] == null
            ? null
            : _number(
                node['menuOffsetX'],
                '$path.menuOffsetX',
                min: -80,
                max: 80,
              ),
        menuOffsetY: node['menuOffsetY'] == null
            ? null
            : _number(
                node['menuOffsetY'],
                '$path.menuOffsetY',
                min: -80,
                max: 80,
              ),
        checkBold: checkBold,
      );
    case 'button':
      _keys(node, const {
        'type',
        'label',
        'action',
        'tone',
        'enabled',
        'enabledField',
        'disabledField',
        'seed',
        'icon',
        'loading',
        'loadingField',
        'height',
        'tooltip',
      }, path);
      final enabled = node['enabled'];
      if (enabled != null && enabled is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.enabled 须为布尔值');
      }
      final rawLoading = node['loading'] ?? false;
      if (rawLoading is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.loading 须为布尔值');
      }
      String? icon;
      if (node['icon'] != null) {
        icon = _textOr(node['icon'], '', '$path.icon');
        if (!_v2IconNames.contains(icon)) {
          throw PluginFailure('VIEW_INVALID', '$path.icon 无效');
        }
      }
      final rawAction = node['action'];
      final action = rawAction == null
          ? ''
          : _identifier(rawAction, '$path.action');
      final tone = _tone(node['tone'] ?? 'accent', '$path.tone');
      final seed = <String, String>{};
      final rawSeed = node['seed'];
      if (rawSeed != null) {
        if (rawSeed is! Map || rawSeed.length > 8) {
          throw PluginFailure('VIEW_INVALID', '$path.seed 须为不超过 8 项对象');
        }
        for (final entry in rawSeed.entries) {
          final key = entry.key.toString();
          if (!RegExp(r'^[a-z][a-zA-Z0-9]{0,31}$').hasMatch(key)) {
            throw PluginFailure('VIEW_INVALID', '$path.seed 变量名无效');
          }
          seed[key] = _identifier(entry.value, '$path.seed.$key');
        }
      }
      return V2ButtonSpec(
        label: _valueRef(node['label'], '$path.label', required: true)!,
        action: action,
        tone: tone,
        enabled: enabled != false,
        seed: Map.unmodifiable(seed),
        icon: icon,
        enabledField: node['enabledField'] == null
            ? null
            : _identifier(node['enabledField'], '$path.enabledField'),
        disabledField: node['disabledField'] == null
            ? null
            : _identifier(node['disabledField'], '$path.disabledField'),
        loading: rawLoading,
        loadingField: node['loadingField'] == null
            ? null
            : _identifier(node['loadingField'], '$path.loadingField'),
        height: node['height'] == null
            ? null
            : _number(node['height'], '$path.height', min: 32, max: 64),
        tooltip: _optionalTooltip(node['tooltip'], '$path.tooltip'),
      );
    case 'tap':
      _keys(node, const {'type', 'action', 'seed', 'children', 'radius'}, path);
      final action = _identifier(node['action'], '$path.action');
      final seed = <String, String>{};
      final rawSeed = node['seed'];
      if (rawSeed != null) {
        if (rawSeed is! Map || rawSeed.length > 12) {
          throw PluginFailure('VIEW_INVALID', '$path.seed 须为不超过 12 项对象');
        }
        for (final entry in rawSeed.entries) {
          final key = entry.key.toString();
          if (!RegExp(r'^[a-z][a-zA-Z0-9]{0,31}$').hasMatch(key)) {
            throw PluginFailure('VIEW_INVALID', '$path.seed 变量名无效');
          }
          seed[key] = _identifier(entry.value, '$path.seed.$key');
        }
      }
      return V2TapSpec(
        action: action,
        seed: Map.unmodifiable(seed),
        radius: node['radius'] == null
            ? 0
            : _number(node['radius'], '$path.radius', min: 0, max: 32),
        children: List.unmodifiable(
          _v2Children(
            node['children'],
            '$path.children',
            depth,
            count,
            version,
          ),
        ),
      );
    case 'manage':
      _keys(node, const {
        'type',
        'label',
        'title',
        'hint',
        'action',
        'orderField',
        'pinnedField',
        'hiddenField',
        'items',
        'failureText',
      }, path);
      String textField(String key, int max) {
        final value = node[key];
        if (value is! String || value.isEmpty || value.length > max) {
          throw PluginFailure('VIEW_INVALID', '$path.$key 无效');
        }
        return value;
      }
      final rawItems = node['items'];
      if (rawItems is! List || rawItems.isEmpty || rawItems.length > 32) {
        throw PluginFailure('VIEW_INVALID', '$path.items 须为 1..32 项数组');
      }
      final items = <V2ManageItemSpec>[];
      final itemIds = <String>{};
      for (var i = 0; i < rawItems.length; i++) {
        final itemPath = '$path.items[$i]';
        final item = _obj(rawItems[i], itemPath);
        _keys(item, const {'id', 'label'}, itemPath);
        final id = _identifier(item['id'], '$itemPath.id');
        final label = item['label'];
        if (label is! String || label.isEmpty || label.length > 40) {
          throw PluginFailure('VIEW_INVALID', '$itemPath.label 无效');
        }
        if (!itemIds.add(id)) {
          throw PluginFailure('VIEW_INVALID', '$itemPath.id 重复');
        }
        items.add(V2ManageItemSpec(id: id, label: label));
      }
      return V2ManageSpec(
        label: textField('label', 40),
        title: textField('title', 60),
        hint: textField('hint', 120),
        action: _identifier(node['action'], '$path.action'),
        orderField: _identifier(node['orderField'], '$path.orderField'),
        pinnedField: _identifier(node['pinnedField'], '$path.pinnedField'),
        hiddenField: _identifier(node['hiddenField'], '$path.hiddenField'),
        items: List.unmodifiable(items),
        failureText: node['failureText'] == null
            ? null
            : textField('failureText', 80),
      );
    case 'managedSections':
      _keys(node, const {
        'type',
        'orderField',
        'pinnedField',
        'hiddenField',
        'items',
      }, path);
      final rawItems = node['items'];
      if (rawItems is! List || rawItems.isEmpty || rawItems.length > 32) {
        throw PluginFailure('VIEW_INVALID', '$path.items 须为 1..32 项数组');
      }
      final items = <V2ManagedSectionSpec>[];
      final sectionIds = <String>{};
      for (var i = 0; i < rawItems.length; i++) {
        final itemPath = '$path.items[$i]';
        final item = _obj(rawItems[i], itemPath);
        _keys(item, const {'id', 'title', 'icon', 'children'}, itemPath);
        final id = _identifier(item['id'], '$itemPath.id');
        if (!sectionIds.add(id)) {
          throw PluginFailure('VIEW_INVALID', '$itemPath.id 重复');
        }
        final title = item['title'];
        if (title is! String || title.isEmpty || title.length > 40) {
          throw PluginFailure('VIEW_INVALID', '$itemPath.title 无效');
        }
        final icon = item['icon'];
        if (icon is! String || !_v2IconNames.contains(icon)) {
          throw PluginFailure('VIEW_INVALID', '$itemPath.icon 无效');
        }
        items.add(
          V2ManagedSectionSpec(
            id: id,
            title: title,
            icon: icon,
            children: List.unmodifiable(
              _v2Children(
                item['children'],
                '$itemPath.children',
                depth + 1,
                count,
                version,
              ),
            ),
          ),
        );
      }
      return V2ManagedSectionsSpec(
        orderField: _identifier(node['orderField'], '$path.orderField'),
        pinnedField: _identifier(node['pinnedField'], '$path.pinnedField'),
        hiddenField: _identifier(node['hiddenField'], '$path.hiddenField'),
        items: List.unmodifiable(items),
      );
    case 'collection':
      _keys(node, const {
        'type',
        'bind',
        'id',
        'emptyText',
        'hideWhenEmpty',
        'searchHint',
        'titleField',
        'searchFields',
        'groupField',
        'groupCountTemplate',
        'header',
        'filters',
        'sorts',
        'item',
        'localFilterSort',
        'searchAction',
        'searchVar',
        'debounceMs',
        'filterAction',
        'filterVar',
        'filterAllValue',
        'sortAction',
        'sortVar',
        'sortDefaultValue',
        'itemBottomPadding',
        'listPaddingLeft',
        'listPaddingTop',
        'listPaddingRight',
        'listPaddingBottom',
        'sortDefaultLabel',
        'sortInactiveText',
        'sortActivePrefix',
        'sortTooltip',
        'sortShowCheck',
        'sortAccentActive',
        'sortMenuIcon',
        'sortItemHeight',
        'searchHeight',
        'searchRadius',
        'searchTrailing',
        'hideSortMenu',
        'emptyVariants',
      }, path);
      final hideSortMenu = node['hideSortMenu'] ?? false;
      if (hideSortMenu is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.hideSortMenu 须为布尔值');
      }
      final emptyVariants = <V2EmptyVariant>[];
      if (node['emptyVariants'] != null) {
        final rawVariants = node['emptyVariants'];
        if (rawVariants is! List || rawVariants.length > 8) {
          throw PluginFailure(
            'VIEW_INVALID',
            '$path.emptyVariants 须为不超过 8 项的数组',
          );
        }
        for (var i = 0; i < rawVariants.length; i++) {
          final item = _obj(rawVariants[i], '$path.emptyVariants[$i]');
          _keys(item, const {
            'text',
            'var',
            'equals',
            'nonEmpty',
          }, '$path.emptyVariants[$i]');
          final hasVar = item['var'] != null;
          final hasEquals = item.containsKey('equals');
          final nonEmpty = item['nonEmpty'] ?? false;
          if (item['text'] is! String ||
              (item['text'] as String).isEmpty ||
              (item['text'] as String).length > 120 ||
              nonEmpty is! bool ||
              (!hasVar && nonEmpty == false) ||
              (hasVar && hasEquals == nonEmpty) ||
              (hasVar && item['var'] is! String)) {
            throw PluginFailure(
              'VIEW_INVALID',
              '$path.emptyVariants[$i] 条件或文案无效',
            );
          }
          emptyVariants.add(
            V2EmptyVariant(
              text: item['text'] as String,
              varName: hasVar
                  ? _identifier(item['var'], '$path.emptyVariants[$i].var')
                  : null,
              equals: item['equals'],
              nonEmpty: nonEmpty,
            ),
          );
        }
      }
      final bind = node['bind'];
      if (bind is! String ||
          !RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,31}$').hasMatch(bind)) {
        throw PluginFailure('VIEW_INVALID', '$path.bind 无效');
      }
      final emptyText = node['emptyText'];
      if (emptyText is! String || emptyText.isEmpty || emptyText.length > 120) {
        throw PluginFailure('VIEW_INVALID', '$path.emptyText 无效');
      }
      final hideWhenEmpty = node['hideWhenEmpty'] ?? false;
      if (hideWhenEmpty is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.hideWhenEmpty 须为布尔值');
      }
      final rawId = node['id'];
      final cid = rawId == null ? '' : _identifier(rawId, '$path.id');
      final rawHint = node['searchHint'];
      if (rawHint != null && (rawHint is! String || rawHint.length > 40)) {
        throw PluginFailure('VIEW_INVALID', '$path.searchHint 无效');
      }
      final titleField = node['titleField'] ?? 'courseName';
      if (titleField is! String ||
          !RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,31}$').hasMatch(titleField)) {
        throw PluginFailure('VIEW_INVALID', '$path.titleField 无效');
      }
      final searchFields = <String>[];
      final rawSearchFields = node['searchFields'];
      if (rawSearchFields != null) {
        if (rawSearchFields is! List ||
            rawSearchFields.isEmpty ||
            rawSearchFields.length > 8) {
          throw PluginFailure('VIEW_INVALID', '$path.searchFields 须为 1..8 项数组');
        }
        for (var i = 0; i < rawSearchFields.length; i++) {
          searchFields.add(
            _identifier(rawSearchFields[i], '$path.searchFields[$i]'),
          );
        }
      }
      String? groupField;
      if (node['groupField'] != null) {
        groupField = _identifier(node['groupField'], '$path.groupField');
      }
      final groupCountTemplate = node['groupCountTemplate'] == null
          ? const ValueRef.template('{{count}} 个')
          : _valueRef(
              node['groupCountTemplate'],
              '$path.groupCountTemplate',
              required: true,
            )!;
      final header = node['header'] == null
          ? const <ViewNode>[]
          : List<ViewNode>.unmodifiable(
              _v2Children(
                node['header'],
                '$path.header',
                depth,
                count,
                version,
              ),
            );
      final filters = <V2CollectionFilter>[];
      final rawFilters = node['filters'];
      if (rawFilters != null) {
        if (rawFilters is! List || rawFilters.length > 8) {
          throw PluginFailure('VIEW_INVALID', '$path.filters 须为不超过 8 项数组');
        }
        for (var i = 0; i < rawFilters.length; i++) {
          final f = _obj(rawFilters[i], '$path.filters[$i]');
          _keys(f, const {'label', 'field', 'value'}, '$path.filters[$i]');
          final label = f['label'];
          final field = f['field'];
          final value = f['value'];
          if (label is! String ||
              label.isEmpty ||
              label.length > 16 ||
              field is! String ||
              !RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,31}$').hasMatch(field) ||
              (value is! String && value is! num && value is! bool)) {
            throw PluginFailure('VIEW_INVALID', '$path.filters[$i] 无效');
          }
          filters.add(
            V2CollectionFilter(
              label: label,
              field: field,
              value: value as Object,
            ),
          );
        }
      }
      final sorts = <V2CollectionSort>[];
      final rawSorts = node['sorts'];
      if (rawSorts != null) {
        if (rawSorts is! List || rawSorts.length > 8) {
          throw PluginFailure('VIEW_INVALID', '$path.sorts 须为不超过 8 项数组');
        }
        for (var i = 0; i < rawSorts.length; i++) {
          final s = _obj(rawSorts[i], '$path.sorts[$i]');
          _keys(s, const {
            'label',
            'field',
            'numeric',
            'descending',
            'value',
          }, '$path.sorts[$i]');
          final label = s['label'];
          final field = s['field'];
          if (label is! String ||
              label.isEmpty ||
              label.length > 16 ||
              field is! String ||
              !RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,31}$').hasMatch(field)) {
            throw PluginFailure('VIEW_INVALID', '$path.sorts[$i] 无效');
          }
          final numeric = s['numeric'] ?? false;
          final descending = s['descending'] ?? false;
          if (numeric is! bool || descending is! bool) {
            throw PluginFailure('VIEW_INVALID', '$path.sorts[$i] 无效');
          }
          final sortValue = s['value'];
          if (sortValue != null && sortValue is! String) {
            throw PluginFailure('VIEW_INVALID', '$path.sorts[$i].value 须为文本');
          }
          sorts.add(
            V2CollectionSort(
              label: label,
              field: field,
              numeric: numeric,
              descending: descending,
              value: sortValue as String?,
            ),
          );
        }
      }
      final localFilterSort = node['localFilterSort'] ?? true;
      if (localFilterSort is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.localFilterSort 须为布尔值');
      }
      final rawDebounce = node['debounceMs'] ?? 0;
      if (rawDebounce is! int || rawDebounce < 0 || rawDebounce > 2000) {
        throw PluginFailure('VIEW_INVALID', '$path.debounceMs 须为 0..2000 的整数');
      }
      final filterAllValue = node['filterAllValue'] ?? '全部';
      if (filterAllValue is! String &&
          filterAllValue is! num &&
          filterAllValue is! bool) {
        throw PluginFailure('VIEW_INVALID', '$path.filterAllValue 无效');
      }
      final sortDefaultValue = node['sortDefaultValue'] ?? '';
      if (sortDefaultValue is! String || sortDefaultValue.length > 32) {
        throw PluginFailure('VIEW_INVALID', '$path.sortDefaultValue 无效');
      }
      final sortDefaultLabel = _textOr(
        node['sortDefaultLabel'],
        '默认顺序',
        '$path.sortDefaultLabel',
      );
      final sortInactiveText = node['sortInactiveText'] == null
          ? null
          : _textOr(node['sortInactiveText'], '', '$path.sortInactiveText');
      final sortActivePrefix = _textOr(
        node['sortActivePrefix'],
        '排序：',
        '$path.sortActivePrefix',
      );
      final sortTooltip = node['sortTooltip'] == null
          ? null
          : _textOr(node['sortTooltip'], '', '$path.sortTooltip');
      final sortMenuIcon = _textOr(
        node['sortMenuIcon'],
        'sort',
        '$path.sortMenuIcon',
      );
      if (!const {'sort', 'swapVert'}.contains(sortMenuIcon)) {
        throw PluginFailure(
          'VIEW_INVALID',
          '$path.sortMenuIcon 仅支持 sort 或 swapVert',
        );
      }
      for (final flag in ['sortShowCheck', 'sortAccentActive']) {
        if (node[flag] != null && node[flag] is! bool) {
          throw PluginFailure('VIEW_INVALID', '$path.$flag 须为布尔值');
        }
      }
      double listPadding(String key, double fallback) => node[key] == null
          ? fallback
          : _number(node[key], '$path.$key', min: 0, max: 96);
      return V2CollectionSpec(
        bind: bind,
        emptyText: emptyText,
        hideWhenEmpty: hideWhenEmpty,
        id: cid,
        searchHint: rawHint as String?,
        titleField: titleField,
        searchFields: List.unmodifiable(searchFields),
        groupField: groupField,
        groupCountTemplate: groupCountTemplate,
        header: header,
        filters: List.unmodifiable(filters),
        sorts: List.unmodifiable(sorts),
        localFilterSort: localFilterSort,
        searchAction: node['searchAction'] == null
            ? ''
            : _identifier(node['searchAction'], '$path.searchAction'),
        searchVar: node['searchVar'] == null
            ? 'query'
            : _variableRef(node['searchVar'], '$path.searchVar'),
        debounceMs: rawDebounce,
        filterAction: node['filterAction'] == null
            ? ''
            : _identifier(node['filterAction'], '$path.filterAction'),
        filterVar: node['filterVar'] == null
            ? ''
            : _variableRef(node['filterVar'], '$path.filterVar'),
        filterAllValue: filterAllValue,
        sortAction: node['sortAction'] == null
            ? ''
            : _identifier(node['sortAction'], '$path.sortAction'),
        sortVar: node['sortVar'] == null
            ? ''
            : _variableRef(node['sortVar'], '$path.sortVar'),
        sortDefaultValue: sortDefaultValue,
        itemBottomPadding: node['itemBottomPadding'] == null
            ? 10
            : _number(
                node['itemBottomPadding'],
                '$path.itemBottomPadding',
                min: 0,
                max: 64,
              ),
        listPaddingLeft: listPadding('listPaddingLeft', 0),
        listPaddingTop: listPadding('listPaddingTop', 0),
        listPaddingRight: listPadding('listPaddingRight', 0),
        listPaddingBottom: listPadding('listPaddingBottom', 0),
        sortDefaultLabel: sortDefaultLabel,
        sortInactiveText: sortInactiveText,
        sortActivePrefix: sortActivePrefix,
        sortTooltip: sortTooltip,
        sortShowCheck: node['sortShowCheck'] as bool? ?? false,
        sortAccentActive: node['sortAccentActive'] as bool? ?? false,
        sortMenuIcon: sortMenuIcon,
        sortItemHeight: node['sortItemHeight'] == null
            ? null
            : _number(
                node['sortItemHeight'],
                '$path.sortItemHeight',
                min: 32,
                max: 64,
              ),
        searchHeight: node['searchHeight'] == null
            ? 38
            : _number(
                node['searchHeight'],
                '$path.searchHeight',
                min: 0,
                max: 80,
              ),
        searchRadius: node['searchRadius'] == null
            ? null
            : _number(
                node['searchRadius'],
                '$path.searchRadius',
                min: 0,
                max: 32,
              ),
        searchTrailing: node['searchTrailing'] == null
            ? const <ViewNode>[]
            : List<ViewNode>.unmodifiable(
                _v2Children(
                  node['searchTrailing'],
                  '$path.searchTrailing',
                  depth,
                  count,
                  version,
                ),
              ),
        hideSortMenu: hideSortMenu,
        emptyVariants: List.unmodifiable(emptyVariants),
        item: _parseV2Node(
          _obj(node['item'], '$path.item'),
          '$path.item',
          depth + 1,
          count,
          '2',
        ),
      );
    case 'when':
      _keys(node, const {
        'type',
        'segment',
        'equals',
        'children',
        'var',
        'varEquals',
        'varNotEquals',
        'toggle',
      }, path);
      final rawVar = node['var'];
      final rawToggle = node['toggle'];
      String? varName;
      Object? varEquals;
      Object? varNotEquals;
      String? toggleId;
      var toggleEquals = true;
      var segment = '';
      var equals = 0;
      if (rawToggle != null) {
        toggleId = _identifier(rawToggle, '$path.toggle');
        final rawEquals = node['equals'];
        if (rawEquals != null && rawEquals is! bool) {
          throw PluginFailure('VIEW_INVALID', '$path.equals 须为布尔值');
        }
        toggleEquals = rawEquals != false;
      } else if (rawVar != null) {
        varName = _identifier(rawVar, '$path.var');
        final expected = node['varEquals'];
        final notExpected = node['varNotEquals'];
        if (expected != null && notExpected != null) {
          throw PluginFailure(
            'VIEW_INVALID',
            '$path 的 varEquals 与 varNotEquals 只能取一个',
          );
        }
        final target = expected ?? notExpected;
        if (target is! String && target is! num && target is! bool) {
          throw PluginFailure(
            'VIEW_INVALID',
            '$path 须提供文本、数字或布尔值的 varEquals 或 varNotEquals',
          );
        }
        if (expected != null) {
          varEquals = expected;
        } else {
          varNotEquals = target;
        }
      } else {
        segment = _identifier(node['segment'], '$path.segment');
        final rawEquals = node['equals'];
        if (rawEquals is! int || rawEquals < 0 || rawEquals > 7) {
          throw PluginFailure('VIEW_INVALID', '$path.equals 无效');
        }
        equals = rawEquals;
      }
      final rawChildren = node['children'];
      if (rawChildren is! List ||
          rawChildren.isEmpty ||
          rawChildren.length > 64) {
        throw PluginFailure('VIEW_INVALID', '$path.children 须为 1..64 项数组');
      }
      final children = <ViewNode>[];
      for (var i = 0; i < rawChildren.length; i++) {
        children.add(
          _parseV2Node(
            _obj(rawChildren[i], '$path.children[$i]'),
            '$path.children[$i]',
            depth + 1,
            count,
            '2',
          ),
        );
      }
      return V2WhenSpec(
        segment: segment,
        equals: equals,
        varName: varName,
        varEquals: varEquals,
        varNotEquals: varNotEquals,
        toggleId: toggleId,
        toggleEquals: toggleEquals,
        children: List.unmodifiable(children),
      );
    default:
      throw PluginFailure('VIEW_TYPE_UNSUPPORTED', '未知视图节点：$type');
  }
}

/// v2 集合：对绑定列表做本地搜索、字段筛选与排序，再逐行渲染 item 模板。
class V2CollectionSpec extends ViewNode {
  const V2CollectionSpec({
    required this.bind,
    required this.emptyText,
    required this.item,
    this.hideWhenEmpty = false,
    this.id = '',
    this.searchHint,
    this.titleField = 'courseName',
    this.searchFields = const [],
    this.groupField,
    this.groupCountTemplate,
    this.header = const [],
    this.filters = const [],
    this.sorts = const [],
    this.localFilterSort = true,
    this.searchAction = '',
    this.searchVar = 'query',
    this.debounceMs = 0,
    this.filterAction = '',
    this.filterVar = '',
    this.filterAllValue = '全部',
    this.sortAction = '',
    this.sortVar = '',
    this.sortDefaultValue = '',
    this.itemBottomPadding = 10,
    this.listPaddingLeft = 0,
    this.listPaddingTop = 0,
    this.listPaddingRight = 0,
    this.listPaddingBottom = 0,
    this.sortDefaultLabel = '默认顺序',
    this.sortInactiveText,
    this.sortActivePrefix = '排序：',
    this.sortTooltip,
    this.sortShowCheck = false,
    this.sortAccentActive = false,
    this.sortMenuIcon = 'sort',
    this.sortItemHeight,
    this.searchHeight = 38,
    this.searchRadius,
    this.searchTrailing = const [],
    this.hideSortMenu = false,
    this.emptyVariants = const [],
  });
  final String bind;
  final String emptyText;
  final bool hideWhenEmpty;
  final String id;
  final String? searchHint;
  final String titleField;
  final List<String> searchFields;
  final String? groupField;
  final ValueRef? groupCountTemplate;
  final List<ViewNode> header;
  final List<V2CollectionFilter> filters;
  final List<V2CollectionSort> sorts;
  final bool localFilterSort;
  final String searchAction;
  final String searchVar;
  final int debounceMs;
  final String filterAction;
  final String filterVar;
  final Object filterAllValue;
  final String sortAction;
  final String sortVar;
  final String sortDefaultValue;
  final double itemBottomPadding;
  final double listPaddingLeft;
  final double listPaddingTop;
  final double listPaddingRight;
  final double listPaddingBottom;
  final String sortDefaultLabel;
  final String? sortInactiveText;
  final String sortActivePrefix;
  final String? sortTooltip;
  final bool sortShowCheck;
  final bool sortAccentActive;
  final String sortMenuIcon;
  final double? sortItemHeight;
  final double searchHeight;

  /// 搜索框圆角；null 表示未声明，渲染期回落宿主 G20。
  ///
  /// 与 `panel.radius` 同一口径：解析期校验 0..32，渲染期再按
  /// 「上限 G20、下限 0」钳制，声明 22/30 收敛到 20 而不是解析失败。
  final double? searchRadius;
  final List<ViewNode> searchTrailing;
  final bool hideSortMenu;
  final List<V2EmptyVariant> emptyVariants;
  final ViewNode item;
}

class V2EmptyVariant {
  const V2EmptyVariant({
    required this.text,
    this.varName,
    this.equals,
    this.nonEmpty = false,
  });
  final String text;
  final String? varName;
  final Object? equals;
  final bool nonEmpty;
}

class V2CollectionFilter {
  const V2CollectionFilter({
    required this.label,
    required this.field,
    required this.value,
  });
  final String label;
  final String field;
  final Object value;
}

class V2CollectionSort {
  const V2CollectionSort({
    required this.label,
    required this.field,
    this.numeric = false,
    this.descending = false,
    this.value,
  });
  final String label;
  final String field;
  final bool numeric;
  final bool descending;
  final String? value;
}

class V2WhenSpec extends ViewNode {
  const V2WhenSpec({
    this.segment = '',
    this.equals = 0,
    this.varName,
    this.varEquals,
    this.varNotEquals,
    this.toggleId,
    this.toggleEquals = true,
    required this.children,
  });
  final String segment;
  final int equals;
  final String? varName;
  final Object? varEquals;
  final Object? varNotEquals;
  final String? toggleId;
  final bool toggleEquals;
  final List<ViewNode> children;
}

/// `ViewNode` 是 sealed 类型：容器节点各自持有子节点。解析期与渲染期的树遍历
/// （表单面板扫描、分段下拉动作解析）都走这里；新增容器节点时必须补一条，
/// 否则嵌在该容器里的节点会被漏掉。
List<ViewNode> v2ContainedNodes(ViewNode node) => switch (node) {
  V2ColumnSpec(:final children) => children,
  V2RowSpec(:final children) => children,
  V2PanelSpec(:final children) => children,
  V2PaddingSpec(:final children) => children,
  V2DialogSpec(:final children) => children,
  V2SheetSpec(:final children) => children,
  V2TapSpec(:final children) => children,
  V2WrapSpec(:final children) => children,
  V2WhenSpec(:final children) => children,
  V2CollapsibleSpec(:final children, :final trailing) => [
    ...children,
    ...trailing,
  ],
  V2CollectionSpec(:final header, :final searchTrailing, :final item) => [
    ...header,
    ...searchTrailing,
    item,
  ],
  V2GroupedCollectionSpec(:final item) => [item],
  _ => const <ViewNode>[],
};
