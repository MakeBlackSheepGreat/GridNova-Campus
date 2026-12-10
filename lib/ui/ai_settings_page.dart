/// AI 工具设置：外观、能力、语音。
///
/// ## 为什么没有「引擎选择」了
///
/// 之前这里有三级选择：规则解析 / 本地模型（GGUF + llama.cpp）/
/// Needle（自带引擎）。每一级都带来一堆问题：
///
///   * 模型 241~468 MB，得下载、得占盘、得管生命周期；
///   * llamadart 的构建钩子往 APK 里塞了 LiteRT、WebGPU、
///     Stable Diffusion 三套用不上的原生库，光裁剪就省了 41 MB；
///   * 小模型的输出不稳定（FunctionGemma 会漏槽位，Needle 中文
///     不拆槽位），最后还是得靠规则兜底。
///
/// 查 BFCL v3 榜单发现：**1B 以下的模型工具调用准确率天花板 50%**。
/// 而规则解析在这个场景已经能覆盖 70% 且零误判——日程表达的空间
/// 其实很窄（时间 + 地点 + 动作），规则能穷举。
///
/// 所以现在只留规则解析。想要更强能力的用户，自己去国内社区下载
/// 模型文件，走外挂路线。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'breakpoints.dart';
import 'state/app_state.dart';
import 'theme.dart';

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
            _SectionLabel('外观'),
            _OrbCard(),
            SizedBox(height: 16),
            _SectionLabel('能力'),
            _CapabilityCard(),
            SizedBox(height: 16),
            _SectionLabel('语音'),
            _VoiceCard(),
            SizedBox(height: 16),
            _ExtendNote(),
            SizedBox(height: 12),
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

/// AI 悬浮球开关。
///
/// 默认关闭：球占着底栏最显眼的位置，但大部分用户只是看课表。
/// 关掉后底栏从 5 格变 4 格，均分整个宽度。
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
                        '「新建日程」仍然可以在校历页里用。',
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
      ('改日程', '暂不支持修改，请到校历页手动编辑'),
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

/// 想要更强能力？自己去下载。
///
/// 不内置大模型是刻意的选择：模型 241~468 MB，塞进 APK 会让安装包
/// 从 72 MB 涨到 300 MB+，而大部分用户根本不用。而且 1B 以下模型的
/// 工具调用准确率天花板只有 50%（BFCL v3），换哪个都差不多。
///
/// 想折腾的用户可以自己去 ModelScope / 魔搭下载 GGUF，走外挂路线。
class _ExtendNote extends StatelessWidget {
  const _ExtendNote();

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
          Icon(Icons.extension_outlined, size: 15, color: AppTheme.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '想要更强的理解能力？',
                  style: AppTheme.caption.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.accent,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '本应用只内置规则解析——日程表达的空间很窄，规则能覆盖 '
                  '七成且不会说错。大模型（Qwen、MiniCPM 等 GGUF）'
                  '体积在 240~700 MB，装进安装包不划算，'
                  '需要的话请自行到 ModelScope / 魔搭下载。',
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
              '解析全程在设备上完成：规则匹配是纯本地代码，不联网、不上传。',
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
