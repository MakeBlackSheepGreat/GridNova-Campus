/// 开源鸣谢清单与展示弹窗。
library;

import 'package:flutter/material.dart';

import '../../plugins/browser/link_opener.dart';
import '../theme.dart';

class OssCredit {
  const OssCredit(this.name, this.description, this.url);
  final String name;
  final String description;
  final String url;
}

/// 应用直接依赖的主要开源项目。许可证与版权归各项目作者所有。
const List<OssCredit> kOssCredits = [
  OssCredit(
    'Flutter',
    '跨平台 UI 框架（BSD-3-Clause）',
    'https://github.com/flutter/flutter',
  ),
  OssCredit(
    'Dart',
    '编程语言与运行时（BSD-3-Clause）',
    'https://github.com/dart-lang/sdk',
  ),
  OssCredit(
    'http',
    'Dart HTTP 客户端（BSD-3-Clause）',
    'https://github.com/dart-lang/http',
  ),
  OssCredit(
    'html',
    'HTML 解析（BSD-3-Clause）',
    'https://github.com/dart-lang/html',
  ),
  OssCredit(
    'intl',
    '国际化与日期格式（BSD-3-Clause）',
    'https://github.com/dart-lang/i18n',
  ),
  OssCredit(
    'path_provider',
    '平台数据目录（BSD-3-Clause）',
    'https://github.com/flutter/packages/tree/main/packages/path_provider',
  ),
  OssCredit(
    'image_picker',
    '选择图片（BSD-3-Clause）',
    'https://github.com/flutter/packages/tree/main/packages/image_picker',
  ),
  OssCredit(
    'cryptography',
    '密码学原语（BSD-3-Clause）',
    'https://github.com/dint-dev/cryptography',
  ),
  OssCredit('provider', '状态管理（MIT）', 'https://github.com/rrousselGit/provider'),
  OssCredit(
    'collection',
    '集合工具（BSD-3-Clause）',
    'https://github.com/dart-lang/core',
  ),
  OssCredit(
    'crypto',
    '哈希与摘要（BSD-3-Clause）',
    'https://github.com/dart-lang/crypto',
  ),
  OssCredit(
    'flutter_secure_storage',
    '系统安全存储（BSD-3-Clause）',
    'https://github.com/juliansteenbakker/flutter_secure_storage',
  ),
  OssCredit(
    'url_launcher',
    '打开外部链接（BSD-3-Clause）',
    'https://github.com/flutter/packages/tree/main/packages/url_launcher',
  ),
  OssCredit(
    'package_info_plus',
    '读取应用版本（BSD-3-Clause）',
    'https://github.com/fluttercommunity/plus_plugins/tree/main/packages/package_info_plus',
  ),
  OssCredit(
    'speech_to_text',
    '语音识别（BSD-3-Clause）',
    'https://github.com/csdcorp/speech_to_text',
  ),
  OssCredit(
    'file_picker',
    '文件选择与保存（MIT）',
    'https://github.com/miguelpruivo/flutter_file_picker',
  ),
  OssCredit(
    'share_plus',
    '系统分享（BSD-3-Clause）',
    'https://github.com/fluttercommunity/plus_plugins/tree/main/packages/share_plus',
  ),
  OssCredit('mcp_dart', 'MCP 协议实现（MIT）', 'https://github.com/leehack/mcp_dart'),
  OssCredit(
    'pdfrx / pdfium',
    'PDF 渲染与解析（MIT / BSD-3-Clause）',
    'https://github.com/espresso3389/pdfrx',
  ),
  OssCredit(
    'path_provider_ohos / url_launcher_ohos',
    '鸿蒙平台实现（CPF-Flutter）',
    'https://gitcode.com/CPF-Flutter/flutter_packages',
  ),
];

Future<void> showOssCreditsDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppTheme.surfaceHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AppTheme.outline),
      ),
      titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
      contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      title: Text('开源鸣谢', style: AppTheme.title.copyWith(fontSize: 17)),
      content: SizedBox(
        width: 360,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                child: Text(
                  '格新校园离不开这些开源项目，感谢所有作者与贡献者。点按条目可打开项目主页。',
                  style: AppTheme.caption.copyWith(fontSize: 11.5, height: 1.6),
                ),
              ),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: kOssCredits.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final c = kOssCredits[index];
                    return ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      title: Text(
                        c.name,
                        style: AppTheme.body.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        c.description,
                        style: AppTheme.caption.copyWith(fontSize: 11),
                      ),
                      trailing: Icon(
                        Icons.open_in_new_rounded,
                        size: 15,
                        color: AppTheme.textTertiary,
                      ),
                      onTap: () async {
                        final messenger = ScaffoldMessenger.maybeOf(context);
                        final ok = await BrowserLinkLauncher.open(
                          context,
                          Uri.parse(c.url),
                        );
                        if (!ok) {
                          messenger?.showSnackBar(
                            SnackBar(content: Text('项目地址：${c.url}')),
                          );
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          child: const Text('关闭', style: TextStyle(fontSize: 13.5)),
        ),
      ],
    ),
  );
}

/// 开源许可完整页面：由关于二级页进入，展示应用直接依赖与许可证信息。
class OssCreditsPage extends StatelessWidget {
  const OssCreditsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('开源许可'), centerTitle: true),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
            child: Text(
              '格新校园离不开这些开源项目，感谢所有作者与贡献者。点按条目可打开项目主页。',
              style: AppTheme.caption.copyWith(fontSize: 12.5, height: 1.6),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 28),
              itemCount: kOssCredits.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final c = kOssCredits[index];
                return ListTile(
                  title: Text(
                    c.name,
                    style: AppTheme.body.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    c.description,
                    style: AppTheme.caption.copyWith(fontSize: 12),
                  ),
                  trailing: Icon(
                    Icons.open_in_new_rounded,
                    size: 18,
                    color: AppTheme.textTertiary,
                  ),
                  onTap: () async {
                    final messenger = ScaffoldMessenger.maybeOf(context);
                    final ok = await BrowserLinkLauncher.open(
                      context,
                      Uri.parse(c.url),
                    );
                    if (!ok) {
                      messenger?.showSnackBar(
                        SnackBar(content: Text('项目地址：${c.url}')),
                      );
                    }
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
