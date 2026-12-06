/// 主题设置二级页。
///
/// 从设置页推入，提供 MD3 主题风格选择与全局自定义种子色。
/// 做成二级页而不是塞进设置列表，是因为这里控件多
///（10 套预设 + 色相/明度/饱和度三根滑杆），
/// 和「数据源」一样属于需要独立空间的配置。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/vault.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/glass.dart';

/// 打开主题设置页。
Future<void> showThemePage(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const ThemePage()),
  );
}

class ThemePage extends StatelessWidget {
  const ThemePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 读 Theme 而不是静态字段：主题切换时 Flutter 会自动重建，
      // 且不影响 Navigator 的路由栈。
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('主题'),
        titleTextStyle: AppTheme.titleLarge.copyWith(fontSize: 19),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: const _ThemeBody(),
    );
  }
}

class _ThemeBody extends StatefulWidget {
  const _ThemeBody();

  @override
  State<_ThemeBody> createState() => _ThemeBodyState();
}

class _ThemeBodyState extends State<_ThemeBody> {
  // 自定义颜色的 HSL 分量。用 HSL 而不是 RGB，
  // 因为 MD3 的种子色本质就是「色相 + 色度」，调色相最直观。
  late double _hue;
  late double _saturation;
  late double _lightness;

  // 高级参数
  double _chromaScale = 1.0;
  double _neutralChroma = 0.06;
  double _darkBias = 0.0;

  /// 正在编辑的样式名（null = 新样式）。
  String? _editingName;
  String? _editingId;

  @override
  void initState() {
    super.initState();
    final seed = context.read<AppState>().customSeedColorValue ??
        context.read<AppState>().md3Theme.seed;
    final hsl = HSLColor.fromColor(seed);
    _hue = hsl.hue;
    _saturation = hsl.saturation;
    _lightness = hsl.lightness;
  }

  Color get _seed =>
      HSLColor.fromAHSL(1.0, _hue, _saturation, _lightness).toColor();

  /// 临时预览：直接把当前参数推给全局，不保存。
  ///
  /// 关键是最后那句 refreshTheme()：
  /// AppTheme 的颜色是静态字段，只有 main.dart 的 Consumer 重建时
  /// 才会重新执行 AppTheme.apply()。setState 只重建本页，不会触发
  /// 上层 Consumer——所以之前点「预览」看不到任何变化。
  void _preview() {
    activeCustomTheme = CustomThemeStyle(
      id: '__preview__',
      name: '预览',
      seed: _seed.toARGB32(),
      neutralChroma: _neutralChroma,
      primaryChromaScale: _chromaScale,
      darkBias: _darkBias,
    );
    setState(() {});
    context.read<AppState>().refreshTheme();
  }

