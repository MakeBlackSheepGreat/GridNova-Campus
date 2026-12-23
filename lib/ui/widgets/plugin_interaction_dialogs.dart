/// 外部声明式插件交互对话框：prompt 动态表单与图形验证码输入。
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../plugins/runtime/declarative_flow.dart';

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
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final challenge = widget.challenge;
    return AlertDialog(
      title: const Text('请输入验证码'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (challenge.imageBytes.isNotEmpty)
            Image.memory(
              Uint8List.fromList(challenge.imageBytes),
              height: 96,
              errorBuilder: (_, _, _) =>
                  const Icon(Icons.image_not_supported_outlined, size: 48),
            ),
          const SizedBox(height: 8),
          Text(challenge.hint),
          const SizedBox(height: 8),
          TextField(
            controller: _controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: '验证码',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('确认'),
        ),
      ],
    );
  }
}
