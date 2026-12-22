/// 「关于」弹窗。
///
/// 随时可关，只做信息展示。
///
/// ## 首次使用的说明去哪了
///
/// 曾经这里还有一个 `showOnboarding` 强制阅读形态（必须滚到底 + 等 10 秒）。
/// 现在那份内容已经合并进 [WelcomePage]——用户在创建本地数据之前
/// 就在页面上滚完了，不必再弹一次窗。
///
/// 这个文件只保留「关于」用途，不再有强制逻辑。
library;

import 'package:flutter/material.dart';

import '../../core/app_version.dart';
import '../theme.dart';

/// 国内访问统一跳转 AtomGit 仓库。
const String kRepoUrl =
    'https://atomgit.com/MakeBlackSheepGreat/GridNova-Campus';
const String kAuthor = 'LiteBlackSheep';

/// 版本号现在从 AppVersion 读（唯一来源是 pubspec.yaml）。
/// 保留这个常量是为了兼容旧引用，值在 build 时取。

/// 「关于」弹窗。
Future<void> showAboutDialog2(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _AboutDialog(),
  );
}

class _AboutDialog extends StatelessWidget {
  const _AboutDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.surfaceHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AppTheme.outline),
      ),
      titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
      contentPadding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  Icons.grid_view_rounded,
                  size: 17,
                  color: AppTheme.accent,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('格新校园', style: AppTheme.title.copyWith(fontSize: 17)),
                    const SizedBox(height: 2),
                    Text(
                      '${AppVersion.display} · $kAuthor',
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
        ],
      ),
      content: SizedBox(
        width: 340,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 380),
          child: Scrollbar(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Section(
                    title: '这是什么',
                    body:
                        '本地优先的个人课表、日程与学习管理工具。以课表为中心，'
                        '同时整理个人日程与提醒。',
                  ),
                  _Section(
                    title: '数据在哪',
                    body:
                        '个人课表、日程与打开次数仅保存在本机，不上传统计信息。'
                        '可选第三方插件的数据访问范围与网络权限由其声明并在安装前确认。',
                  ),
                  _Section(
                    title: '密钥与备份',
                    body:
                        '数据用 AES-256-GCM 加密，密钥托管在系统密钥库。'
                        '打开应用不需要密码，但把数据文件拷到别的设备也解不开。\n\n'
                        '代价是：换手机、恢复出厂、卸载重装后，数据就打不开了。'
                        '请定期用「导出备份」留一份。',
                  ),
                  _Section(
                    title: '第三方插件数据',
                    body:
                        '默认应用只管理手动录入的个人课表与日程。'
                        '通过可选第三方插件导入的数据，以其来源说明、权限声明与用户确认为准。',
                  ),
                  _Section(
                    title: '免费与开源',
                    body:
                        '完全免费，无广告、无内购、无会员。\n\n'
                        '源码以 MIT 协议开源，欢迎查看、审计、改进。',
                  ),
                  _Section(
                    title: '免责',
                    body:
                        '本项目为独立开源软件，不代表任何第三方机构立场。'
                        '使用第三方插件时，请自行确认其数据来源、权限与使用条款。',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 18),
          ),
          child: const Text('知道了', style: TextStyle(fontSize: 13.5)),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTheme.body.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.accent,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            body,
            style: AppTheme.caption.copyWith(height: 1.7, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}
