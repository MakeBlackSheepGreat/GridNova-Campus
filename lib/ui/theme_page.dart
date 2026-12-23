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
import 'widgets/glass.dart';
import 'state/app_state.dart';
import '../plugins/app_plugins.dart';
import 'theme.dart';
import 'widgets/settings_kit.dart';

part 'theme_page_widgets.dart';

/// 打开主题设置页。
Future<void> showThemePage(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const ThemePage()));
}

class ThemePage extends StatelessWidget {
  const ThemePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 读 Theme 而不是静态字段：主题切换时 Flutter 会自动重建，
      // 且不影响 Navigator 的路由栈。
      backgroundColor: AppTheme.isDark
          ? _kThemeBackdropDark.first
          : _kThemeBackdropLight.first,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('主题'),
        centerTitle: true,
        titleTextStyle: AppTheme.titleLarge.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: const SafeArea(child: _ThemeBody()),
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
  late final ScrollController _scrollController;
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
    _scrollController = ScrollController();
    appPlugins.addListener(_onPluginsChanged);
    final seed =
        context.read<AppState>().customSeedColorValue ??
        context.read<AppState>().md3Theme.seed;
    final hsl = HSLColor.fromColor(seed);
    _hue = hsl.hue;
    _saturation = hsl.saturation;
    _lightness = hsl.lightness;
  }

  void _onPluginsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    appPlugins.removeListener(_onPluginsChanged);
    _scrollController.dispose();
    super.dispose();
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
    final name =
        _editingName ?? '自定义 ${DateTime.now().month}/${DateTime.now().day}';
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
    final customSelected =
        state.customSeedColorValue != null || state.currentCustomTheme != null;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final glassEnabled = appPlugins.isEnabled('appearance.glass');
    final fontScaleEnabled = appPlugins.isEnabled('appearance.fontScale');
    final themes = <Md3Theme>[
      ...Md3Theme.featured,
      if (!Md3Theme.featured.contains(state.md3Theme)) state.md3Theme,
    ];

    void openCustomEditor() {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark ? _kThemeBackdropDark : _kThemeBackdropLight,
        ),
      ),
      child: ListView(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
        children: [
          const _SectionLabel('明暗'),
          _Card(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
                child: Row(
                  children: [
                    for (final m in const [
                      (key: 'light', label: '浅色'),
                      (key: 'dark', label: '深色'),
                      (key: 'system', label: '跟随系统'),
                    ])
                      _ModePreviewCard(
                        mode: m.key,
                        label: m.label,
                        selected: state.themeMode == m.key,
                        onTap: () => state.setThemeMode(m.key),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const _SectionLabel('配色'),
          _Card(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 18, 8, 12),
                child: _PaletteChooser(
                  themes: themes,
                  selected: state.md3Theme,
                  customSelected: customSelected,
                  onSelect: (theme) => state.setMd3Theme(theme),
                  onCustom: openCustomEditor,
                ),
              ),
            ],
          ),
          if (glassEnabled || fontScaleEnabled) ...[
            const _SectionLabel('玻璃与字号'),
            _Card(
              children: [
                if (glassEnabled) _GlassControls(state: state),
                if (glassEnabled && fontScaleEnabled)
                  Divider(
                    height: 1,
                    indent: 18,
                    endIndent: 18,
                    color: AppTheme.outline.withValues(alpha: 0.5),
                  ),
                if (fontScaleEnabled)
                  SettingsFontScaleRow(
                    value: state.fontScale,
                    onChanged: (value) =>
                        state.updateAppearance(fontScale: value),
                  ),
              ],
            ),
          ],
          if (glassEnabled)
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 10, 8, 0),
              child: Text(
                '玻璃效果依赖设备实时模糊能力，低端机上可能掉帧；桌面端自动降级为半透明。',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.55,
                  color: Color(0xFF748099),
                ),
              ),
            ),

          const _SectionLabel('壁纸'),
          _WallpaperCard(state: state),
          const _SectionLabel('主题包与自定义'),
          _Card(
            children: [
              _CurrentThemeRow(state: state),
              if (state.customThemes.isNotEmpty) ...[
                Divider(
                  height: 1,
                  indent: 18,
                  endIndent: 18,
                  color: AppTheme.outline.withValues(alpha: 0.5),
                ),
                for (var i = 0; i < state.customThemes.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 18,
                      endIndent: 18,
                      color: AppTheme.outline.withValues(alpha: 0.5),
                    ),
                  _SavedThemeRow(
                    style: state.customThemes[i],
                    selected:
                        state.currentCustomTheme?.id ==
                        state.customThemes[i].id,
                    onTap: () => state.selectCustomTheme(state.customThemes[i]),
                    onDelete: () =>
                        state.deleteCustomTheme(state.customThemes[i].id),
                  ),
                ],
              ],
            ],
          ),
          const SizedBox(height: 22),
          const _SectionLabel('自定义样式'),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
            child: Text(
              '调好参数后保存成一套主题包，可以存多套随时切换。',
              style: AppTheme.caption.copyWith(
                fontSize: 12.5,
                height: 1.55,
                color: AppTheme.textSecondary.withValues(alpha: 0.78),
              ),
            ),
          ),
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
                          child: const Text(
                            '保存',
                            style: TextStyle(fontSize: 12.5),
                          ),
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
        ],
      ),
    );
  }
}
