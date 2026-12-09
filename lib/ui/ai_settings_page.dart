/// AI 工具设置：选引擎、看能力、开关长按语音。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ai/llm_engine.dart';
import '../ai/local_model.dart';
import 'ai_engine.dart';
import 'breakpoints.dart';
import 'state/app_state.dart';
import 'theme.dart';

Future<void> showAiSettingsPage(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const AiSettingsPage()));
}

class AiSettingsPage extends StatefulWidget {
  const AiSettingsPage({super.key});

  @override
  State<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends State<AiSettingsPage> {
  /// 模型是否可用，向上提到页面级。
  ///
  /// 之前这个状态只活在 [LocalModelCard] 里，下载完它自己 setState 了，
  /// 但上面的「解析引擎」卡片不会重建——于是模型下载好了、
  /// 选项还是灰的「模型还没下载」。
  bool _modelReady = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final ok = await AiEngines.local.refreshAndCheck();
    if (!mounted) return;
    setState(() => _modelReady = ok);
  }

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
            const _SectionLabel('能力'),
            const _CapabilityCard(),
            const SizedBox(height: 16),
            const _SectionLabel('语音'),
            const _VoiceCard(),
            const SizedBox(height: 16),
            const _PrivacyNote(),
          ],
        ),
      ),
    );
  }
}

/// 本地模型的管理卡片：下载、进度、删除。
///
/// 模型 468MB，不进安装包，所以这块是用户真正会用到的地方——
/// 得让他看清「要下多少」「下到哪了」「占多少盘」。
class LocalModelCard extends StatefulWidget {
  const LocalModelCard({super.key, this.onChanged});

  /// 模型可用性变了（下载完成 / 被删掉 / 换了当前模型）。
  final ValueChanged<bool>? onChanged;

  @override
  State<LocalModelCard> createState() => _LocalModelCardState();
}

/// 一个模型的下载/删除/选中状态。
class _ModelEntry {
  _ModelEntry(this.spec);

  final LocalModelSpec spec;
  bool ready = false;
  int bytes = 0;
  bool downloading = false;
  double? progress;
  CancelToken? cancel;
  String? error;
}

class _LocalModelCardState extends State<LocalModelCard> {
  bool _checking = true;

  /// 所有模型的本地状态，按 [kLocalModels] 顺序。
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

    // 让引擎同步当前选中模型的可用性。
    final selected = modelById(context.read<AppState>().aiModelId);
    await AiEngines.local.refreshAndCheck(selected);
    // Needle 的模型烤在 so 里，不需要下载，但要在设置页打开时试加载一次，
    // 否则用户选了它、回面板却发现不可用。
    await AiEngines.needle.refreshAndCheck();
    if (mounted) widget.onChanged?.call(AiEngines.local.isReady);
  }

  Future<void> _download(_ModelEntry e) async {
    setState(() {
      e.downloading = true;
      e.progress = null;
      e.error = null;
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

  /// 把某个模型设为当前使用。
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
                Text(
                  e.progress == null
                      ? '下载中…'
                      : '${(e.progress! * 100).toStringAsFixed(1)}% · ${mb(e.bytes)}',
                  style: AppTheme.caption.copyWith(
                    fontSize: 10,
                    color: AppTheme.textTertiary,
                  ),
                ),
                const Spacer(),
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
      child: Column(children: children),
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Divider(
    height: 1,
    thickness: 0.5,
    indent: 14,
    endIndent: 14,
    color: AppTheme.outline,
  );
}

/// 引擎选择。
class _EngineCard extends StatelessWidget {
  const _EngineCard({required this.modelReady});

  /// 由页面传下来。模型卡片下载完后会更新它，
  /// 这样「本地模型」这一行才会从灰变亮。
  final bool modelReady;

  /// 模型行用页面传下来的状态，其余用引擎自己的。
  bool? forceReadyOf(AiEngineKind kind) =>
      kind == AiEngineKind.local ? modelReady : null;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final current = AiEngines.byName(state.aiEngine);

    return _Shell(
      children: [
        for (final kind in AiEngineKind.values) ...[
          if (kind != AiEngineKind.values.first) _Divider(),
          _EngineRow(
            kind: kind,
            selected: current.kind == kind,
            engine: AiEngines.byName(kind.name),
            forceReady: kind == AiEngineKind.local ? modelReady : null,
            onTap: () {
              final target = AiEngines.byName(kind.name);
              final usable = forceReadyOf(kind) ?? target.isReady;
              if (!usable) {
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(content: Text(target.unavailableReason)),
                  );
                return;
              }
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
    required this.selected,
    required this.engine,
    required this.onTap,
    this.forceReady,
  });

  final AiEngineKind kind;
  final bool selected;
  final AiEngine engine;
  final VoidCallback onTap;

  /// 非 null 时覆盖 [engine.isReady]。
  final bool? forceReady;

  @override
  Widget build(BuildContext context) {
    final disabled = !(forceReady ?? engine.isReady);
    final color = disabled ? AppTheme.textTertiary : AppTheme.textPrimary;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          children: [
            Icon(
              kind == AiEngineKind.rules
                  ? Icons.bolt_rounded
                  : Icons.memory_rounded,
              size: 19,
              color: disabled
                  ? AppTheme.textTertiary
                  : (selected ? AppTheme.accent : AppTheme.textSecondary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        kind.label,
                        style: AppTheme.body.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: color,
                        ),
                      ),
                      if (disabled) ...[
                        const SizedBox(width: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.warning.withValues(alpha: 0.13),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            disabled ? '需下载' : '',
                            style: AppTheme.caption.copyWith(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.warning,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    disabled
                        ? engine.unavailableReason
                        : kind == AiEngineKind.local
                        // 本地模型有多个可选，把当前用的那个名字显示出来，
                        // 否则用户不知道「本地模型」到底是哪一个。
                        ? '${modelById(context.watch<AppState>().aiModelId).label} · ${kind.description}'
                        : kind.description,
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      height: 1.45,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (selected)
              Icon(Icons.check_circle_rounded, size: 19, color: AppTheme.accent)
            else if (!disabled)
              Icon(Icons.circle_outlined, size: 19, color: AppTheme.outline),
          ],
        ),
      ),
    );
  }
}

/// 当前引擎能干什么。
class _CapabilityCard extends StatelessWidget {
  const _CapabilityCard();

  static const _items = [
    (Icons.event_available_rounded, '新建日程', '「明天下午三点开班会」'),
    (Icons.search_rounded, '查最近考试', '「下次考试是什么时候」'),
  ];

  @override
  Widget build(BuildContext context) {
    return _Shell(
      children: [
        for (var i = 0; i < _items.length; i++) ...[
          if (i > 0) _Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
            child: Row(
              children: [
                Icon(_items[i].$1, size: 17, color: AppTheme.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _items[i].$2,
                        style: AppTheme.body.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _items[i].$3,
                        style: AppTheme.caption.copyWith(
                          fontSize: 10.5,
                          color: AppTheme.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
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

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 12),
      decoration: BoxDecoration(
        color: AppTheme.accent.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.accent.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline_rounded, size: 15, color: AppTheme.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '解析全程在设备上完成：规则匹配是本地代码，语音识别走系统'
              '离线服务，输入的日程内容不上传到任何服务器。',
              style: AppTheme.caption.copyWith(
                fontSize: 10.5,
                height: 1.6,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
