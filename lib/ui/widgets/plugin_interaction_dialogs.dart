/// 外部声明式插件交互对话框：prompt 动态表单与图形验证码输入。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../plugins/runtime/declarative_flow.dart';
import '../theme.dart';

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
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    final challenge = widget.challenge;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.verified_user_outlined,
                  size: 18,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 10),
                Text('需要验证码', style: AppTheme.title.copyWith(fontSize: 16)),
              ],
            ),
            const SizedBox(height: 8),
            Text(challenge.hint, style: AppTheme.caption.copyWith(height: 1.5)),
            const SizedBox(height: 18),
            Container(
              key: const ValueKey('plugin-captcha-image'),
              height: 78,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.outline),
              ),
              clipBehavior: Clip.antiAlias,
              child: challenge.imageBytes.isEmpty
                  ? const Center(
                      child: Text(
                        '验证码图片获取失败',
                        style: TextStyle(color: Colors.black54, fontSize: 12),
                      ),
                    )
                  : Image.memory(
                      challenge.imageBytes,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => const Center(
                        child: Text(
                          '图片无法显示',
                          style: TextStyle(color: Colors.black54, fontSize: 12),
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
                color: AppTheme.textPrimary,
              ),
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                hintText: '输入图中字符',
                counterText: '',
                hintStyle: TextStyle(
                  letterSpacing: 0,
                  fontSize: 14,
                  color: AppTheme.textTertiary,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _submit,
                    child: const Text('确定'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
