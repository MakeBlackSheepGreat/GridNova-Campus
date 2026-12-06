/// 成绩页：从课表辐射出的第一个能力。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../data/repository.dart';
import 'state/app_state.dart';
import 'credit_page.dart';
import 'theme.dart';
import 'widgets/glass.dart';
import 'widgets/captcha_dialog.dart';
import 'widgets/empty_state.dart';
import 'home_page.dart';
import 'widgets/home_intent.dart';

class GradesPage extends StatefulWidget {
  const GradesPage({super.key});

  @override
  State<GradesPage> createState() => _GradesPageState();
}

class _GradesPageState extends State<GradesPage> {
  bool _onlyFailed = false;

  /// null = 全部修读记录；否则是选中的学期 id。
  String? _scope;

  /// 课程名搜索词。
  String _query = '';

  /// 课程性质筛选：null = 全部，否则是「必修 / 选修 / 任选 / 体育」之一。
  String? _typeFilter;

  /// 成绩明细是否折叠。
  bool _collapsed = false;

  /// 判断一条成绩是否属于某个性质分类。
  ///
  /// 教务的 courseType 有「必修 / 选修 / 任选 / 限选」等写法，
  /// 这里做包含匹配，避免因为多一个字就漏掉。
  bool _matchType(GradeRecord g, String type) {
    final t = '${g.courseType ?? ''}${g.nature ?? ''}';
    switch (type) {
      case '必修':
        return t.contains('必修');
      case '限选':
        return t.contains('限选');
      case '任选':
        return t.contains('任选');
      case '体育':
        return g.courseName.contains('体育');
      default:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final allGrades = state.repository?.document.grades ?? const <GradeRecord>[];

    if (allGrades.isEmpty) {
      return EmptyState(
        icon: Icons.insights_outlined,
        title: '还没有成绩数据',
        message: '同步一次教务系统后，这里会显示全部修读成绩与绩点统计。',
        actionLabel: '手机号登录 / 同步',
        onAction: () => HomePageIntent.of(context)?.goToTab(kSettingsTab),
      );
    }

    // 学期下拉：全部 + 所有真的有成绩的学期。
    final semesters = state.semestersWithGrades;
    final scopes = <({String? id, String label})>[
      (id: null, label: '全部修读记录'),
      ...semesters.map((s) => (id: s.id, label: s.name)),
    ];

    // 选中的学期可能因为重新同步而不存在了，回退到「全部」。
    var scope = _scope;
    if (scope != null && !semesters.any((s) => s.id == scope)) {
      scope = null;
    }

    final stats = state.statsFor(scope);
    final list = state.gradesFor(scope);

    // 逐层过滤：不及格 → 课程性质 → 关键词。
    var shown = list;
    if (_onlyFailed) {
      shown = shown.where((g) => !g.passed).toList();
    }
    if (_typeFilter != null) {
      shown = shown.where((g) => _matchType(g, _typeFilter!)).toList();
    }
    if (_query.trim().isNotEmpty) {
      final q = _query.trim().toLowerCase();
      shown = shown
          .where((g) => g.courseName.toLowerCase().contains(q))
          .toList();
    }
    final scopeLabel =
        scopes.firstWhere((s) => s.id == scope, orElse: () => scopes.first).label;

    return RefreshIndicator(
      // 下拉刷新：由「交互 → 下拉刷新」控制，关闭时退化成普通列表
      onRefresh: () async {
        if (!state.pullToRefresh) return;
        await state.sync(
          full: false,
          onCaptcha: (c) => showCaptchaDialog(context, c),
        );
      },
      child: ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        // 学期选择器放进统计卡片内部（见 _StatsCard 的 scopeSelector 参数），
        // 不再单独占一行——原来那一行加上下间距白吃了近 60px。
        _StatsCard(
          stats: stats,
          cumulative: scope == null,
          scopeLabel: scopeLabel,
          scopeSelector: _ScopeSelector(
            label: scopeLabel,
            scopes: scopes,
            selected: scope,
            onSelect: (id) => setState(() => _scope = id),
          ),
        ),

        // 学分进度：培养方案的全部课程统计
        if (state.hasPlan) ...[
          const SizedBox(height: 10),
          _CreditCard(state: state),
        ],
        const SizedBox(height: 12),

        // 搜索框与筛选合并到一行，省掉一整行高度。
        //
        // 之前搜索框独占一行、筛选器再占一行，中间还有间距——
        // 在 360px 屏上这两行吃掉了近 100px，把成绩列表挤得很靠下。
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 38,
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  style: AppTheme.body.copyWith(fontSize: 13),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: '搜索课程',
                    hintStyle: AppTheme.caption.copyWith(
                        fontSize: 12, color: AppTheme.textTertiary),
                    prefixIcon: Icon(Icons.search_rounded,
                        size: 17, color: AppTheme.textTertiary),
                    prefixIconConstraints:
                        const BoxConstraints(minWidth: 34),
                    suffixIcon: _query.isEmpty
                        ? null
                        : GestureDetector(
                            onTap: () => setState(() => _query = ''),
                            child: Icon(Icons.close_rounded,
                                size: 16, color: AppTheme.textTertiary),
                          ),
                    filled: true,
                    fillColor: AppTheme.surface,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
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
            ),
            const SizedBox(width: 8),
            // 性质筛选收进一个下拉菜单，不再占一整行
            _TypeMenu(
              value: _typeFilter,
              onChanged: (v) => setState(() => _typeFilter = v),
            ),
            const SizedBox(width: 6),
            _IconToggle(
              icon: Icons.error_outline_rounded,
              tooltip: '只看不及格',
              active: _onlyFailed,
              onTap: () => setState(() => _onlyFailed = !_onlyFailed),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 明细标题行：数量 + 只看不及格 + 折叠
        Row(
          children: [
            GestureDetector(
              onTap: () => setState(() => _collapsed = !_collapsed),
              child: Row(
                children: [
                  Text('成绩明细', style: AppTheme.title.copyWith(fontSize: 15)),
                  const SizedBox(width: 8),
                  Text('${shown.length}',
                      style: AppTheme.caption.copyWith(color: AppTheme.textTertiary)),
                  const SizedBox(width: 4),
                  Icon(
                    _collapsed
                        ? Icons.expand_more_rounded
                        : Icons.expand_less_rounded,
                    size: 18,
                    color: AppTheme.textTertiary,
                  ),
                ],
              ),
            ),
            const Spacer(),
          ],
        ),
        const SizedBox(height: 10),
        if (_collapsed)
          const SizedBox.shrink()
        else if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Center(
              child: Text(
                _query.isNotEmpty
                    ? '没有匹配「$_query」的课程'
                    : _onlyFailed
                        ? '没有不及格记录'
                        : '这个学期暂无成绩',
                style: AppTheme.caption,
              ),
            ),
          )
        else
          ...shown.map((g) => _GradeRow(grade: g, showSemester: false)),
      ],
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({
    required this.stats,
    required this.cumulative,
    this.scopeLabel,
    this.scopeSelector,
  });

  final AcademicStats stats;
  final bool cumulative;
  /// 顶部下拉当前选中的范围名称。
  final String? scopeLabel;

  /// 学期选择器，嵌在卡片标题行里省掉一整行高度。
  final Widget? scopeSelector;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: AppTheme.heroGradient,
        ),
        border: Border.all(color: AppTheme.heroBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题行：学期选择器嵌在这里，不再单独占一行。
          Row(
            children: [
              Expanded(
                child: scopeSelector ??
                    Text(
                      scopeLabel ?? (cumulative ? '累计学业' : '本学期'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.caption.copyWith(
                        color: AppTheme.onHeroTertiary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
              ),
              if (cumulative) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.onHero.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    '累计',
                    style: TextStyle(fontSize: 9.5, color: AppTheme.onHeroSecondary),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stats.gpa.toStringAsFixed(2),
                    style: TextStyle(
                      fontSize: 40,
                      height: 1,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1.5,
                      color: AppTheme.onHero,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('平均学分绩点', style: AppTheme.caption.copyWith(color: AppTheme.onHeroTertiary, fontSize: 10.5)),
                ],
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // 必修绩点单独列出：保研与评奖学金看的是它，
                    // 而不是含选修的总绩点（后者会虚高）。
                    if (stats.requiredCredit > 0) ...[
                      _Metric(
                        label: '必修绩点',
                        value: stats.requiredGpa.toStringAsFixed(2),
                      ),
                      const SizedBox(height: 8),
                    ],
                    _Metric(
                      label: '加权平均分',
                      value: stats.weightedAverage > 0 ? stats.weightedAverage.toStringAsFixed(1) : '--',
                    ),
                    const SizedBox(height: 8),
                    _Metric(
                      label: '已获学分',
                      value: '${_fmt(stats.earnedCredit)} / ${_fmt(stats.totalCredit)}',
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _Pill(label: '课程', value: '${stats.courseCount}'),
              const SizedBox(width: 8),
              _Pill(label: '不及格', value: '${stats.failedCount}', danger: stats.failedCount > 0),
            ],
          ),
        ],
      ),
    );
  }

  static String _fmt(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(label, style: AppTheme.caption.copyWith(color: AppTheme.onHeroTertiary, fontSize: 10.5)),
        const SizedBox(width: 6),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppTheme.onHero,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.value, this.danger = false});

