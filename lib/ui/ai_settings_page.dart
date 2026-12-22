/// AI 工具设置：外观、引擎、模型下载、能力、语音。
///
/// ## 下载源
///
/// 模型全部从公共社区直连下载，本项目没有服务器：
///
///   * 魔搭 ModelScope（阿里）——实测 4.2 MB/s，国内直连；
///   * hf-mirror —— HuggingFace 国内镜像，慢但通；
///
/// 没有代理的同学也能下。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ai/llm_engine.dart';
import '../ai/local_model.dart';
import 'ai_engine.dart';
import 'breakpoints.dart';
import 'state/app_state.dart';
import 'theme.dart';

class AiSettingsPage extends StatefulWidget {
  const AiSettingsPage({super.key});

  @override
  State<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends State<AiSettingsPage> {
  bool _modelReady = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('AI 工具'),
        titleTextStyle: AppTheme.titleLarge.copyWith(fontSize: 19),
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: ContentClamp(
        maxWidth: 760,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            Breakpoint.of(context).pagePadding,
            8,
            Breakpoint.of(context).pagePadding,
            32,
          ),
          children: [
            const _SectionLabel('外观'),
            const _OrbCard(),
            const SizedBox(height: 16),
            if (LlmEngine.supported) ...[
              const _SectionLabel('解析引擎'),
              _EngineCard(modelReady: _modelReady),
              const SizedBox(height: 16),
              const _SectionLabel('本地模型'),
              LocalModelCard(
                onChanged: (ready) {
                  if (mounted) setState(() => _modelReady = ready);
                },
              ),
              const SizedBox(height: 16),
            ],
            const _SectionLabel('能力'),
            const _CapabilityCard(),
            const SizedBox(height: 16),
            const _SectionLabel('语音'),
            const _VoiceCard(),
            const SizedBox(height: 16),
            if (LlmEngine.supported) ...[
              const _SourceNote(),
              const SizedBox(height: 12),
            ],
            const _PrivacyNote(),
          ],
        ),
      ),
    );
  }
}

/// 一个模型的下载/删除/选中状态。
class _ModelEntry {
  _ModelEntry(this.spec);
  final LocalModelSpec spec;
  bool ready = false;
  int bytes = 0;
  bool downloading = false;
  double? progress;
  String source = '';
  CancelToken? cancel;
  String? error;
}

/// 模型下载管理。
class LocalModelCard extends StatefulWidget {
  const LocalModelCard({super.key, this.onChanged});
  final ValueChanged<bool>? onChanged;

  @override
  State<LocalModelCard> createState() => _LocalModelCardState();
}

class _LocalModelCardState extends State<LocalModelCard> {
  bool _checking = true;

  late final List<_ModelEntry> _entries = [
    for (final s in kLocalModels) _ModelEntry(s),
  ];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final store = LocalModelStore.instance;
    for (final e in _entries) {
      e.ready = await store.isReady(e.spec);
      e.bytes = await store.downloadedBytes(e.spec);
    }
    if (!mounted) return;
    setState(() => _checking = false);

