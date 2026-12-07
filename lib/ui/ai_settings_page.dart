/// AI 工具设置：选引擎、看能力、开关长按语音。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'ai_engine.dart';
import 'breakpoints.dart';
import 'state/app_state.dart';
import 'theme.dart';

Future<void> showAiSettingsPage(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const AiSettingsPage()),
  );
}

class AiSettingsPage extends StatelessWidget {
  const AiSettingsPage({super.key});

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
          children: const [
            _SectionLabel('解析引擎'),
            _EngineCard(),
            SizedBox(height: 16),
            _SectionLabel('能力'),
            _CapabilityCard(),
            SizedBox(height: 16),
            _SectionLabel('语音'),
            _VoiceCard(),
            SizedBox(height: 16),
            _PrivacyNote(),
          ],
        ),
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
  const _EngineCard();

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
            onTap: () {
              final target = AiEngines.byName(kind.name);
              if (!target.isReady) {
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(
                    content: Text(target.unavailableReason),
                  ));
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
  });

  final AiEngineKind kind;
  final bool selected;
  final AiEngine engine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final disabled = !engine.isReady;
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
                              horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: AppTheme.warning.withValues(alpha: 0.13),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '未接入',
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
            const SizedBox(width: 8),
            if (selected)
              Icon(Icons.check_circle_rounded,
                  size: 19, color: AppTheme.accent)
            else if (!disabled)
              Icon(Icons.circle_outlined,
                  size: 19, color: AppTheme.outline),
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
          onTap: () => state.updateInteraction(
            longPressVoice: !state.longPressVoice,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              children: [
                Icon(Icons.mic_none_rounded,
                    size: 19, color: AppTheme.textSecondary),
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
                  onChanged: (v) =>
                      state.updateInteraction(longPressVoice: v),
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