  final String label;
  final String value;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppTheme.danger : AppTheme.onHeroSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        children: [
          Text(label, style: TextStyle(fontSize: 10, color: color.withValues(alpha: 0.85))),
          const SizedBox(width: 5),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// 学期下拉选择器。
/// 「全部」这一项在 PopupMenuButton 里用的哨兵值。
///
/// PopupMenuItem 的 value 不能是 null——PopupMenuButton 会把 null
/// 当作「未选中」，导致点击不触发 onSelected。
const String _kScopeAll = '__all__';

class _ScopeSelector extends StatelessWidget {
  const _ScopeSelector({
    required this.label,
    required this.scopes,
    required this.selected,
    required this.onSelect,
  });

  final String label;
  final List<({String? id, String label})> scopes;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      // 用哨兵值 '_all' 代表「全部」，不能直接用 null。
      //
      // PopupMenuButton 内部把 value == null 当作「没有选中任何项」，
      // 所以 PopupMenuItem(value: null) 点了之后 onSelected 根本不会触发，
      // 表现为「选了学期就再也回不到全部」。
      child: PopupMenuButton<String>(
        tooltip: '切换学期',
        initialValue: selected ?? _kScopeAll,
        onSelected: (v) => onSelect(v == _kScopeAll ? null : v),
        offset: const Offset(0, 44),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: BorderSide(color: AppTheme.outline),
        ),
        itemBuilder: (context) => [
          for (final s in scopes)
            PopupMenuItem<String>(
              value: s.id ?? _kScopeAll,
              height: 44,
              child: Row(
                children: [
                  Icon(
                    s.id == selected ? Icons.check_rounded : Icons.circle_outlined,
                    size: 15,
                    color: s.id == selected ? AppTheme.accent : AppTheme.textTertiary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    s.label,
                    style: AppTheme.body.copyWith(
                      fontSize: 13,
                      fontWeight: s.id == selected ? FontWeight.w600 : FontWeight.w400,
                      color: s.id == selected ? AppTheme.accent : AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
        ],
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 9, 11, 9),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: AppTheme.outline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.calendar_month_rounded, size: 15, color: AppTheme.textSecondary),
              const SizedBox(width: 8),
              Text(
                label,
                style: AppTheme.body.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 5),
              Icon(Icons.expand_more_rounded, size: 17, color: AppTheme.textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}

class _GradeRow extends StatelessWidget {
  const _GradeRow({required this.grade, this.showSemester = false});

  final GradeRecord grade;
  final bool showSemester;

  @override
  Widget build(BuildContext context) {
    final failed = !grade.passed;
    final scoreColor = failed
        ? AppTheme.danger
        : (grade.score != null
            ? (grade.score! >= 85 ? AppTheme.success : (grade.score! >= 70 ? AppTheme.accent : AppTheme.warning))
            : AppTheme.textPrimary);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        radius: 13,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: Border.all(
          color: failed
              ? AppTheme.danger.withValues(alpha: 0.3)
              : AppTheme.outline,
        ),
        child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        grade.courseName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.body.copyWith(fontSize: 14, fontWeight: FontWeight.w500),
                      ),
                    ),
                    if (grade.nature != null && grade.nature!.contains('重修')) ...[
                      const SizedBox(width: 6),
                      _MiniTag(text: '重修', color: AppTheme.warning),
                    ],
                    if (grade.courseType != null && grade.courseType!.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      _MiniTag(text: grade.courseType!, color: AppTheme.textTertiary),
                    ],
                    // 学位课标识。教务系统没有这个字段，按「必修」推断，
                    // 所以文案写成「学位」而不是「学位课」——
                    // 避免让用户以为这是官方名单。
                    if (grade.isDegreeCourse) ...[
                      const SizedBox(width: 6),
                      _MiniTag(text: '学位', color: AppTheme.accent),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  [
                    if (grade.credit != null) '${grade.credit} 学分',
                    if (grade.gradePoint != null) '绩点 ${grade.gradePoint}',
                    if (showSemester) grade.semesterId,
                  ].join(' · '),
                  style: AppTheme.caption.copyWith(fontSize: 11, color: AppTheme.textTertiary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // 分数与「分」并排，不再竖排——
          // 竖排时「分」独占一行，右侧白占 12px 高度。
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                grade.scoreText ?? grade.score?.toString() ?? '--',
                style: TextStyle(
                  fontSize: 19,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  color: scoreColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (grade.score != null && grade.scoreText != null) ...[
                const SizedBox(width: 1),
                Text(
                  '分',
                  style: AppTheme.caption
                      .copyWith(fontSize: 9, color: AppTheme.textTertiary),
                ),
              ],
            ],
          ),
        ],
      ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(text, style: TextStyle(fontSize: 9, color: color, fontWeight: FontWeight.w600)),
    );
  }
}

/// 学分进度卡片（成绩页顶部）。
///
/// 只显示进度概览，点进去看完整明细——避免成绩页被撑得太长。
class _CreditCard extends StatelessWidget {
  const _CreditCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final earned = state.earnedCredit;
    final total = state.planTotalCredit;
    final ratio = total > 0 ? (earned / total).clamp(0.0, 1.0) : 0.0;

    return InkWell(
      onTap: () => showCreditPage(context),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.outline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.donut_large_rounded,
                    size: 15, color: AppTheme.accent),
                const SizedBox(width: 7),
                Text(
                  '学分统计',
                  style: AppTheme.body.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                // 做成明确的按钮，而不是一行小字——
                // 之前「查看详情」太弱，用户不知道这张卡能点。
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '查看',
                        style: AppTheme.caption.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.accent,
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded,
                          size: 14, color: AppTheme.accent),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 11),
            // 进度条
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 6,
                backgroundColor: AppTheme.outline.withValues(alpha: 0.4),
                valueColor: AlwaysStoppedAnimation(AppTheme.accent),
              ),
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                Text(
                  '已修 ${earned.toStringAsFixed(1)} / ${total.toStringAsFixed(1)}',
                  style: AppTheme.caption.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(),
                Text(
                  '还差 ${state.remainingCredit.toStringAsFixed(1)} 学分',
                  style: AppTheme.caption.copyWith(
                    fontSize: 11,
                    color: AppTheme.textTertiary,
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

/// 课程性质下拉（替代原来占一整行的筛选条）。
class _TypeMenu extends StatelessWidget {
  const _TypeMenu({required this.value, required this.onChanged});

  final String? value;
  final ValueChanged<String?> onChanged;

  static const _options = ['全部', '必修', '限选', '任选', '体育'];

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: '课程性质',
      initialValue: value ?? '全部',
      onSelected: (v) => onChanged(v == '全部' ? null : v),
      itemBuilder: (_) => [
        for (final o in _options)
          PopupMenuItem(value: o, height: 42, child: Text(o)),
      ],
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: value == null
              ? AppTheme.surface
              : AppTheme.accent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: value == null ? AppTheme.outline : AppTheme.accent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value ?? '全部',
              style: AppTheme.caption.copyWith(
                fontSize: 12,
                fontWeight: value == null ? FontWeight.w400 : FontWeight.w600,
                color: value == null ? AppTheme.textSecondary : AppTheme.accent,
              ),
            ),
            Icon(
              Icons.arrow_drop_down_rounded,
              size: 18,
              color: value == null ? AppTheme.textTertiary : AppTheme.accent,
            ),
          ],
        ),
      ),
    );
  }
}

/// 方形图标开关（只看不及格等）。
class _IconToggle extends StatelessWidget {
  const _IconToggle({
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active
                ? AppTheme.danger.withValues(alpha: 0.12)
                : AppTheme.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? AppTheme.danger : AppTheme.outline,
            ),
          ),
          child: Icon(
            icon,
            size: 17,
            color: active ? AppTheme.danger : AppTheme.textTertiary,
          ),
        ),
      ),
    );
  }
}