    final selected = modelById(context.read<AppState>().aiModelId);
    await AiEngines.local.refreshAndCheck(selected);
    if (mounted) widget.onChanged?.call(AiEngines.local.isReady);
  }

  Future<void> _download(_ModelEntry e) async {
    setState(() {
      e.downloading = true;
      e.progress = null;
      e.error = null;
      e.source = '';
      e.cancel = CancelToken();
    });

    try {
      await LocalModelStore.instance.download(
        spec: e.spec,
        cancel: e.cancel,
        onProgress: (p) {
          if (!mounted) return;
          setState(() {
            e.progress = p.fraction;
            e.bytes = p.received;
            e.source = p.source;
          });
        },
      );
      if (!mounted) return;
      setState(() => e.downloading = false);
      await _refresh();
    } catch (err) {
      if (!mounted) return;
      setState(() {
        e.downloading = false;
        e.error = '$err';
      });
    }
  }

  Future<void> _delete(_ModelEntry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除本地模型？', style: TextStyle(fontSize: 17)),
        content: Text(
          '「${e.spec.label}」会被删掉，之后想用需要重新下载。',
          style: const TextStyle(fontSize: 13.5, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await LocalModelStore.instance.delete(e.spec);
    await _refresh();
  }

  Future<void> _select(_ModelEntry e) async {
    final state = context.read<AppState>();
    await state.updateInteraction(aiModel: e.spec.id);
    await LlmEngine.instance.selectModel(e.spec);
    await AiEngines.local.refreshAndCheck(e.spec);
    if (mounted) {
      setState(() {});
      widget.onChanged?.call(AiEngines.local.isReady);
    }
  }

  static String _mb(int bytes) =>
      '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 1.8),
          ),
        ),
      );
    }

    final selectedId = context.watch<AppState>().aiModelId;
    final current = modelById(selectedId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final e in _entries) ...[
          _ModelTile(
            entry: e,
            selected: e.spec.id == current.id,
            onDownload: () => _download(e),
            onDelete: () => _delete(e),
            onSelect: () => _select(e),
            mb: _mb,
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

/// 单个模型的展示行。
class _ModelTile extends StatelessWidget {
  const _ModelTile({
    required this.entry,
    required this.selected,
    required this.onDownload,
    required this.onDelete,
    required this.onSelect,
    required this.mb,
  });

  final _ModelEntry entry;
  final bool selected;
  final VoidCallback onDownload;
  final VoidCallback onDelete;
  final VoidCallback onSelect;
  final String Function(int) mb;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final e = entry;
    final spec = e.spec;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected ? AppTheme.accent : AppTheme.outline,
          width: selected ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  spec.label,
                  style: AppTheme.body.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (e.ready)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppTheme.accent.withValues(alpha: 0.15)
                        : AppTheme.outline.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    selected ? '使用中' : '已下载',
                    style: AppTheme.caption.copyWith(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: selected ? AppTheme.accent : AppTheme.textTertiary,
                    ),
                  ),
                )
              else
                Text(
                  spec.sizeText,
                  style: AppTheme.caption.copyWith(
                    fontSize: 10,
                    color: AppTheme.textTertiary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            spec.note,
            style: AppTheme.caption.copyWith(
              fontSize: 11.5,
              height: 1.5,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 10),

          if (e.downloading) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: e.progress,
                minHeight: 5,
                backgroundColor: AppTheme.outline,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    e.progress == null
                        ? '连接中…'
                        : '${(e.progress! * 100).toStringAsFixed(1)}% · ${mb(e.bytes)}${e.source.isEmpty ? '' : ' · $e.source'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.caption.copyWith(
                      fontSize: 10,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => e.cancel?.cancel(),
                  style: TextButton.styleFrom(minimumSize: const Size(0, 30)),
                  child: const Text('取消', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ] else if (e.ready) ...[
            Row(
              children: [
                if (!selected)
                  FilledButton.tonal(
                    onPressed: onSelect,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      textStyle: const TextStyle(fontSize: 12.5),
                    ),
                    child: const Text('切换到此模型'),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: onDelete,
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.danger,
                    minimumSize: const Size(0, 34),
                  ),
                  child: Text(
                    '删除 (${mb(e.bytes)})',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ] else ...[
            FilledButton.tonal(
              onPressed: onDownload,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 36),
                textStyle: const TextStyle(fontSize: 12.5),
              ),
              child: Text('下载模型 (${spec.sizeText})'),
            ),
          ],

          if (e.error != null) ...[
            const SizedBox(height: 6),
            Text(
              e.error!,
              style: AppTheme.caption.copyWith(
                fontSize: 10.5,
                color: AppTheme.danger,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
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

class _Shell extends StatelessWidget {
  const _Shell({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 0.6,
      thickness: 0.6,
      color: AppTheme.outline,
      indent: 14,
      endIndent: 14,
    );
  }
}

/// AI 悬浮球开关。默认关闭。
class _OrbCard extends StatelessWidget {
  const _OrbCard();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return _Shell(
      children: [
        InkWell(
          onTap: () => state.updateInteraction(showAiOrb: !state.showAiOrb),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 19,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '显示 AI 悬浮球',
                        style: AppTheme.body.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '底栏中间那颗球。关掉后底栏变成四格，'
                        '「新建日程」仍然可以在日程页里用。',
                        style: AppTheme.caption.copyWith(
                          fontSize: 10.5,
                          height: 1.45,
                          color: AppTheme.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: state.showAiOrb,
                  onChanged: (v) => state.updateInteraction(showAiOrb: v),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 引擎选择。
class _EngineCard extends StatelessWidget {
  const _EngineCard({required this.modelReady});
  final bool modelReady;

  bool? forceReadyOf(AiEngineKind kind) =>
      kind == AiEngineKind.local ? modelReady : null;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final current = AiEngines.byName(state.aiEngine);

    return _Shell(
      children: [
        for (final kind in AiEngineKind.values) ...[
          if (kind != AiEngineKind.values.first) const _Divider(),
          _EngineRow(
            kind: kind,
            engine: AiEngines.byName(kind.name),
            forceReady: forceReadyOf(kind),
            selected: current.kind == kind,
            onTap: () {
              final target = AiEngines.byName(kind.name);
              if (!target.isReady && forceReadyOf(kind) != true) return;
              state.updateInteraction(aiEngine: kind.name);
            },
          ),
        ],
      ],
    );
  }
}

class _EngineRow extends StatelessWidget {
  const _EngineRow({
    required this.kind,
    required this.engine,
    required this.selected,
    required this.onTap,
    this.forceReady,
  });

  final AiEngineKind kind;
  final AiEngine engine;
  final bool selected;
  final VoidCallback onTap;
  final bool? forceReady;

  @override
  Widget build(BuildContext context) {
    final ready = forceReady ?? engine.isReady;
    final disabled = !ready;

    return InkWell(
      onTap: disabled ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          children: [
            Icon(
              kind == AiEngineKind.rules
                  ? Icons.bolt_rounded
                  : Icons.memory_rounded,
              size: 19,
              color: disabled ? AppTheme.textTertiary : AppTheme.textSecondary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    kind.label,
                    style: AppTheme.body.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: disabled ? AppTheme.textTertiary : null,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    disabled ? engine.unavailableReason : kind.description,
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      height: 1.45,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 19,
              color: selected ? AppTheme.accent : AppTheme.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}

/// 能干什么、不能干什么。
class _CapabilityCard extends StatelessWidget {
  const _CapabilityCard();

  @override
  Widget build(BuildContext context) {
    const can = [
      ('新建日程', '「明天下午三点开班会」'),
      ('查最近考试', '「下次考试是什么时候」'),
      ('识别地点', '「去二食堂吃饭」→ 地点「二食堂」'),
      ('提前提醒', '「提前半小时提醒我」'),
    ];
    const cannot = [
      ('改日程', '暂不支持修改，请到日程页手动编辑'),
      ('模糊时间', '「待会儿」「有空的时候」会反问你几点'),
      ('闲聊', '不是日程的话会直接说没听懂'),
    ];

    return _Shell(
      children: [
        for (var i = 0; i < can.length; i++) ...[
          if (i > 0) const _Divider(),
          _Row(
            icon: Icons.check_circle_outline_rounded,
            iconColor: AppTheme.accent,
            title: can[i].$1,
            subtitle: can[i].$2,
          ),
        ],
        const _Divider(),
        for (var i = 0; i < cannot.length; i++) ...[
          if (i > 0) const _Divider(),
          _Row(
            icon: Icons.remove_circle_outline_rounded,
            iconColor: AppTheme.textTertiary,
            title: cannot[i].$1,
            subtitle: cannot[i].$2,
          ),
        ],
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: iconColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTheme.body.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: AppTheme.caption.copyWith(
                    fontSize: 10.5,
                    height: 1.45,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 长按语音开关。
class _VoiceCard extends StatelessWidget {
  const _VoiceCard();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return _Shell(
      children: [
        InkWell(
          onTap: () =>
              state.updateInteraction(longPressVoice: !state.longPressVoice),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              children: [
                Icon(
                  Icons.mic_none_rounded,
                  size: 19,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '长按 AI 球说话',
                        style: AppTheme.body.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '按住球说话，松手出结果。音频不出设备。',
                        style: AppTheme.caption.copyWith(
                          fontSize: 10.5,
                          height: 1.45,
                          color: AppTheme.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: state.longPressVoice,
                  onChanged: (v) => state.updateInteraction(longPressVoice: v),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 下载源说明。
///
/// 用户会问「你的服务器在哪」——直接写清楚：没有服务器，全是公共社区。
class _SourceNote extends StatelessWidget {
  const _SourceNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 13),
      decoration: BoxDecoration(
        color: AppTheme.accent.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.accent.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.cloud_download_outlined, size: 15, color: AppTheme.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '下载源',
                  style: AppTheme.caption.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.accent,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '本项目没有服务器，模型全部从公共社区直连下载：\n'
                  '  魔搭 ModelScope（阿里）—— 国内直连，实测 4 MB/s\n'
                  '  hf-mirror —— HuggingFace 国内镜像，慢一些但通\n'
                  '不需要代理。下载失败会自动换下一个源。',
                  style: AppTheme.caption.copyWith(
                    fontSize: 10.5,
                    height: 1.6,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 15,
            color: AppTheme.textTertiary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              LlmEngine.supported
                  ? '日程文本在设备上解析。下载模型时会连接所选的公共模型站点。'
                  : '日程文本由设备上的本地规则解析。',
              style: AppTheme.caption.copyWith(
                fontSize: 10.5,
                height: 1.55,
                color: AppTheme.textTertiary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