  /// 保存成一套样式。
  Future<void> _save() async {
    final name = _editingName ?? '自定义 ${DateTime.now().month}/${DateTime.now().day}';
    final style = CustomThemeStyle(
      id: _editingId ?? 'ct-${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      seed: _seed.toARGB32(),
      neutralChroma: _neutralChroma,
      primaryChromaScale: _chromaScale,
      darkBias: _darkBias,
    );
    await context.read<AppState>().saveCustomTheme(style);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('已保存「$name」')));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final hasCustom = state.customSeedColorValue != null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        const _SectionLabel('明暗模式'),
        _Card(
          children: [
            for (final m in const [
              (key: 'light', label: '浅色', icon: Icons.light_mode_outlined),
              (key: 'dark', label: '深色', icon: Icons.dark_mode_outlined),
              (key: 'system', label: '跟随系统', icon: Icons.brightness_auto_outlined),
            ])
              _ModeTile(
                label: m.label,
                icon: m.icon,
                selected: state.themeMode == m.key,
                onTap: () => state.setThemeMode(m.key),
              ),
          ],
        ),

        const SizedBox(height: 20),
        const _SectionLabel('主题风格'),
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 10),
          child: Text(
            '按 Material Design 3 规范，从一颗种子色推导整套配色。',
            style: AppTheme.caption.copyWith(
              fontSize: 10.5,
              height: 1.6,
              color: AppTheme.textTertiary,
            ),
          ),
        ),
        // 预设主题网格
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            // 4 列、横向长条：色卡只是「选一个」，不需要那么大的点击面积。
            // 之前 3 列接近正方形，一屏只放得下 9 个，翻起来累。
            crossAxisCount: 4,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.55,
          ),
          itemCount: Md3Theme.values.length,
          itemBuilder: (context, i) {
            final t = Md3Theme.values[i];
            return _ThemeSwatch(
              theme: t,
              selected: !hasCustom && state.md3Theme == t,
              onTap: () => state.setMd3Theme(t),
            );
          },
        ),

        const SizedBox(height: 22),
        const _SectionLabel('自定义样式'),
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 10),
          child: Text(
            '调好参数后保存成一套样式，可以存多套随时切换。',
            style: AppTheme.caption.copyWith(
              fontSize: 10.5,
              height: 1.6,
              color: AppTheme.textTertiary,
            ),
          ),
        ),

        // 已保存的样式列表
        if (state.customThemes.isNotEmpty) ...[
          _Card(
            children: [
              for (var i = 0; i < state.customThemes.length; i++) ...[
                if (i > 0) Divider(
                  height: 1,
                  thickness: 0.5,
                  indent: 15,
                  endIndent: 15,
                  color: AppTheme.outline,
                ),
                _SavedThemeRow(
                  style: state.customThemes[i],
                  selected: state.currentCustomTheme?.id ==
                      state.customThemes[i].id,
                  onTap: () => state.selectCustomTheme(state.customThemes[i]),
                  onDelete: () =>
                      state.deleteCustomTheme(state.customThemes[i].id),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
        ],

        _Card(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: _seed,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: AppTheme.outline),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          _editingName ?? '新样式',
                          style: AppTheme.body.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _save,
                        child: const Text('保存', style: TextStyle(fontSize: 12.5)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _HslSlider(
                    label: '色相',
                    value: _hue,
                    max: 360,
                    display: '${_hue.toStringAsFixed(0)}°',
                    gradient: const [
                      Color(0xFFFF0000),
                      Color(0xFFFFFF00),
                      Color(0xFF00FF00),
                      Color(0xFF00FFFF),
                      Color(0xFF0000FF),
                      Color(0xFFFF00FF),
                      Color(0xFFFF0000),
                    ],
                    onChanged: (v) => setState(() => _hue = v),
                  ),
                  _HslSlider(
                    label: '饱和度',
                    value: _saturation,
                    max: 1,
                    display: '${(_saturation * 100).toStringAsFixed(0)}%',
                    gradient: [
                      HSLColor.fromAHSL(1, _hue, 0, _lightness).toColor(),
                      HSLColor.fromAHSL(1, _hue, 1, _lightness).toColor(),
                    ],
                    onChanged: (v) => setState(() => _saturation = v),
                  ),
                  _HslSlider(
                    label: '明度',
                    value: _lightness,
                    max: 1,
                    display: '${(_lightness * 100).toStringAsFixed(0)}%',
                    gradient: [
                      HSLColor.fromAHSL(1, _hue, _saturation, 0.1).toColor(),
                      HSLColor.fromAHSL(1, _hue, _saturation, 0.5).toColor(),
                      HSLColor.fromAHSL(1, _hue, _saturation, 0.9).toColor(),
                    ],
                    onChanged: (v) => setState(() => _lightness = v),
                  ),

                  const SizedBox(height: 6),
                  const Divider(height: 20),

                  // 高级参数
                  _HslSlider(
                    label: '强调色强度',
                    value: _chromaScale,
                    max: 1.6,
                    display: '${(_chromaScale * 100).toStringAsFixed(0)}%',
                    gradient: [
                      HSLColor.fromAHSL(1, _hue, 0.15, 0.5).toColor(),
                      HSLColor.fromAHSL(1, _hue, 1, 0.5).toColor(),
                    ],
                    onChanged: (v) => setState(() => _chromaScale = v),
                  ),
                  _HslSlider(
                    label: '背景着色',
                    value: _neutralChroma,
                    max: 0.16,
                    display: '${(_neutralChroma * 100).toStringAsFixed(0)}%',
                    gradient: [
                      HSLColor.fromAHSL(1, _hue, 0, 0.96).toColor(),
                      HSLColor.fromAHSL(1, _hue, 0.16, 0.96).toColor(),
                    ],
                    onChanged: (v) => setState(() => _neutralChroma = v),
                  ),
                  _HslSlider(
                    label: '整体明暗',
                    value: _darkBias + 0.1,
                    max: 0.2,
                    display: _darkBias == 0
                        ? '默认'
                        : (_darkBias < 0 ? '偏亮' : '偏暗'),
                    gradient: const [
                      Color(0xFFFFFFFF),
                      Color(0xFF808080),
                      Color(0xFF000000),
                    ],
                    onChanged: (v) => setState(() => _darkBias = v - 0.1),
                  ),

                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _preview,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 42),
                          ),
                          child: const Text('预览'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          onPressed: _save,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 42),
                          ),
                          child: const Text('保存样式'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
              ),
            ),
          ],
        ),

        // ── 玻璃质感 ──
        const SizedBox(height: 22),
        const _SectionLabel('玻璃质感'),
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 10),
          child: Text(
            '底栏与弹窗的毛玻璃材质。边缘高光模拟玻璃厚度，'
            '桌面端自动降级为半透明。',
            style: AppTheme.caption.copyWith(
              fontSize: 10.5,
              height: 1.6,
              color: AppTheme.textTertiary,
            ),
          ),
        ),
        // 实时预览：在渐变背景上放一块玻璃，直接看效果
        if (state.glassEffect) ...[
          const _GlassPreview(),
          const SizedBox(height: 12),
        ],
        _Card(children: [
          _Switch(
            icon: Icons.blur_on_rounded,
            title: '液态玻璃',
            desc: '底栏与弹窗使用毛玻璃背景',
            value: state.glassEffect,
            onChanged: (v) => state.updateInteraction(glassEffect: v),
          ),
          if (state.glassEffect) ...[
            Divider(
                height: 1,
                thickness: 0.5,
                indent: 48,
                endIndent: 16,
                color: AppTheme.outline),
            _Slider(
              icon: Icons.blur_linear_rounded,
              title: '模糊强度',
              desc: '数值越大越朦胧',
              value: state.glassBlur,
              min: 4,
              max: 40,
              divisions: 18,
              display: state.glassBlur.toStringAsFixed(0),
              onChanged: (v) => state.updateInteraction(glassBlur: v),
            ),
            Divider(
                height: 1,
                thickness: 0.5,
                indent: 48,
                endIndent: 16,
                color: AppTheme.outline),
            _Slider(
              icon: Icons.opacity_rounded,
              title: '玻璃透明度',
              desc: '越低越透',
              value: state.glassOpacity,
              min: 0.3,
              max: 1.0,
              divisions: 14,
              display: '${(state.glassOpacity * 100).toStringAsFixed(0)}%',
              onChanged: (v) => state.updateInteraction(glassOpacity: v),
            ),
          ],
        ]),

        const SizedBox(height: 20),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        text,
        style: AppTheme.caption.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
          color: AppTheme.textTertiary,
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(children: children),
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
        child: Row(
          children: [
            Icon(icon, size: 19, color: AppTheme.textSecondary),
            const SizedBox(width: 13),
            Expanded(
              child: Text(label, style: AppTheme.body.copyWith(fontSize: 14)),
            ),
            if (selected)
              Icon(Icons.check_rounded, size: 19, color: AppTheme.accent),
          ],
        ),
      ),
    );
  }
}

