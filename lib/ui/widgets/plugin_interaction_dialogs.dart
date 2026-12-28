/// 外部声明式插件交互对话框：prompt 动态表单与图形验证码输入。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../plugins/runtime/declarative_flow.dart';
import '../theme.dart';
import 'theme_page_kit.dart';

Future<Map<String, String>?> showPluginPromptDialog(
  BuildContext context,
  List<PromptFieldSpec> fields,
) {
  return showDialog<Map<String, String>>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PluginPromptDialog(fields: fields),
  );
}

Future<String?> showPluginCaptchaDialog(
  BuildContext context,
  FlowCaptchaChallenge challenge,
) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PluginCaptchaDialog(challenge: challenge),
  );
}

Future<bool?> showPluginTlsExceptionDialog(
  BuildContext context, {
  required String origin,
  String? pluginName,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        PluginTlsExceptionDialog(origin: origin, pluginName: pluginName),
  );
}

class PluginTlsExceptionDialog extends StatelessWidget {
  const PluginTlsExceptionDialog({
    super.key,
    required this.origin,
    this.pluginName,
  });

  final String origin;
  final String? pluginName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('信任此自签证书站点？'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (pluginName != null && pluginName!.trim().isNotEmpty) ...[
                Text('插件：$pluginName', style: theme.textTheme.bodySmall),
                const SizedBox(height: 6),
              ],
              Text('HTTPS 源', style: theme.textTheme.labelLarge),
              const SizedBox(height: 2),
              SelectableText(
                origin,
                key: const Key('tls-exception-origin'),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '类型：自签证书或系统不受信任的证书（SESSION_TRANSPORT_TLS）',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              const Text(
                '该站点的证书未通过系统信任校验。信任后插件会接受此精确源的自签证书；'
                '若证书被他人伪造，该源上的会话 Cookie、登录凭据与浏览或提交的内容可能被窃取或篡改。',
              ),
              const SizedBox(height: 8),
              Text(
                '仅对当前插件的此精确源生效，其他站点与其他插件仍严格校验。'
                '同一授权再次失败时不再询问，直接重试一次；可在插件管理中随时撤回。',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('tls-exception-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('tls-exception-trust'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('仅信任此站点并重试'),
        ),
      ],
    );
  }
}

class PluginPromptDialog extends StatefulWidget {
  const PluginPromptDialog({super.key, required this.fields});
  final List<PromptFieldSpec> fields;
  @override
  State<PluginPromptDialog> createState() => _PluginPromptDialogState();
}

class _PluginPromptDialogState extends State<PluginPromptDialog> {
  late final Map<String, TextEditingController> _controllers = {
    for (final field in widget.fields) field.name: TextEditingController(),
  };
  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('填写插件所需信息'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final field in widget.fields)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    controller: _controllers[field.name],
                    obscureText: field.secret,
                    keyboardType: field.kind == 'phone'
                        ? TextInputType.phone
                        : (field.kind == 'otp'
                              ? TextInputType.number
                              : TextInputType.text),
                    decoration: InputDecoration(
                      labelText: field.label,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop({
            for (final entry in _controllers.entries)
              entry.key: entry.value.text,
          }),
          child: const Text('继续'),
        ),
      ],
    );
  }
}

class PluginCaptchaDialog extends StatefulWidget {
  const PluginCaptchaDialog({super.key, required this.challenge});
  final FlowCaptchaChallenge challenge;
  @override
  State<PluginCaptchaDialog> createState() => _PluginCaptchaDialogState();
}

class _PluginCaptchaDialogState extends State<PluginCaptchaDialog> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    // 键盘上的 TextCapitalization.characters 只是输入法提示，不会改写实际值；
    // 图形验证码本身不区分大小写，统一在提交前归一化成大写，避免小写输入被判错。
    final text = _controller.text.trim().toUpperCase();
    if (text.isEmpty) return;
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    final challenge = widget.challenge;
    final scheme = Theme.of(context).colorScheme;
    // 与 TLS 授权、插件表单对话框统一走 AlertDialog 结构：
    // 标题层级由主题 dialogTheme 决定，动作按钮右对齐。
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      title: Row(
        children: [
          Icon(
            Icons.verified_user_outlined,
            size: 18,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          const Expanded(child: Text('需要验证码')),
        ],
      ),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              challenge.hint,
              style: AppTheme.caption.copyWith(
                height: 1.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            // 验证码图片由服务端渲染成浅底图，容器必须保持白底才能看清字符；
            // 这是图片承载面而不是页面底色，故固定白色并在此说明。
            Container(
              key: const ValueKey('plugin-captcha-image'),
              height: 78,
              decoration: BoxDecoration(
                color: Colors.white,
                // 图片底板属装饰件，统一 kDecorRadius；描边贴内避免半像素。
                borderRadius: BorderRadius.circular(kDecorRadius),
                border: Border.all(
                  color: AppTheme.outline,
                  strokeAlign: BorderSide.strokeAlignInside,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: challenge.imageBytes.isEmpty
                  ? Center(
                      child: Text(
                        '验证码图片获取失败',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    )
                  : Image.memory(
                      challenge.imageBytes,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => Center(
                        child: Text(
                          '图片无法显示',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              focusNode: _focus,
              keyboardType: TextInputType.text,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
              ],
              maxLength: 8,
              onSubmitted: (_) => _submit(),
              style: TextStyle(
                fontSize: 20,
                letterSpacing: 6,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                hintText: '输入图中字符',
                counterText: '',
                hintStyle: TextStyle(
                  letterSpacing: 0,
                  fontSize: 14,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('确定')),
      ],
    );
  }
}
