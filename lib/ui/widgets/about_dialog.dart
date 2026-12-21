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
                        '面向西南科技大学的本地校园数据管理工具。以课表为中心，'
                        '同时整理成绩、考试与实验安排。',
                  ),
                  _Section(
                    title: '数据在哪',
                    body:
                        '教务数据和打开次数仅保存在本机，不上传统计信息。'
                        '抓取时直连学校系统，不经过任何第三方服务器。',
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
                    title: '数据不是实时的',
                    body:
                        '首次登录同步全部数据，每周首次打开时自动更新本学期安排。'
                        '也可以手动同步。请以教务系统原始页面为准。',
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
                        '本项目与西南科技大学官方无关，未获授权，也不代表校方立场。'
                        '抓取的是你自己账号本来就能看到的数据，不绕过任何权限控制。\n\n'
                        '使用前请自行确认是否符合学校的信息系统使用规定。',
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
