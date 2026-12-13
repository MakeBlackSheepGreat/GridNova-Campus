/// 交叉培养创新实践班（列表 + 详情）。
///
/// 内容全部内置在 [kInnovationClasses] 里，不联网也能看。
/// 只有「招生简章」走网页跳转——那是会随年份更新的公告列表。
library;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/innovation_classes.dart';
import 'breakpoints.dart';
import 'theme.dart';

/// 打开创新班列表页。
Future<void> showInnovationClassesPage(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const InnovationClassesPage()),
  );
}

class InnovationClassesPage extends StatefulWidget {
  const InnovationClassesPage({super.key});

  @override
  State<InnovationClassesPage> createState() => _InnovationClassesPageState();
}

class _InnovationClassesPageState extends State<InnovationClassesPage> {
  String _query = '';

  /// 按依托单位分组，单位多的排前面。
  ///
  /// 组内顺序保持原样（教务处列表的顺序大致按发布时间，新的在前）。
  Map<String, List<InnovationClass>> _grouped(List<InnovationClass> list) {
    final m = <String, List<InnovationClass>>{};
    for (final c in list) {
      (m[c.host] ??= []).add(c);
    }
    final keys = m.keys.toList()
      ..sort((a, b) {
        final d = m[b]!.length.compareTo(m[a]!.length);
        return d != 0 ? d : a.compareTo(b);
      });
    return {for (final k in keys) k: m[k]!};
  }

  @override
  Widget build(BuildContext context) {
    final list = _query.trim().isEmpty
        ? kInnovationClasses
        : kInnovationClasses
              .where(
                (c) =>
                    c.name.toLowerCase().contains(
                      _query.trim().toLowerCase(),
                    ) ||
                    c.body.toLowerCase().contains(_query.trim().toLowerCase()),
              )
              .toList();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('创新实践班'),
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
          children: [
            // 搜索：14 个班名都很长，找起来不靠搜索很费劲
            SizedBox(
              height: 38,
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                style: AppTheme.body.copyWith(fontSize: 13),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: '搜索班级名称或内容',
                  hintStyle: AppTheme.caption.copyWith(
                    fontSize: 12,
                    color: AppTheme.textTertiary,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 17,
                    color: AppTheme.textTertiary,
                  ),
                  prefixIconConstraints: const BoxConstraints(minWidth: 34),
                  suffixIcon: _query.isEmpty
                      ? null
                      : GestureDetector(
                          onTap: () => setState(() => _query = ''),
                          child: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: AppTheme.textTertiary,
                          ),
                        ),
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surfaceContainer,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: AppTheme.outline),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: AppTheme.outline),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: AppTheme.accent),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 招生简章：网页跳转
            _AdmissionTile(),
            const SizedBox(height: 18),

            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 9),
              child: Text(
                '${list.length} 个班 · ${_grouped(list).length} 个依托单位',
                style: AppTheme.caption.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textTertiary,
                ),
              ),
            ),

            // 按依托单位分组。
            //
            // 原来 25 个班平铺一列，用户只能靠搜索找——但「我想看看
            // 计算机学院开了什么班」这种需求，搜索救不了，得能扫。
            for (final entry in _grouped(list).entries) ...[
              _HostHeader(host: entry.key, count: entry.value.length),
              for (final c in entry.value) _ClassTile(item: c),
              const SizedBox(height: 6),
            ],

            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: Text('没有匹配「$_query」的班级', style: AppTheme.caption),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 依托单位分组标题。
class _HostHeader extends StatelessWidget {
  const _HostHeader({required this.host, required this.count});

  final String host;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 12,
            decoration: BoxDecoration(
              color: AppTheme.accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              host,
              style: AppTheme.caption.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
          Text(
            '$count 个',
            style: AppTheme.caption.copyWith(
              fontSize: 10.5,
              color: AppTheme.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

/// 招生简章入口（网页跳转）。
class _AdmissionTile extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final uri = Uri.parse(kAdmissionGuideUrl);
        if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          // 打不开时不弹错误——多数情况是没装浏览器或没连校园网
        }
      },
      borderRadius: BorderRadius.circular(13),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          color: AppTheme.accent.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: AppTheme.accent.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(Icons.description_outlined, size: 18, color: AppTheme.accent),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '招生简章',
                    style: AppTheme.body.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.accent,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '历年招生简章在教务处网站，点击跳转',
                    style: AppTheme.caption.copyWith(
                      fontSize: 10,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.open_in_new_rounded,
              size: 16,
              color: AppTheme.accent.withValues(alpha: 0.7),
            ),
          ],
        ),
      ),
    );
  }
}