/// 一个主题色卡：显示该种子色推导出的三色预览。
class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({
    required this.theme,
    required this.selected,
    required this.onTap,
  });

  final Md3Theme theme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark;
    final s = Md3Scheme.fromSeed(theme.seed, dark: dark);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: s.surfaceContainer,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: selected ? s.primary : AppTheme.outline,
            width: selected ? 2 : 1,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // 三色条：primary / container / surface
            Row(
              children: [
                _dot(s.primary),
                const SizedBox(width: 3),
                _dot(s.primaryContainer),
                const SizedBox(width: 3),
                _dot(s.surfaceVariant),
              ],
            ),
            const SizedBox(height: 5),
            Row(
              children: [
                Expanded(
                  child: Text(
                    theme.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      height: 1.2,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                      color: s.onSurface,
                    ),
                  ),
                ),
                if (selected)
                  Icon(Icons.check_circle_rounded, size: 11, color: s.primary),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _dot(Color c) => Container(
        width: 13,
        height: 13,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      );
}

/// 带渐变底条的滑杆，直观显示当前调的是哪一段。
class _HslSlider extends StatelessWidget {
  const _HslSlider({
    required this.label,
    required this.value,
    required this.max,
    required this.display,
    required this.gradient,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double max;
  final String display;
  final List<Color> gradient;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: AppTheme.caption.copyWith(fontSize: 11.5)),
            const Spacer(),
            Text(
              display,
              style: AppTheme.caption.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.accent,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Stack(
          alignment: Alignment.center,
          children: [
            // 渐变底条
            Container(
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: LinearGradient(colors: gradient),
              ),
            ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 6,
                activeTrackColor: Colors.transparent,
                inactiveTrackColor: Colors.transparent,
                thumbColor: Colors.white,
                overlayShape: SliderComponentShape.noOverlay,
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 8,
                  elevation: 2,
                ),
              ),
              child: Slider(
                value: value.clamp(0, max),
                max: max,
                onChanged: onChanged,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 已保存的自定义样式行。
class _SavedThemeRow extends StatelessWidget {
  const _SavedThemeRow({
    required this.style,
    required this.selected,
    required this.onTap,
    required this.onDelete,
  });

  final CustomThemeStyle style;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final s = Md3Scheme.fromSeed(
      Color(style.seed),
      dark: AppTheme.isDark,
      neutralChroma: style.neutralChroma,
      primaryChromaScale: style.primaryChromaScale,
      darkBias: style.darkBias,
    );

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 11, 8, 11),
        child: Row(
          children: [
            // 三色预览
            Row(
              children: [
                _dot(s.primary),
                const SizedBox(width: 3),
                _dot(s.primaryContainer),
                const SizedBox(width: 3),
                _dot(s.surfaceVariant),
              ],
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                style.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.body.copyWith(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (selected)
              Icon(Icons.check_rounded, size: 17, color: AppTheme.accent),
            IconButton(
              icon: Icon(Icons.close_rounded,
                  size: 16, color: AppTheme.textTertiary),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }

  Widget _dot(Color c) => Container(
        width: 11,
        height: 11,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      );
}

/// 开关行（与交互页同款样式）。
class _Switch extends StatelessWidget {
  const _Switch({
    required this.icon,
    required this.title,
    required this.desc,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String desc;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
      child: Row(
        children: [
          Icon(icon, size: 19, color: AppTheme.textSecondary),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTheme.body.copyWith(fontSize: 14)),
                const SizedBox(height: 3),
                Text(
                  desc,
                  style: AppTheme.caption.copyWith(
                    fontSize: 10.5,
                    height: 1.5,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// 滑杆行。
class _Slider extends StatelessWidget {
  const _Slider({
    required this.icon,
    required this.title,
    required this.desc,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.display,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String desc;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String display;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 19, color: AppTheme.textSecondary),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTheme.body.copyWith(fontSize: 14)),
                    const SizedBox(height: 3),
                    Text(
                      desc,
                      style: AppTheme.caption.copyWith(
                        fontSize: 10.5,
                        height: 1.5,
                        color: AppTheme.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                display,
                style: AppTheme.caption.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.accent,
                ),
              ),
            ],
          ),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

/// 玻璃效果预览。
///
/// 用彩色圆点做背景，上面盖一块玻璃——能直观看出模糊强度和透明度。
class _GlassPreview extends StatelessWidget {
  const _GlassPreview();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: 96,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 背景：几个彩色圆点，用来体现模糊
            DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainer,
              ),
              child: CustomPaint(painter: _DotBgPainter()),
            ),
            // 玻璃层
            Positioned(
              left: 14,
              right: 14,
              top: 14,
              bottom: 14,
              child: GlassContainer(
                enabled: true,
                blur: state.glassBlur,
                opacity: state.glassOpacity,
                borderRadius: BorderRadius.circular(12),
                child: Center(
                  child: Text(
                    '玻璃预览',
                    style: AppTheme.caption.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DotBgPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final dots = [
      (0.15, 0.3, 22.0, AppTheme.accent),
      (0.42, 0.72, 18.0, AppTheme.success),
      (0.68, 0.28, 24.0, AppTheme.warning),
      (0.88, 0.66, 16.0, AppTheme.danger),
    ];
    for (final (dx, dy, r, c) in dots) {
      canvas.drawCircle(
        Offset(size.width * dx, size.height * dy),
        r,
        Paint()..color = c.withValues(alpha: 0.75),
      );
    }
  }

  @override
  bool shouldRepaint(_DotBgPainter old) => false;
}
