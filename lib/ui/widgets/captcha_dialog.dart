/// 验证码输入弹窗。
///
/// 教务系统的图片验证码无法可靠离线识别，也不应该把图片上传到任何服务，
/// 所以这里如实把图片交给用户，由人读一次。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../fetch/adapter.dart';
import '../theme.dart';

/// 弹出验证码输入框，返回用户输入的字符；取消返回 null。
Future<String?> showCaptchaDialog(
  BuildContext context,
  CaptchaChallenge challenge,
) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CaptchaDialog(challenge: challenge),
  );
}

class _CaptchaDialog extends StatefulWidget {
  const _CaptchaDialog({required this.challenge});

  final CaptchaChallenge challenge;

  @override
  State<_CaptchaDialog> createState() => _CaptchaDialogState();
}

class _CaptchaDialogState extends State<_CaptchaDialog> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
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
            Text(
              widget.challenge.hint,
              style: AppTheme.caption.copyWith(height: 1.5),
            ),
            const SizedBox(height: 18),
            Container(
              height: 78,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.outline),
              ),
              clipBehavior: Clip.antiAlias,
              child: widget.challenge.imageBytes.isEmpty
                  ? const Center(
                      child: Text(
                        '验证码图片获取失败',
                        style: TextStyle(color: Colors.black54, fontSize: 12),
                      ),
                    )
                  : Image.memory(
                      widget.challenge.imageBytes,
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
