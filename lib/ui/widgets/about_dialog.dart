/// 「关于」弹窗，同时承担首次启动的强制阅读。
///
/// ## 两种形态
///
/// * **普通打开**（设置页点「西科小格子」）：随时可关。
/// * **首次启动**（`showOnboarding`）：必须滚到底 + 等满 10 秒才能点确认，
///   返回键、点外部、下滑全部无效。
///
/// 强制那版不是为了刁难用户，而是这份说明里写了「数据只在本机、
/// 换设备解不开」这类会直接影响数据安全的事实——用户得真的看到。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

const String kRepoUrl = 'https://github.com/MakeBlackSheepGreat/SWUST-Black';
const String kAuthor = 'LiteBlackSheep';
const String kAppVersion = '0.1.0';

/// 首次启动强制阅读的等待秒数。
const int kOnboardingWaitSeconds = 10;

/// 普通「关于」弹窗。
Future<void> showAboutDialog2(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _AboutDialog(forceRead: false),
  );
}

/// 首次启动的强制阅读弹窗。
///
/// 调用方必须 await 它，并且不要给它可取消的出口。
Future<void> showOnboarding(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _AboutDialog(forceRead: true),
  );
}

class _AboutDialog extends StatefulWidget {
  const _AboutDialog({required this.forceRead});

  final bool forceRead;

  @override
  State<_AboutDialog> createState() => _AboutDialogState();
}

class _AboutDialogState extends State<_AboutDialog> {
  Timer? _timer;
  int _remaining = kOnboardingWaitSeconds;
  final _scroll = ScrollController();
  bool _scrolledToBottom = false;

  @override
  void initState() {
    super.initState();
    if (widget.forceRead) {
      _startCountdown();
      _scroll.addListener(_checkBottom);
      // 内容不足一屏时监听不会触发，首帧后主动判断一次
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkBottom());
    }
  }

  void _startCountdown() {
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _remaining--);
      if (_remaining <= 0) t.cancel();
    });
  }

  void _checkBottom() {
    if (!_scroll.hasClients) return;
    final atBottom = _scroll.position.pixels >=
        _scroll.position.maxScrollExtent - 24;
    if (atBottom && !_scrolledToBottom) {
      setState(() => _scrolledToBottom = true);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  bool get _canConfirm =>
      !widget.forceRead || (_remaining <= 0 && _scrolledToBottom);

  @override
  Widget build(BuildContext context) {
    // 强制模式下吃掉返回键，不给绕过的机会。
    return PopScope(
      canPop: !widget.forceRead,
      child: AlertDialog(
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
                  child: Icon(Icons.grid_view_rounded, size: 17, color: AppTheme.accent),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('西科小格子', style: AppTheme.title.copyWith(fontSize: 17)),
                      const SizedBox(height: 2),
                      Text(
                        'v$kAppVersion · $kAuthor',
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
            if (widget.forceRead) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                decoration: BoxDecoration(
                  color: AppTheme.warning.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: AppTheme.warning.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline_rounded, size: 14, color: AppTheme.warning),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '首次使用请读完这份说明，它关系到你的数据安全',
                        style: AppTheme.caption.copyWith(
                          fontSize: 11,
                          height: 1.4,
                          color: AppTheme.warning,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        content: SizedBox(
          width: 340,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 380),
            child: Scrollbar(
              controller: _scroll,
              child: SingleChildScrollView(
                controller: _scroll,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Section(
                      title: '这是什么',
                      body: '面向西南科技大学的本地校园数据管理工具。以课表为中心，'
                          '同时整理成绩、考试与实验安排。',
                    ),
                    _Section(
                      title: '数据在哪',
                      body: '全部存在你的手机里。不上传、不同步云端、不采集任何使用数据。'
                          '抓取时直连学校系统，不经过任何第三方服务器。',
                    ),
                    _Section(
                      title: '密钥与备份',
                      body: '数据用 AES-256-GCM 加密，密钥托管在系统密钥库。'
                          '打开应用不需要密码，但把数据文件拷到别的设备也解不开。\n\n'
                          '代价是：换手机、恢复出厂、卸载重装后，数据就打不开了。'
                          '请定期用「导出备份」留一份。',
                    ),
                    _Section(
                      title: '数据不是实时的',
                      body: '内容来自你上次点同步时的抓取结果。教务系统改了之后，'
                          '需要再同步一次才会更新。以教务系统原始页面为准。',
                    ),
                    _Section(
                      title: '免费与开源',
                      body: '完全免费，无广告、无内购、无会员。\n\n'
                          '源码以 MIT 协议开源，欢迎查看、审计、改进。',
                    ),
                    _Section(
                      title: '免责',
                      body: '本项目与西南科技大学官方无关，未获授权，也不代表校方立场。'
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
          if (!widget.forceRead)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('关闭'),
            ),
          if (widget.forceRead)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Text(
                _remaining > 0
                    ? '请稍候 ${_remaining}s'
                    : (_scrolledToBottom ? '' : '请先读到底部'),
                style: AppTheme.caption.copyWith(
                  fontSize: 11,
                  color: AppTheme.textTertiary,
                ),
              ),
            ),
          FilledButton(
            onPressed: _canConfirm
                ? () {
                    HapticFeedback.mediumImpact();
                    Navigator.of(context).pop();
                  }
                : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 18),
            ),
            child: Text(
              widget.forceRead ? '我已阅读并充分了解' : '知道了',
              style: const TextStyle(fontSize: 13.5),
            ),
          ),
        ],
      ),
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