/// 班级条目。
class _ClassTile extends StatelessWidget {
  const _ClassTile({required this.item});

  final InnovationClass item;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => InnovationClassDetailPage(item: item),
          ),
        ),
        borderRadius: BorderRadius.circular(13),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: AppTheme.outline),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: AppTheme.body.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                    if (item.summary.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.summary,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.caption.copyWith(
                          fontSize: 10.5,
                          height: 1.5,
                          color: AppTheme.textTertiary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppTheme.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 班级详情。
class InnovationClassDetailPage extends StatelessWidget {
  const InnovationClassDetailPage({super.key, required this.item});

  final InnovationClass item;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(item.name),
        titleTextStyle: AppTheme.titleLarge.copyWith(fontSize: 16),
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
            40,
          ),
          children: [for (final p in item.paragraphs) _Paragraph(text: p)],
        ),
      ),
    );
  }
}

/// 一段正文。
///
/// 「一、负责人介绍」这类小标题单独加粗放大，正文保持常规字号——
/// 整篇都是一样大小的话，七个小节混在一起很难扫读。
class _Paragraph extends StatelessWidget {
  const _Paragraph({required this.text});

  final String text;

  /// 是否是「一、xxx」形式的小标题。
  ///
  /// 网页正文里小标题和它后面的第一段常常粘在一起
  ///（「一、负责人介绍臧红彬，教授、博士生导师…」），
  /// 所以不能按长度判断——只要以序号开头就当标题，
  /// 把「序号+标题词」切出来，剩下的正文另起一段。
  bool get _isHeading =>
      RegExp(r'^[一二三四五六七八九十]+、').hasMatch(text.trim()) ||
      (text.trim().startsWith('（') && text.trim().length <= 20) ||
      RegExp(r'^\d+[.、]').hasMatch(text.trim());

  /// 已知的小节标题词。
  ///
  /// 不能靠正则猜长度——「一、负责人介绍臧红彬，教授…」里
  /// 「臧红彬」是正文的人名，按字数切会把它算进标题。
  /// 这七个小节是教务处页面的固定结构，直接列出来。
  static const _titles = [
    '负责人介绍',
    '负责人简介',
    '班级简介',
    '班级概况',
    '师资团队',
    '师资队伍',
    '专业融合',
    '学科交叉',
    '招生方式',
    '招生对象',
    '选拔方式',
    '培养模式',
    '培养方案',
    '特色活动及成效',
    '特色活动',
    '建设成效',
    '取得成效',
    '联系方式',
    '其他',
  ];

  /// 标题部分（「一、负责人介绍」），标题与正文粘连时只取前面。
  String get _headingText {
    final t = text.trim();
    final m = RegExp(r'^([一二三四五六七八九十]+、)').firstMatch(t);
    if (m == null) return t;
    final prefix = m.group(1)!;
    final rest = t.substring(prefix.length);

    // 在已知标题词里找最长匹配
    var best = '';
    for (final title in _titles) {
      if (rest.startsWith(title) && title.length > best.length) {
        best = title;
      }
    }
    if (best.isNotEmpty) return '$prefix$best';

    // 没匹配上就退回「前缀 + 8 字以内、遇到标点为止」
    final mm = RegExp(r'^([^，。；：、（]{1,8})').firstMatch(rest);
    return '$prefix${mm?.group(1) ?? ''}';
  }

  /// 粘连在标题后面的正文。
  String get _restText {
    final h = _headingText;
    final t = text.trim();
    if (t.length > h.length && t.startsWith(h)) {
      return t
          .substring(h.length)
          .replaceFirst(RegExp(r'^[：:，。；、\s]+'), '')
          .trim();
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final bodyStyle = AppTheme.body.copyWith(
      fontSize: 13,
      height: 1.75,
      color: AppTheme.textSecondary,
    );

    if (_isHeading) {
      return Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10, left: 2, right: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 3,
                  height: 13,
                  decoration: BoxDecoration(
                    color: AppTheme.accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _headingText,
                    style: AppTheme.body.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.accent,
                    ),
                  ),
                ),
              ],
            ),
            // 标题与正文粘连时，把正文拆出来另起一段
            if (_restText.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(_restText, style: bodyStyle),
            ],
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10, left: 2, right: 2),
      child: Text(text, style: bodyStyle),
    );
  }
}
